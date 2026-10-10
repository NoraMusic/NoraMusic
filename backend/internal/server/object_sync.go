package server

import (
	"context"
	"crypto/md5"
	"encoding/hex"
	"errors"
	"fmt"
	"io"
	"log"
	"os"
	"path/filepath"
	"strings"
	"time"

	"github.com/mynora/noramusic/backend/internal/objectstorage"
)

// SyncObjectStorageOnStart 在服务启动时执行全量对账，覆盖包括此前失败上传在内的所有资源：
// 先把重启前遗留的 pending/running 任务标记为错误，再排队新的全量同步任务；
// 借助远端校验和比对避免重复发送未变更的文件。
func (s *Server) SyncObjectStorageOnStart() {
	if _, err := s.DB.Exec(`UPDATE object_storage_tasks SET status='error',last_error='服务重启中断了同步，请重新同步',updated_at=? WHERE status IN ('pending','running')`, now()); err != nil {
		log.Printf("object storage task recovery failed: %v", err)
	}
	_, _ = s.DB.Exec(`UPDATE object_storage_sync SET status='error',last_error='服务重启中断了同步',updated_at=? WHERE status='running'`, now())
	store, _ := s.currentObjectStorage()
	if store != nil {
		if _, err := s.enqueueObjectSync(context.Background(), "all", "", "startup", nil); err != nil {
			log.Printf("object storage startup sync failed: %v", err)
		}
	}
}

// QueueObjectStorageSync 对外暴露的同步入口：排队一次全量对象存储同步任务。
func (s *Server) QueueObjectStorageSync() { s.queueObjectStorageSync() }

// queueObjectStorageSync 排队 scope=all 的全量同步任务，入队失败仅记录日志、不阻塞调用方。
func (s *Server) queueObjectStorageSync() {
	if _, err := s.enqueueObjectSync(context.Background(), "all", "", "config", nil); err != nil {
		log.Printf("object storage sync queue failed: %v", err)
	}
}

// queueResourceSync 为单个刚上传的资源（主题/字体/APK）排队增量同步任务；
// 对象存储未启用时直接跳过，入队失败则把该对象标记为 error 供后续对账重试。
func (s *Server) queueResourceSync(kind, key, localPath, contentType, hash string, size int64) {
	store, _ := s.currentObjectStorage()
	if store == nil {
		return
	}
	item := &objectSyncItem{Kind: kind, Key: key, Path: localPath, ContentType: contentType, Hash: hash, Size: size}
	if _, err := s.enqueueObjectSync(context.Background(), kind, key, "upload", item); err != nil {
		_ = s.recordObjectSync(context.Background(), kind, key, hash, size, "error", err.Error())
		log.Printf("object storage resource queue failed: %v", err)
	}
}

// syncAll 依次同步 APK、主题与字体三类资源，汇总各类错误；全部成功且配置版本未变时刷新全量同步完成时间。
// 调用方持有 syncRunMu，因此配置变更与手动上传不会与这次对账发生竞争。
func (s *Server) syncAll(ctx context.Context, store objectstorage.Store, cfg objectStorageSettings) error {
	var errs []string
	if err := s.syncAPKs(ctx, store); err != nil {
		errs = append(errs, "apk: "+err.Error())
	}
	if err := s.syncThemes(ctx, store); err != nil {
		errs = append(errs, "themes: "+err.Error())
	}
	if err := s.syncFonts(ctx, store); err != nil {
		errs = append(errs, "fonts: "+err.Error())
	}
	if len(errs) > 0 {
		return errors.New(strings.Join(errs, "; "))
	}
	at := now()
	result, err := s.DB.ExecContext(ctx, `UPDATE object_storage_config SET full_sync_at=? WHERE id=1 AND revision=?`, at, cfg.Revision)
	if err == nil {
		if changed, _ := result.RowsAffected(); changed == 1 {
			s.objectMu.Lock()
			if s.objectConfig.Revision == cfg.Revision {
				s.objectConfig.FullSyncAt = &at
			}
			s.objectMu.Unlock()
		}
	}
	return err
}

// waitForObjectStorageSync 取消进行中的同步并最多等待 15 秒，让后台任务在关闭前收敛。
func (s *Server) waitForObjectStorageSync() {
	s.syncCancel()
	done := make(chan struct{})
	go func() { s.syncWG.Wait(); close(done) }()
	select {
	case <-done:
	case <-time.After(15 * time.Second):
	}
}

// setObjectSyncStatus 更新配置表与内存快照中的最近同步时间、状态与错误详情。
func (s *Server) setObjectSyncStatus(ctx context.Context, status, detail string) error {
	at := now()
	_, err := s.DB.ExecContext(ctx, `UPDATE object_storage_config SET last_sync_at=?,last_sync_status=?,last_sync_error=? WHERE id=1`, at, status, detail)
	if err == nil {
		s.objectMu.Lock()
		s.objectConfig.LastSyncAt = &at
		s.objectConfig.LastStatus = status
		s.objectConfig.LastError = detail
		s.objectMu.Unlock()
	}
	return err
}

// objectSyncItem 描述一次单资源同步所需的全部信息：资源类型、远端 key、本地路径、MIME 类型、内容哈希与大小。
type objectSyncItem struct {
	Kind, Key, Path, ContentType, Hash string
	Size                               int64
}

// syncObject 以单资源方式执行一次对象存储同步，是 syncItem 的便捷包装。
func (s *Server) syncObject(ctx context.Context, store objectstorage.Store, kind, key, path, contentType, hash string, size int64) error {
	return s.syncItem(ctx, store, objectSyncItem{kind, key, path, contentType, hash, size})
}

// syncAPKObject 同步单个 APK 资源，使用安装包对应的 MIME 类型。
func (s *Server) syncAPKObject(ctx context.Context, store objectstorage.Store, key, localPath, hash string, size int64) error {
	return s.syncObject(ctx, store, "apk", key, localPath, "application/vnd.android.package-archive", hash, size)
}

// syncItem 执行单个对象的同步流转：先登记 running 状态并更新任务进度；远端已存在且校验一致则跳过并记 ok；
// 远端同 key 内容不一致时（APK）拒绝覆盖；否则上传本地文件后记 ok。任何失败都会回写 error 状态并累加任务计数。
func (s *Server) syncItem(ctx context.Context, store objectstorage.Store, item objectSyncItem) (resultErr error) {
	skipped := false
	defer func() {
		if resultErr != nil {
			_ = s.recordObjectSync(context.WithoutCancel(ctx), item.Kind, item.Key, item.Hash, item.Size, "error", resultErr.Error())
		}
		s.recordTaskResult(ctx, item.Key, skipped, resultErr)
	}()
	if err := s.recordObjectSync(ctx, item.Kind, item.Key, item.Hash, item.Size, "running", ""); err != nil {
		return err
	}
	s.setTaskCurrent(ctx, item.Key)
	obj, err := store.Head(ctx, item.Key)
	if err == nil {
		matches, matchErr := localObjectMatches(obj, item.Path, item.Hash, item.Size)
		if matchErr != nil {
			return matchErr
		}
		if matches {
			skipped = true
			return s.recordObjectSync(ctx, item.Kind, item.Key, item.Hash, item.Size, "ok", "")
		}
		if item.Kind == "apk" {
			return fmt.Errorf("remote APK conflict for %s: 远端文件校验不一致，未覆盖同版本 APK", item.Key)
		}
	} else if !errors.Is(err, objectstorage.ErrNotFound) {
		// HEAD 失败且并非"对象不存在"时不再尝试上传：无法确定对象是否已存在，
		// 而且管理员需要看到真实的失败原因。
		return err
	}
	f, err := os.Open(item.Path)
	if err != nil {
		return err
	}
	defer f.Close()
	if err = store.Put(ctx, item.Key, f, item.Size, item.ContentType, item.Hash); err != nil {
		return err
	}
	return s.recordObjectSync(ctx, item.Kind, item.Key, item.Hash, item.Size, "ok", "")
}

// localObjectMatches 在上传前校验远端已有对象是否与本地一致。新上传会携带 SHA-256 元数据，
// 而较早的简单 OSS 上传通常只有 ETag（单片上传时即 MD5）。仅大小一致不足以判定，因为不同文件可能长度相同；
// 当提供方返回的自定义元数据过期或缺失时，ETag 也是安全的兜底比对依据。
func localObjectMatches(obj objectstorage.Object, path, hash string, size int64) (bool, error) {
	if obj.Size != size {
		return false, nil
	}
	if obj.SHA256 != "" && strings.EqualFold(strings.TrimSpace(obj.SHA256), strings.TrimSpace(hash)) {
		return true, nil
	}
	if obj.ETag == "" {
		return false, nil
	}
	file, err := os.Open(path)
	if err != nil {
		return false, err
	}
	defer file.Close()
	digest := md5.New()
	if _, err := io.Copy(digest, file); err != nil {
		return false, err
	}
	actual := hex.EncodeToString(digest.Sum(nil))
	return strings.EqualFold(strings.Trim(strings.TrimSpace(obj.ETag), `"`), actual), nil
}

// recordObjectSync 以 upsert 方式写入/更新单个对象 key 在 object_storage_sync 表中的同步状态，
// 供管理列表展示与直连下载可用性判定读取。
func (s *Server) recordObjectSync(ctx context.Context, kind, key, hash string, size int64, status, detail string) error {
	_, err := s.DB.ExecContext(ctx, `INSERT INTO object_storage_sync(object_key,kind,sha256,size_bytes,status,last_error,updated_at) VALUES(?,?,?,?,?,?,?) ON CONFLICT(object_key) DO UPDATE SET kind=excluded.kind,sha256=excluded.sha256,size_bytes=excluded.size_bytes,status=excluded.status,last_error=excluded.last_error,updated_at=excluded.updated_at`, key, kind, hash, size, status, detail, now())
	return err
}

// syncAPKs 以本地更新发布包目录为准：按 ABI 挑选最新版本同步上传，并清理不再保留的远端 APK；
// 包目录不可读时回退到数据库更新清单。
func (s *Server) syncAPKs(ctx context.Context, store objectstorage.Store) error {
	assets, err := s.loadUpdateBundle()
	if err != nil {
		return s.syncDBAPKs(ctx, store)
	}
	latest := map[string]*updateBundleAsset{}
	for i := range assets {
		item := &assets[i]
		current := latest[item.ABI]
		if current == nil {
			latest[item.ABI] = item
			continue
		}
		comparison, compareErr := compareVersions(current.Version, item.Version)
		if compareErr != nil {
			return compareErr
		}
		if comparison < 0 {
			latest[item.ABI] = item
		}
	}
	keep := map[string]bool{}
	var first error
	for _, item := range latest {
		key := fmt.Sprintf("apk/%s/%s.apk", item.Version, item.ABI)
		keep[key] = true
		if e := s.syncAPKObject(ctx, store, key, item.path, item.SHA256, item.SizeBytes); e != nil && first == nil {
			first = e
		}
	}
	if e := s.pruneAPKObjects(ctx, store, keep); first == nil {
		first = e
	}
	return first
}

// syncDBAPKs 在更新发布包目录不可读时回退数据库清单：按 ABI 选取最新且未撤回的版本执行同步与清理。
func (s *Server) syncDBAPKs(ctx context.Context, store objectstorage.Store) error {
	rows, err := s.DB.QueryContext(ctx, `SELECT m.version,m.abi,a.storage_path,a.size_bytes,a.sha256 FROM update_manifests m JOIN update_assets a ON a.id=m.asset_id WHERE NOT EXISTS(SELECT 1 FROM withdrawn_updates w WHERE w.manifest_id=m.id) AND m.platform='android' ORDER BY m.published_at DESC`)
	if err != nil {
		return err
	}
	// dbAPK 是从更新清单联表查询出的单条 APK 记录。
	type dbAPK struct {
		version, abi, path, hash string
		size                     int64
	}
	var records []dbAPK
	for rows.Next() {
		var item dbAPK
		if err = rows.Scan(&item.version, &item.abi, &item.path, &item.size, &item.hash); err != nil {
			rows.Close()
			return err
		}
		records = append(records, item)
	}
	if err = rows.Err(); err != nil {
		rows.Close()
		return err
	}
	if err = rows.Close(); err != nil {
		return err
	}
	latest := map[string]dbAPK{}
	for _, item := range records {
		old, exists := latest[item.abi]
		if !exists {
			latest[item.abi] = item
			continue
		}
		comparison, compareErr := compareVersions(old.version, item.version)
		if compareErr != nil {
			return compareErr
		}
		if comparison < 0 {
			latest[item.abi] = item
		}
	}
	keep := map[string]bool{}
	var first error
	for _, item := range latest {
		key := fmt.Sprintf("apk/%s/%s.apk", item.version, item.abi)
		if keep[key] {
			continue
		}
		keep[key] = true
		if e := s.syncAPKObject(ctx, store, key, item.path, item.hash, item.size); e != nil && first == nil {
			first = e
		}
	}
	if e := s.pruneAPKObjects(ctx, store, keep); e != nil && first == nil {
		first = e
	}
	return first
}

// pruneAPKObjects 删除同步表中不属于 keep 集合的远端 APK 对象及其记录，避免旧版本在存储中堆积。
func (s *Server) pruneAPKObjects(ctx context.Context, store objectstorage.Store, keep map[string]bool) error {
	rows, err := s.DB.QueryContext(ctx, `SELECT object_key FROM object_storage_sync WHERE kind='apk'`)
	if err != nil {
		return err
	}
	var keys []string
	for rows.Next() {
		var key string
		if err = rows.Scan(&key); err != nil {
			rows.Close()
			return err
		}
		if !keep[key] {
			keys = append(keys, key)
		}
	}
	if err = rows.Err(); err != nil {
		rows.Close()
		return err
	}
	if err = rows.Close(); err != nil {
		return err
	}
	for _, key := range keys {
		if err := store.Delete(ctx, key); err != nil {
			return err
		}
		if _, err := s.DB.ExecContext(ctx, `DELETE FROM object_storage_sync WHERE object_key=?`, key); err != nil {
			return err
		}
	}
	return nil
}

// syncThemes 遍历主题版本表，把全部主题包 blob 同步到对象存储的 themes/ 前缀下。
func (s *Server) syncThemes(ctx context.Context, store objectstorage.Store) error {
	rows, err := s.DB.QueryContext(ctx, `SELECT sha256,storage_key,size_bytes FROM theme_versions`)
	if err != nil {
		return err
	}
	// themeRecord 是一条待同步的主题版本记录。
	type themeRecord struct {
		hash, key string
		size      int64
	}
	var records []themeRecord
	for rows.Next() {
		var item themeRecord
		if err = rows.Scan(&item.hash, &item.key, &item.size); err != nil {
			rows.Close()
			return err
		}
		records = append(records, item)
	}
	if err = rows.Err(); err != nil {
		rows.Close()
		return err
	}
	if err = rows.Close(); err != nil {
		return err
	}
	var first error
	for _, item := range records {
		path := filepath.Join(s.Config.DataDir, "theme-blobs", item.key)
		if e := s.syncObject(ctx, store, "theme", "themes/"+item.hash+".noratheme", path, "application/octet-stream", item.hash, item.size); e != nil && first == nil {
			first = e
		}
	}
	return first
}

// syncFonts 遍历字体目录，把全部字体 blob 同步到对象存储的 fonts/ 前缀下。
func (s *Server) syncFonts(ctx context.Context, store objectstorage.Store) error {
	rows, err := s.DB.QueryContext(ctx, `SELECT sha256,storage_key,size_bytes,format FROM font_catalog`)
	if err != nil {
		return err
	}
	// fontRecord 是一条待同步的字体记录。
	type fontRecord struct {
		hash, key, format string
		size              int64
	}
	var records []fontRecord
	for rows.Next() {
		var item fontRecord
		if err = rows.Scan(&item.hash, &item.key, &item.size, &item.format); err != nil {
			rows.Close()
			return err
		}
		records = append(records, item)
	}
	if err = rows.Err(); err != nil {
		rows.Close()
		return err
	}
	if err = rows.Close(); err != nil {
		return err
	}
	var first error
	for _, item := range records {
		path := filepath.Join(s.Config.DataDir, "font-blobs", item.key)
		if e := s.syncObject(ctx, store, "font", "fonts/"+item.hash+"."+item.format, path, "font/"+item.format, item.hash, item.size); e != nil && first == nil {
			first = e
		}
	}
	return first
}
