package server

import (
	"context"
	"encoding/json"
	"errors"
	"net/http"
	"os"
	"path/filepath"
)

// 管理列表和单包同步共用这份清单。镜像提供当前 APK，SQLite 保留历史发布和下架记录。
// 只有完全相同的包才沿用导入时的 ID 与发布时间。
const adminUpdateCatalog = `
	WITH bundled AS (
		SELECT key AS position, value->>'$.version' AS version, value->>'$.abi' AS abi,
			value->>'$.sha256' AS sha256, value->>'$.sizeBytes' AS size_bytes, value->>'$.asset' AS asset
		FROM json_each(?)
	), imported AS (
		SELECT m.id,m.platform,m.version,m.abi,m.published_at,a.sha256,a.size_bytes,a.storage_path,
			CASE WHEN w.manifest_id IS NULL THEN 'published' ELSE 'withdrawn' END AS status
		FROM update_manifests m JOIN update_assets a ON a.id=m.asset_id
		LEFT JOIN withdrawn_updates w ON w.manifest_id=m.id
	), releases(id,manifest_id,platform,version,abi,published_at,sha256,size_bytes,storage_path,status,bundle_position) AS (
		SELECT COALESCE(i.id,'bundle_'||b.version||'_'||b.abi||'_'||b.sha256),i.id,'android',
			b.version,b.abi,i.published_at,b.sha256,b.size_bytes,b.asset,COALESCE(i.status,'published'),b.position
		FROM bundled b LEFT JOIN imported i ON i.platform='android' AND i.version=b.version AND i.abi=b.abi
			AND i.sha256=b.sha256 AND i.size_bytes=b.size_bytes
		UNION ALL
		SELECT i.id,i.id,i.platform,i.version,i.abi,i.published_at,i.sha256,i.size_bytes,i.storage_path,i.status,NULL
		FROM imported i WHERE NOT EXISTS (
			SELECT 1 FROM bundled b WHERE i.platform='android' AND b.version=i.version AND b.abi=i.abi
		)
	) `

func (s *Server) adminUpdateBundleJSON() (string, error) {
	assets, err := s.loadUpdateBundle()
	if errors.Is(err, os.ErrNotExist) {
		return "[]", nil
	}
	if err != nil {
		return "", err
	}
	data, err := json.Marshal(assets)
	return string(data), err
}

func (s *Server) adminListUpdates(w http.ResponseWriter, r *http.Request) error {
	bundle, err := s.adminUpdateBundleJSON()
	if err != nil {
		return err
	}
	return s.adminRows(w, r, adminUpdateCatalog+`
		SELECT r.id,r.manifest_id,r.platform,r.version,r.abi,r.published_at,r.sha256,r.size_bytes,r.status,
			CASE WHEN r.bundle_position IS NULL THEN 'database' ELSE 'bundle' END AS release_source,
			COALESCE(os.status,'unverified') AS oss_status,os.last_error AS oss_error
		FROM releases r LEFT JOIN object_storage_sync os ON os.kind='apk'
			AND os.object_key='apk/'||r.version||'/'||r.abi||'.apk' AND os.sha256=r.sha256 AND os.size_bytes=r.size_bytes
		ORDER BY r.bundle_position IS NULL,r.bundle_position,r.published_at DESC,r.id LIMIT 200`, bundle)
}

func (s *Server) adminAPKSyncItem(ctx context.Context, target, version, abi string) (objectSyncItem, error) {
	bundle, err := s.adminUpdateBundleJSON()
	if err != nil {
		return objectSyncItem{}, err
	}
	var asset updateBundleAsset
	var bundled bool
	err = s.DB.QueryRowContext(ctx, adminUpdateCatalog+`
		SELECT version,abi,sha256,size_bytes,storage_path,bundle_position IS NOT NULL
		FROM releases WHERE id=? AND platform='android' AND status='published'
			AND (?='' OR version=?) AND (?='' OR abi=?)`, bundle, target, version, version, abi, abi).
		Scan(&asset.Version, &asset.ABI, &asset.SHA256, &asset.SizeBytes, &asset.path, &bundled)
	if err != nil {
		return objectSyncItem{}, err
	}
	if bundled {
		asset.path = filepath.Join(filepath.Dir(s.updateManifestPath()), asset.path)
	}
	return apkSyncItem(asset), nil
}
