package server

import (
	"context"
	"database/sql"
	"errors"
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

func (s *Server) updates(w http.ResponseWriter, r *http.Request) error {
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
	respond(w, r, 200, map[string]any{"upToDate": comparison >= 0, "version": version, "abi": selectedABI, "minSupportedVersion": min, "assetId": aid, "releaseNotes": notes, "signature": signature, "sizeBytes": size, "sha256": sha})
	return nil
}

func (s *Server) updateAsset(w http.ResponseWriter, r *http.Request) error {
	aid, err := pathID(r, "id")
	if err != nil {
		return err
	}
	var path string
	err = s.DB.QueryRowContext(r.Context(), `SELECT storage_path FROM update_assets WHERE id=? AND EXISTS(SELECT 1 FROM update_manifests m WHERE m.asset_id=update_assets.id AND NOT EXISTS(SELECT 1 FROM withdrawn_updates w WHERE w.manifest_id=m.id))`, aid).Scan(&path)
	if errors.Is(err, sql.ErrNoRows) {
		return fail(404, "NOT_FOUND")
	}
	if err != nil {
		return err
	}
	root := filepath.Join(s.Config.DataDir, "updates")
	clean := filepath.Clean(path)
	if !strings.HasPrefix(clean, root+string(os.PathSeparator)) {
		return fail(503, "UPDATE_UNAVAILABLE")
	}
	file, err := os.Open(clean)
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
	w.Header().Set("Content-Type", "application/octet-stream")
	http.ServeContent(w, r, aid, info.ModTime(), file)
	return nil
}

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
	})
	return nil
}

func (s *Server) Cleanup() error {
	if _, err := s.DB.Exec(`DELETE FROM admin_challenges WHERE expires_at<?`, now()); err != nil {
		return err
	}
	if _, err := s.DB.Exec(`DELETE FROM admin_web_sessions WHERE expires_at<? OR last_seen<?`, now(), now()-30*time.Minute.Milliseconds()); err != nil {
		return err
	}
	return s.cleanupFiles()
}
