package server

import (
	"context"
	"database/sql"
	"errors"
	"log"
	"net/http"
	"os"
	"path/filepath"
	"time"

	"github.com/go-chi/chi/v5"
)

// objectSyncTask 是一次对象存储同步任务的持久化记录：跟踪范围（apk/theme/font/all）、触发来源、
// 执行状态以及已上传/跳过/失败计数，供管理页轮询展示任务流转进度。
type objectSyncTask struct {
	ID        string `json:"id"`
	Scope     string `json:"scope"`
	Target    string `json:"target"`
	Origin    string `json:"origin"`
	Status    string `json:"status"`
	Uploaded  int    `json:"uploaded"`
	Skipped   int    `json:"skipped"`
	Failed    int    `json:"failed"`
	Current   string `json:"currentKey"`
	Error     string `json:"error"`
	CreatedAt int64  `json:"createdAt"`
	UpdatedAt int64  `json:"updatedAt"`
}

// objectTaskColumns 是任务表统一的查询列清单，扫描顺序与 scanObjectTask 一致。
const objectTaskColumns = `id,scope,target,origin,status,uploaded,skipped,failed,current_key,last_error,created_at,updated_at`

// scanObjectTask 将一行任务表记录扫描为 objectSyncTask 结构。
func scanObjectTask(row *sql.Row) (objectSyncTask, error) {
	var task objectSyncTask
	err := row.Scan(&task.ID, &task.Scope, &task.Target, &task.Origin, &task.Status, &task.Uploaded, &task.Skipped, &task.Failed, &task.Current, &task.Error, &task.CreatedAt, &task.UpdatedAt)
	return task, err
}

// latestObjectTask 返回当前最值得关注的全量任务快照（running 优先，其次 pending，最后取最新一条）；无记录时返回 nil。
func (s *Server) latestObjectTask(ctx context.Context) (*objectSyncTask, error) {
	task, err := scanObjectTask(s.DB.QueryRowContext(ctx, `SELECT `+objectTaskColumns+` FROM object_storage_tasks ORDER BY CASE WHEN status='running' THEN 0 WHEN status='pending' THEN 1 ELSE 2 END,created_at DESC,rowid DESC LIMIT 1`))
	if errors.Is(err, sql.ErrNoRows) {
		return nil, nil
	}
	return &task, err
}

// objectTaskContextKey 是在同步执行 context 中携带任务 ID 的键类型，供同步过程回写进度与计数。
type objectTaskContextKey struct{}

// setTaskCurrent 把任务当前正在处理的对象 key 写回任务表；context 中无任务 ID 时静默跳过。
func (s *Server) setTaskCurrent(ctx context.Context, key string) {
	if taskID, _ := ctx.Value(objectTaskContextKey{}).(string); taskID != "" {
		_, err := s.DB.ExecContext(ctx, `UPDATE object_storage_tasks SET current_key=?,updated_at=? WHERE id=?`, key, now(), taskID)
		if err != nil {
			log.Printf("object storage task progress failed: %v", err)
		}
	}
}

// recordTaskResult 按单项同步的结局累加对应任务的 uploaded/skipped/failed 计数；使用脱离取消的 context 保证收尾写入。
func (s *Server) recordTaskResult(ctx context.Context, key string, skipped bool, resultErr error) {
	taskID, _ := ctx.Value(objectTaskContextKey{}).(string)
	if taskID == "" {
		return
	}
	uploaded, skip, failed := 0, 0, 0
	if resultErr != nil {
		failed = 1
	} else if skipped {
		skip = 1
	} else {
		uploaded = 1
	}
	_, err := s.DB.ExecContext(context.WithoutCancel(ctx), `UPDATE object_storage_tasks SET uploaded=uploaded+?,skipped=skipped+?,failed=failed+?,current_key=?,updated_at=? WHERE id=?`, uploaded, skip, failed, key, now(), taskID)
	if err != nil {
		log.Printf("object storage task result failed: %v", err)
	}
}

// enqueueObjectSync 是同步任务的排队入口（任务流转起点）：校验存储实例可用后，对相同 scope+target 的
// pending/running 任务去重；新建 pending 任务、预置全局与单对象同步状态，再启动后台 goroutine 执行，
// 返回任务快照供调用方立即向管理端展示。
func (s *Server) enqueueObjectSync(ctx context.Context, scope, target, origin string, item *objectSyncItem) (objectSyncTask, error) {
	s.syncQueueMu.Lock()
	defer s.syncQueueMu.Unlock()
	store, cfg := s.currentObjectStorage()
	if store == nil {
		if cfg.Provider == "none" || cfg.Provider == "" {
			return objectSyncTask{}, fail(409, "OBJECT_STORAGE_DISABLED")
		}
		return objectSyncTask{}, failure{Status: 503, Code: "OBJECT_STORAGE_UNAVAILABLE", Detail: map[string]string{"reason": cfg.LastError}}
	}
	existing, err := scanObjectTask(s.DB.QueryRowContext(ctx, `SELECT `+objectTaskColumns+` FROM object_storage_tasks WHERE scope=? AND target=? AND status IN ('pending','running') ORDER BY created_at DESC LIMIT 1`, scope, target))
	if err == nil {
		return existing, nil
	}
	if !errors.Is(err, sql.ErrNoRows) {
		return objectSyncTask{}, err
	}
	task := objectSyncTask{ID: id("oss_"), Scope: scope, Target: target, Origin: origin, Status: "pending", CreatedAt: now(), UpdatedAt: now()}
	if _, err := s.DB.ExecContext(ctx, `INSERT INTO object_storage_tasks(id,scope,target,origin,status,created_at,updated_at) VALUES(?,?,?,?,?,?,?)`, task.ID, task.Scope, task.Target, task.Origin, task.Status, task.CreatedAt, task.UpdatedAt); err != nil {
		return objectSyncTask{}, err
	}
	if err := s.setObjectSyncStatus(ctx, "pending", ""); err != nil {
		_, _ = s.DB.ExecContext(context.WithoutCancel(ctx), `UPDATE object_storage_tasks SET status='error',last_error=?,updated_at=? WHERE id=?`, err.Error(), now(), task.ID)
		return objectSyncTask{}, err
	}
	if item != nil {
		if err := s.recordObjectSync(ctx, item.Kind, item.Key, item.Hash, item.Size, "pending", ""); err != nil {
			_, _ = s.DB.ExecContext(context.WithoutCancel(ctx), `UPDATE object_storage_tasks SET status='error',last_error=?,updated_at=? WHERE id=?`, err.Error(), now(), task.ID)
			return objectSyncTask{}, err
		}
	}
	log.Printf("object storage sync queued task=%s scope=%s origin=%s target=%s", task.ID, scope, origin, target)
	s.syncWG.Add(1)
	go func() { defer s.syncWG.Done(); s.runObjectSyncTask(task, item) }()
	return task, nil
}

// runObjectSyncTask 在持有同步执行锁后运行单个任务（任务流转执行阶段）：置为 running；
// 全量任务走 syncAll 对账，单资源任务先确认资源未被删除再同步；最终以 ok/error 收尾，
// 回写任务表与全局同步状态（收尾使用独立超时 context，避免主任务超时导致状态丢失）。
func (s *Server) runObjectSyncTask(task objectSyncTask, item *objectSyncItem) {
	s.syncRunMu.Lock()
	defer s.syncRunMu.Unlock()
	// 每个任务都有独立的持久化结果，避免另一个排队任务让管理页把"已受理"误认为"执行成功"。
	ctx, cancel := context.WithTimeout(s.syncCtx, 30*time.Minute)
	defer cancel()
	ctx = context.WithValue(ctx, objectTaskContextKey{}, task.ID)
	_, err := s.DB.ExecContext(ctx, `UPDATE object_storage_tasks SET status='running',updated_at=? WHERE id=?`, now(), task.ID)
	if err == nil {
		err = s.setObjectSyncStatus(ctx, "running", "")
	}
	store, cfg := s.currentObjectStorage()
	if err == nil && store == nil {
		err = errors.New("对象存储尚未启用或初始化失败")
	}
	if err == nil {
		if item == nil {
			err = s.syncAll(ctx, store, cfg)
		} else {
			// 资源可能在等待同步锁期间已被删除，执行前需再次确认引用存在。
			switch item.Kind {
			case "theme", "font":
				table := "theme_versions"
				if item.Kind == "font" {
					table = "font_catalog"
				}
				var refs int
				err = s.DB.QueryRowContext(ctx, `SELECT count(*) FROM `+table+` WHERE sha256=?`, item.Hash).Scan(&refs)
				if err == nil && refs == 0 {
					err = errors.New("资源已删除，无法同步")
				}
			}
			if err == nil {
				err = s.syncItem(ctx, store, *item)
			}
		}
	}
	status, detail := "ok", ""
	if err != nil {
		status, detail = "error", err.Error()
	}
	finalCtx, stop := context.WithTimeout(context.Background(), 5*time.Second)
	defer stop()
	if _, finishErr := s.DB.ExecContext(finalCtx, `UPDATE object_storage_tasks SET status=?,current_key='',last_error=?,updated_at=? WHERE id=?`, status, detail, now(), task.ID); finishErr != nil {
		log.Printf("object storage task completion failed: %v", finishErr)
	}
	_ = s.setObjectSyncStatus(finalCtx, status, detail)
	log.Printf("object storage sync finished task=%s scope=%s status=%s error=%s", task.ID, task.Scope, status, detail)
}

// adminObjectSyncTask 按任务 ID 查询同步任务的最新状态（需管理员会话），供管理前端轮询任务进度。
func (s *Server) adminObjectSyncTask(w http.ResponseWriter, r *http.Request) error {
	task, err := scanObjectTask(s.DB.QueryRowContext(r.Context(), `SELECT `+objectTaskColumns+` FROM object_storage_tasks WHERE id=?`, chi.URLParam(r, "task")))
	if errors.Is(err, sql.ErrNoRows) {
		return fail(404, "OBJECT_STORAGE_TASK_NOT_FOUND")
	}
	if err != nil {
		return err
	}
	respond(w, r, 200, task)
	return nil
}

// adminSyncResource 手动重新同步单个资源：APK 需 owner 或 admin，主题/字体另允许 themes 角色。
// 解析资源、确认本地文件存在并记录审核日志后排队增量同步任务，立即返回 202 与任务快照。
func (s *Server) adminSyncResource(w http.ResponseWriter, r *http.Request, scope string) error {
	if scope == "apk" {
		if err := requireAdmin(r, "owner", "admin"); err != nil {
			return err
		}
	} else if err := requireAdmin(r, "owner", "admin", "themes"); err != nil {
		return err
	}
	var in struct {
		Version string `json:"version"`
	}
	if err := decode(r, &in); err != nil {
		return err
	}
	target := chi.URLParam(r, "id")
	item, err := s.objectSyncResource(r.Context(), scope, target, in.Version)
	if errors.Is(err, sql.ErrNoRows) {
		return fail(404, "OBJECT_STORAGE_RESOURCE_NOT_FOUND")
	}
	if err != nil {
		return err
	}
	if info, err := os.Stat(item.Path); err != nil || !info.Mode().IsRegular() {
		return failure{Status: 409, Code: "OBJECT_STORAGE_LOCAL_FILE_MISSING", Detail: map[string]string{"reason": "服务器本地文件不存在，请先恢复文件"}}
	}
	if err := txDo(r.Context(), s.DB, func(tx *sql.Tx) error { return auditTx(tx, r, "object-storage.sync."+scope, target) }); err != nil {
		return err
	}
	task, err := s.enqueueObjectSync(r.Context(), scope, item.Key, "manual", &item)
	if err != nil {
		return err
	}
	respond(w, r, 202, task)
	return nil
}

// objectSyncResource 按 scope 从主题版本/字体目录/更新清单解析出待同步资源的 key、本地路径与校验信息；
// APK 存在签名发布包时优先采用包内文件。
func (s *Server) objectSyncResource(ctx context.Context, scope, target, version string) (objectSyncItem, error) {
	item := objectSyncItem{Kind: scope}
	var storageKey, format, abi string
	var err error
	switch scope {
	case "theme":
		err = s.DB.QueryRowContext(ctx, `SELECT sha256,storage_key,size_bytes FROM theme_versions WHERE theme_id=? AND (?='' OR version=?) ORDER BY created_at DESC,id DESC LIMIT 1`, target, version, version).Scan(&item.Hash, &storageKey, &item.Size)
		item.Key, item.Path, item.ContentType = "themes/"+item.Hash+".noratheme", filepath.Join(s.Config.DataDir, "theme-blobs", storageKey), "application/octet-stream"
	case "font":
		err = s.DB.QueryRowContext(ctx, `SELECT sha256,storage_key,size_bytes,format FROM font_catalog WHERE id=?`, target).Scan(&item.Hash, &storageKey, &item.Size, &format)
		item.Key, item.Path, item.ContentType = "fonts/"+item.Hash+"."+format, filepath.Join(s.Config.DataDir, "font-blobs", storageKey), "font/"+format
	case "apk":
		err = s.DB.QueryRowContext(ctx, `SELECT m.version,m.abi,a.sha256,a.storage_path,a.size_bytes FROM update_manifests m JOIN update_assets a ON a.id=m.asset_id WHERE m.id=? AND m.platform='android' AND NOT EXISTS(SELECT 1 FROM withdrawn_updates WHERE manifest_id=m.id)`, target).Scan(&version, &abi, &item.Hash, &item.Path, &item.Size)
		if err == nil {
			// 存在签名发布包时优先使用：管理列表基于更新清单表，
			// 而包目录才是启动对账所使用的来源，二者保持一致。
			if assets, bundleErr := s.loadUpdateBundle(); bundleErr == nil {
				for _, asset := range assets {
					if asset.Version == version && asset.ABI == abi {
						return apkSyncItem(asset), nil
					}
				}
			}
		}
		item.Key, item.ContentType = "apk/"+version+"/"+abi+".apk", "application/vnd.android.package-archive"
	default:
		err = errors.New("invalid sync resource kind")
	}
	return item, err
}

// apkSyncItem 将更新发布包中的资源条目转换为单资源同步项。
func apkSyncItem(asset updateBundleAsset) objectSyncItem {
	return objectSyncItem{Kind: "apk", Key: "apk/" + asset.Version + "/" + asset.ABI + ".apk", Path: asset.path, ContentType: "application/vnd.android.package-archive", Hash: asset.SHA256, Size: asset.SizeBytes}
}
