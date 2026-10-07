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

const objectTaskColumns = `id,scope,target,origin,status,uploaded,skipped,failed,current_key,last_error,created_at,updated_at`

func scanObjectTask(row *sql.Row) (objectSyncTask, error) {
	var task objectSyncTask
	err := row.Scan(&task.ID, &task.Scope, &task.Target, &task.Origin, &task.Status, &task.Uploaded, &task.Skipped, &task.Failed, &task.Current, &task.Error, &task.CreatedAt, &task.UpdatedAt)
	return task, err
}

func (s *Server) latestObjectTask(ctx context.Context) (*objectSyncTask, error) {
	task, err := scanObjectTask(s.DB.QueryRowContext(ctx, `SELECT `+objectTaskColumns+` FROM object_storage_tasks ORDER BY CASE WHEN status='running' THEN 0 WHEN status='pending' THEN 1 ELSE 2 END,created_at DESC,rowid DESC LIMIT 1`))
	if errors.Is(err, sql.ErrNoRows) {
		return nil, nil
	}
	return &task, err
}

type objectTaskContextKey struct{}

func (s *Server) setTaskCurrent(ctx context.Context, key string) {
	if taskID, _ := ctx.Value(objectTaskContextKey{}).(string); taskID != "" {
		_, err := s.DB.ExecContext(ctx, `UPDATE object_storage_tasks SET current_key=?,updated_at=? WHERE id=?`, key, now(), taskID)
		if err != nil {
			log.Printf("object storage task progress failed: %v", err)
		}
	}
}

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

func (s *Server) runObjectSyncTask(task objectSyncTask, item *objectSyncItem) {
	s.syncRunMu.Lock()
	defer s.syncRunMu.Unlock()
	// Each task has its own durable result so another queued task cannot make
	// the admin page confuse acceptance with successful completion.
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
			// A resource may have been deleted while waiting for the sync lock.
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
			// Prefer the signed release bundle when it is present. The admin
			// list is backed by the manifest table, while the bundle is the
			// source used by startup reconciliation.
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

func apkSyncItem(asset updateBundleAsset) objectSyncItem {
	return objectSyncItem{Kind: "apk", Key: "apk/" + asset.Version + "/" + asset.ABI + ".apk", Path: asset.path, ContentType: "application/vnd.android.package-archive", Hash: asset.SHA256, Size: asset.SizeBytes}
}
