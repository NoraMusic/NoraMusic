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

// siteAsset 是官网下载页展示的单条 APK 资产：ABI、大小、SHA-256 与下载地址。
type siteAsset struct {
	ABI       string `json:"abi"`
	SizeBytes int64  `json:"sizeBytes"`
	SHA256    string `json:"sha256"`
	URL       string `json:"url"`
}

// siteReleaseInfo 是官网展示的最新发布信息：版本、最低兼容版本、
// 更新说明与各 ABI 资产列表。
type siteReleaseInfo struct {
	Version             string      `json:"version"`
	MinSupportedVersion string      `json:"minSupportedVersion"`
	ReleaseNotes        string      `json:"releaseNotes"`
	PublishedAt         int64       `json:"publishedAt"`
	Assets              []siteAsset `json:"assets"`
}

// siteIndex 处理 GET /：公开官网首页，返回内嵌的静态 HTML，禁用缓存
// 以便发布信息随资产接口即时生效。非根路径返回 404。
func (s *Server) siteIndex(w http.ResponseWriter, r *http.Request) error {
	if r.URL.Path != "/" {
		return fail(404, "NOT_FOUND")
	}
	w.Header().Set("Content-Type", "text/html; charset=utf-8")
	w.Header().Set("Cache-Control", "no-cache")
	_, err := w.Write(siteIndexHTML)
	return err
}

// loadSiteRelease 组装官网展示的最新 Android 发布信息：优先读本地更新包
// 清单（取版本号最大的一条并聚合同版本的全部 ABI），清单不存在时回退到
// 数据库更新表；已撤回（withdrawn）的版本一律排除。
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

// siteRelease 处理 GET /api/v1/site/release：公开接口，无鉴权要求。
// 返回官网用的最新发布信息；响应设 no-store，防止 CDN 缓存过期版本。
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

// downloadAPK 处理 GET /download/apk：公开接口，官网 APK 下载入口。
// abi 查询参数缺省按 arm64；优先走本地更新包清单，回退数据库时排除已撤回
// 版本。若配置了对象存储且存在对应远端文件则 302 到临时签名 URL 分流带宽。
// 为什么校验存储路径必须以 updates 根目录为前缀：数据库里的 storage_path
// 可能被运维数据污染，前缀校验阻止借下载接口读取数据目录之外的任意文件。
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
		if wantsObjectStorageDownload(r) {
			remoteKey := fmt.Sprintf("apk/%s/%s.apk", selected.Version, selected.ABI)
			if remote := s.temporaryObjectURL(r.Context(), remoteKey); remote != "" {
				http.Redirect(w, r, remote, http.StatusFound)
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
