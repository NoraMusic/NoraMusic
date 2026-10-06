package server

import (
	"context"
	"database/sql"
	_ "embed"
	"errors"
	"fmt"
	"net/http"
	"os"
	"path/filepath"
	"strings"

	"github.com/mynora/noramusic/backend/internal/maintenance"
)

//go:embed site/index.html
var siteIndexHTML []byte

type siteAsset struct {
	ABI       string `json:"abi"`
	SizeBytes int64  `json:"sizeBytes"`
	SHA256    string `json:"sha256"`
	URL       string `json:"url"`
}

type siteReleaseInfo struct {
	Version             string      `json:"version"`
	MinSupportedVersion string      `json:"minSupportedVersion"`
	ReleaseNotes        string      `json:"releaseNotes"`
	PublishedAt         int64       `json:"publishedAt"`
	Assets              []siteAsset `json:"assets"`
}

func (s *Server) siteIndex(w http.ResponseWriter, r *http.Request) error {
	if r.URL.Path != "/" {
		return fail(404, "NOT_FOUND")
	}
	w.Header().Set("Content-Type", "text/html; charset=utf-8")
	w.Header().Set("Cache-Control", "no-cache")
	_, err := w.Write(siteIndexHTML)
	return err
}

func (s *Server) loadSiteRelease(ctx context.Context) (*siteReleaseInfo, error) {
	if assets, err := s.loadUpdateBundle(); err == nil {
		var latest *updateBundleAsset
		for i := range assets {
			item := &assets[i]
			if latest == nil {
				latest = item
				continue
			}
			comparison, compareErr := compareVersions(latest.Version, item.Version)
			if compareErr != nil {
				return nil, compareErr
			}
			if comparison < 0 {
				latest = item
			}
		}
		if latest == nil {
			return nil, sql.ErrNoRows
		}
		info := &siteReleaseInfo{
			Version:             latest.Version,
			MinSupportedVersion: latest.MinVersion,
			ReleaseNotes:        latest.Notes,
		}
		for _, item := range assets {
			if item.Version != latest.Version {
				continue
			}
			info.Assets = append(info.Assets, siteAsset{
				ABI: item.ABI, SizeBytes: item.SizeBytes, SHA256: item.SHA256,
				URL: "download/apk?abi=" + item.ABI,
			})
		}
		return info, nil
	} else if !errors.Is(err, os.ErrNotExist) {
		return nil, err
	}
	info := &siteReleaseInfo{}
	err := s.DB.QueryRowContext(ctx, `SELECT version,min_supported_version,release_notes,published_at
		FROM update_manifests WHERE NOT EXISTS(SELECT 1 FROM withdrawn_updates w WHERE w.manifest_id=update_manifests.id) AND platform='android' ORDER BY published_at DESC LIMIT 1`).
		Scan(&info.Version, &info.MinSupportedVersion, &info.ReleaseNotes, &info.PublishedAt)
	if err != nil {
		return nil, err
	}
	rows, err := s.DB.QueryContext(ctx, `SELECT m.abi,a.size_bytes,a.sha256
		FROM update_manifests m JOIN update_assets a ON a.id=m.asset_id
		WHERE NOT EXISTS(SELECT 1 FROM withdrawn_updates w WHERE w.manifest_id=m.id) AND m.platform='android' AND m.version=? ORDER BY m.abi`, info.Version)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	for rows.Next() {
		var asset siteAsset
		if err = rows.Scan(&asset.ABI, &asset.SizeBytes, &asset.SHA256); err != nil {
			return nil, err
		}
		asset.URL = "download/apk?abi=" + asset.ABI
		info.Assets = append(info.Assets, asset)
	}
	return info, rows.Err()
}

func (s *Server) siteRelease(w http.ResponseWriter, r *http.Request) error {
	w.Header().Set("Cache-Control", "no-store")
	info, err := s.loadSiteRelease(r.Context())
	if errors.Is(err, sql.ErrNoRows) {
		return fail(404, "NO_RELEASE")
	}
	if err != nil {
		return err
	}
	respond(w, r, 200, info)
	return nil
}

func (s *Server) downloadAPK(w http.ResponseWriter, r *http.Request) error {
	raw := r.URL.Query().Get("abi")
	if raw == "" {
		raw = maintenance.ABIARM64
	}
	abi, err := maintenance.NormalizeABI(raw)
	if err != nil {
		return fail(400, "INVALID_ABI")
	}
	if assets, err := s.loadUpdateBundle(); err == nil {
		selected, err := selectUpdateAsset(assets, abi)
		if err != nil {
			return err
		}
		if selected == nil {
			return fail(404, "NO_RELEASE")
		}
		filename := fmt.Sprintf("nora-music-%s-%s.apk", selected.Version, selected.ABI)
		if store, _ := s.currentObjectStorage(); store != nil {
			remoteKey := fmt.Sprintf("apk/%s/%s.apk", selected.Version, selected.ABI)
			if _, headErr := store.Head(r.Context(), remoteKey); headErr == nil {
				http.Redirect(w, r, store.PublicURL(remoteKey), http.StatusFound)
				return nil
			}
		}
		return serveUpdateAsset(w, r, selected.path, filename)
	} else if !errors.Is(err, os.ErrNotExist) {
		return err
	}
	var version, selectedABI, path string
	err = s.DB.QueryRowContext(r.Context(), `SELECT m.version,m.abi,a.storage_path
		FROM update_manifests m JOIN update_assets a ON a.id=m.asset_id
		WHERE NOT EXISTS(SELECT 1 FROM withdrawn_updates w WHERE w.manifest_id=m.id) AND m.platform='android' AND (m.abi=? OR m.abi='universal')
		ORDER BY CASE WHEN m.abi=? THEN 0 ELSE 1 END, m.published_at DESC LIMIT 1`, abi, abi).
		Scan(&version, &selectedABI, &path)
	if errors.Is(err, sql.ErrNoRows) {
		return fail(404, "NO_RELEASE")
	}
	if err != nil {
		return err
	}
	filename := fmt.Sprintf("nora-music-%s-%s.apk", version, selectedABI)
	if store, _ := s.currentObjectStorage(); store != nil {
		remoteKey := fmt.Sprintf("apk/%s/%s.apk", version, selectedABI)
		if _, headErr := store.Head(r.Context(), remoteKey); headErr == nil {
			http.Redirect(w, r, store.PublicURL(remoteKey), http.StatusFound)
			return nil
		}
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
	w.Header().Set("Content-Type", "application/vnd.android.package-archive")
	w.Header().Set("Content-Disposition", fmt.Sprintf("attachment; filename=%q", filename))
	http.ServeContent(w, r, filename, info.ModTime(), file)
	return nil
}
