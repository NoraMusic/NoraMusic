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

// Startup reconciles every resource, including previously failed uploads. The
// remote checksum check avoids sending unchanged files again.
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

func (s *Server) QueueObjectStorageSync() { s.queueObjectStorageSync() }
func (s *Server) queueObjectStorageSync() {
	if _, err := s.enqueueObjectSync(context.Background(), "all", "", "config", nil); err != nil {
		log.Printf("object storage sync queue failed: %v", err)
	}
}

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

// The caller holds syncRunMu so configuration changes and manual uploads cannot
// race this reconciliation.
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

func (s *Server) waitForObjectStorageSync() {
	s.syncCancel()
	done := make(chan struct{})
	go func() { s.syncWG.Wait(); close(done) }()
	select {
	case <-done:
	case <-time.After(15 * time.Second):
	}
}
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

type objectSyncItem struct {
	Kind, Key, Path, ContentType, Hash string
	Size                               int64
}

func (s *Server) syncObject(ctx context.Context, store objectstorage.Store, kind, key, path, contentType, hash string, size int64) error {
	return s.syncItem(ctx, store, objectSyncItem{kind, key, path, contentType, hash, size})
}

func (s *Server) syncAPKObject(ctx context.Context, store objectstorage.Store, key, localPath, hash string, size int64) error {
	return s.syncObject(ctx, store, "apk", key, localPath, "application/vnd.android.package-archive", hash, size)
}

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
		// Do not upload again when HEAD failed: we cannot know whether the
		// object already exists, and administrators need the actual failure.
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

// localObjectMatches verifies an existing remote object before uploading. New
// uploads carry SHA-256 metadata, while older/simple OSS uploads commonly only
// expose an ETag (the MD5 for a single-part upload). A size-only match is not
// sufficient because different files can have the same length. ETag is also a
// safe fallback when a provider returned stale or missing custom metadata.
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

func (s *Server) recordObjectSync(ctx context.Context, kind, key, hash string, size int64, status, detail string) error {
	_, err := s.DB.ExecContext(ctx, `INSERT INTO object_storage_sync(object_key,kind,sha256,size_bytes,status,last_error,updated_at) VALUES(?,?,?,?,?,?,?) ON CONFLICT(object_key) DO UPDATE SET kind=excluded.kind,sha256=excluded.sha256,size_bytes=excluded.size_bytes,status=excluded.status,last_error=excluded.last_error,updated_at=excluded.updated_at`, key, kind, hash, size, status, detail, now())
	return err
}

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
func (s *Server) syncDBAPKs(ctx context.Context, store objectstorage.Store) error {
	rows, err := s.DB.QueryContext(ctx, `SELECT m.version,m.abi,a.storage_path,a.size_bytes,a.sha256 FROM update_manifests m JOIN update_assets a ON a.id=m.asset_id WHERE NOT EXISTS(SELECT 1 FROM withdrawn_updates w WHERE w.manifest_id=m.id) AND m.platform='android' ORDER BY m.published_at DESC`)
	if err != nil {
		return err
	}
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

func (s *Server) syncThemes(ctx context.Context, store objectstorage.Store) error {
	rows, err := s.DB.QueryContext(ctx, `SELECT sha256,storage_key,size_bytes FROM theme_versions`)
	if err != nil {
		return err
	}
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

func (s *Server) syncFonts(ctx context.Context, store objectstorage.Store) error {
	rows, err := s.DB.QueryContext(ctx, `SELECT sha256,storage_key,size_bytes,format FROM font_catalog`)
	if err != nil {
		return err
	}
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
