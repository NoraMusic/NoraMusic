package server

import (
	"context"
	"database/sql"
	"errors"
	"fmt"
	"net/http"
	"os"
	"path/filepath"
	"strconv"
	"strings"
	"syscall"
	"time"

	"github.com/mynora/noramusic/backend/internal/maintenance"
	"github.com/mynora/noramusic/backend/internal/storage"
)

// compareVersions 比较 x.y.z 三段式语义化版本，返回 -1/0/1；
// 任一段非数字或格式不符时按 INVALID_VERSION 拒绝。
func compareVersions(current, available string) (int, error) {
	left, right := strings.Split(current, "."), strings.Split(available, ".")
	if len(left) != 3 || len(right) != 3 || len(current) > 32 {
		return 0, fail(400, "INVALID_VERSION")
	}
	var currentParts, availableParts [3]uint64
	for i := range 3 {
		a, ea := strconv.ParseUint(left[i], 10, 32)
		b, eb := strconv.ParseUint(right[i], 10, 32)
		if ea != nil || eb != nil {
			return 0, fail(400, "INVALID_VERSION")
		}
		currentParts[i], availableParts[i] = a, b
	}
	for i := range 3 {
		if currentParts[i] < availableParts[i] {
			return -1, nil
		}
		if currentParts[i] > availableParts[i] {
			return 1, nil
		}
	}
	return 0, nil
}

// updates GET /api/v1/updates：无需登录的安卓更新检查接口，按 platform 与
// abi 选择最新未撤回的更新清单，返回版本、最低支持版本、签名、SHA-256 等；
// 存在静态更新包目录时优先读盘，否则查询数据库；客户端声明支持时可给出对象存储临时下载地址。
func (s *Server) updates(w http.ResponseWriter, r *http.Request) error {
	w.Header().Set("Cache-Control", "no-store")
	if r.URL.Query().Get("platform") != "android" {
		return fail(400, "INVALID_PLATFORM")
	}
	abi := r.URL.Query().Get("abi")
	if abi == "" {
		abi = "universal"
	}
	if _, err := maintenance.NormalizeABI(abi); err != nil {
		return fail(400, "INVALID_ABI")
	}
	current := r.URL.Query().Get("currentVersion")
	if current == "" {
		return fail(400, "INVALID_VERSION")
	}
	if _, err := compareVersions(current, "0.0.0"); err != nil {
		return err
	}
	if assets, err := s.loadUpdateBundle(); err == nil {
		selected, err := selectUpdateAsset(assets, abi)
		if err != nil {
			return err
		}
		if selected == nil {
			respond(w, r, 200, map[string]any{"available": false})
			return nil
		}
		comparison, err := compareVersions(current, selected.Version)
		if err != nil {
			return err
		}
		downloadURL := ""
		if wantsObjectStorageDownload(r) {
			downloadURL = s.temporaryObjectURL(r.Context(), fmt.Sprintf("apk/%s/%s.apk", selected.Version, selected.ABI))
		}
		respond(w, r, 200, map[string]any{
			"upToDate":            comparison >= 0,
			"version":             selected.Version,
			"abi":                 selected.ABI,
			"minSupportedVersion": selected.MinVersion,
			"assetId":             selected.SHA256,
			"releaseNotes":        selected.Notes,
			"signature":           selected.Signature,
			"sizeBytes":           selected.SizeBytes,
			"sha256":              selected.SHA256,
			"downloadUrl":         downloadURL,
		})
		return nil
	} else if !errors.Is(err, os.ErrNotExist) {
		return err
	}
	rows, err := s.DB.QueryContext(r.Context(), `SELECT m.version,m.abi,m.min_supported_version,m.asset_id,m.release_notes,m.signature,a.size_bytes,a.sha256
		FROM update_manifests m JOIN update_assets a ON a.id=m.asset_id
		WHERE NOT EXISTS (SELECT 1 FROM withdrawn_updates w WHERE w.manifest_id=m.id) AND m.platform='android' AND (m.abi=? OR m.abi='universal')
		ORDER BY CASE WHEN m.abi=? THEN 0 ELSE 1 END, m.published_at DESC LIMIT 1`, abi, abi)
	if err != nil {
		return err
	}
	defer rows.Close()
	if !rows.Next() {
		respond(w, r, 200, map[string]any{"available": false})
		return nil
	}
	var version, selectedABI, min, aid, notes, signature, sha string
	var size int64
	if err = rows.Scan(&version, &selectedABI, &min, &aid, &notes, &signature, &size, &sha); err != nil {
		return err
	}
	comparison, err := compareVersions(current, version)
	if err != nil {
		return err
	}
	downloadURL := ""
	if wantsObjectStorageDownload(r) {
		downloadURL = s.temporaryObjectURL(r.Context(), fmt.Sprintf("apk/%s/%s.apk", version, selectedABI))
	}
	respond(w, r, 200, map[string]any{"upToDate": comparison >= 0, "version": version, "abi": selectedABI, "minSupportedVersion": min, "assetId": aid, "releaseNotes": notes, "signature": signature, "sizeBytes": size, "sha256": sha, "downloadUrl": downloadURL})
	return nil
}

// updateAsset GET /api/v1/updates/assets/{id}：无需登录。按资产 ID 下发更新包：
// 客户端声明支持对象存储下载时优先 302 到临时签名链接，否则校验存储路径
// 未逃逸出 updates 根目录后从本地回传。
func (s *Server) updateAsset(w http.ResponseWriter, r *http.Request) error {
	aid, err := pathID(r, "id")
	if err != nil {
		return err
	}
	if assets, err := s.loadUpdateBundle(); err == nil {
		selected, err := findUpdateAsset(assets, aid)
		if errors.Is(err, sql.ErrNoRows) {
			return fail(404, "NOT_FOUND")
		}
		if err != nil {
			return err
		}
		if wantsObjectStorageDownload(r) {
			remoteKey := fmt.Sprintf("apk/%s/%s.apk", selected.Version, selected.ABI)
			if remote := s.temporaryObjectURL(r.Context(), remoteKey); remote != "" {
				http.Redirect(w, r, remote, http.StatusFound)
				return nil
			}
		}
		return serveUpdateAsset(w, r, selected.path, aid)
	} else if !errors.Is(err, os.ErrNotExist) {
		return err
	}
	var path, version, selectedABI string
	err = s.DB.QueryRowContext(r.Context(), `SELECT a.storage_path,m.version,m.abi FROM update_assets a JOIN update_manifests m ON m.asset_id=a.id WHERE a.id=? AND NOT EXISTS(SELECT 1 FROM withdrawn_updates w WHERE w.manifest_id=m.id) ORDER BY m.published_at DESC LIMIT 1`, aid).Scan(&path, &version, &selectedABI)
	if errors.Is(err, sql.ErrNoRows) {
		return fail(404, "NOT_FOUND")
	}
	if err != nil {
		return err
	}
	if wantsObjectStorageDownload(r) {
		remoteKey := fmt.Sprintf("apk/%s/%s.apk", version, selectedABI)
		if remote := s.temporaryObjectURL(r.Context(), remoteKey); remote != "" {
			http.Redirect(w, r, remote, http.StatusFound)
			return nil
		}
	}
	root := filepath.Join(s.Config.DataDir, "updates")
	clean := filepath.Clean(path)
	if !strings.HasPrefix(clean, root+string(os.PathSeparator)) {
		return fail(503, "UPDATE_UNAVAILABLE")
	}
	return serveUpdateAsset(w, r, clean, aid)
}

// serveUpdateAsset 从本地磁盘回传更新包文件；文件缺失返回 503，
// APK 文件名附带安卓安装包专用 Content-Type 与下载头。
func serveUpdateAsset(w http.ResponseWriter, r *http.Request, path, name string) error {
	file, err := os.Open(path)
	if errors.Is(err, os.ErrNotExist) {
		return fail(503, "UPDATE_UNAVAILABLE")
	}
	if err != nil {
		return err
	}
	defer file.Close()
	info, err := file.Stat()
	if err != nil {
		return err
	}
	if strings.HasSuffix(name, ".apk") {
		w.Header().Set("Content-Type", "application/vnd.android.package-archive")
		w.Header().Set("Content-Disposition", fmt.Sprintf("attachment; filename=%q", name))
	} else {
		w.Header().Set("Content-Type", "application/octet-stream")
	}
	http.ServeContent(w, r, name, info.ModTime(), file)
	return nil
}

// diagnostics GET /api/v1/diagnostics：仅 admin 角色可访问。返回迁移版本、
// 数据库健康、日志模式、磁盘可用状态、活跃房间/连接数、服务端故障计数与
// 对象存储配置概况，供运维巡检。
func (s *Server) diagnostics(w http.ResponseWriter, r *http.Request) error {
	if current(r).Role != "admin" {
		return fail(403, "FORBIDDEN")
	}
	ctx, cancel := context.WithTimeout(r.Context(), 5*time.Second)
	defer cancel()
	version, err := storage.Version(ctx, s.DB)
	if err != nil {
		return err
	}
	var mode string
	if err = s.DB.QueryRowContext(ctx, "PRAGMA journal_mode").Scan(&mode); err != nil {
		return err
	}
	var disk syscall.Statfs_t
	diskHealthy := syscall.Statfs(s.Config.DataDir, &disk) == nil
	respond(w, r, 200, map[string]any{
		"migrationVersion": version, "databaseHealthy": true, "journalMode": mode,
		"assetStorageHealthy": diskHealthy, "activeRooms": s.rooms.count(),
		"activeConnections": s.rooms.connections(), "serverFailures": s.failures.Load(),
		"objectStorage": func() map[string]any {
			_, cfg := s.currentObjectStorage()
			return map[string]any{"enabled": cfg.Provider != "none", "provider": cfg.Provider, "status": cfg.LastStatus, "fullSyncAt": cfg.FullSyncAt, "lastError": cfg.LastError}
		}(),
	})
	return nil
}

// Cleanup 定期维护入口：清理过期的管理挑战与闲置的管理会话，
// 再委托 cleanupFiles 完成备份文件删除与孤儿文件回收。
func (s *Server) Cleanup() error {
	if _, err := s.DB.Exec(`DELETE FROM admin_challenges WHERE expires_at<?`, now()); err != nil {
		return err
	}
	if _, err := s.DB.Exec(`DELETE FROM admin_web_sessions WHERE expires_at<? OR last_seen<?`, now(), now()-30*time.Minute.Milliseconds()); err != nil {
		return err
	}
	return s.cleanupFiles()
}
