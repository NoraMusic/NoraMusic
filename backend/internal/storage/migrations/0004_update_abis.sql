CREATE TABLE update_manifests_v2 (
 id TEXT PRIMARY KEY, platform TEXT NOT NULL, version TEXT NOT NULL,
 abi TEXT NOT NULL DEFAULT 'universal'
   CHECK(abi IN ('armeabi-v7a','arm64-v8a','universal')),
 min_supported_version TEXT NOT NULL, asset_id TEXT NOT NULL REFERENCES update_assets(id),
 release_notes TEXT NOT NULL, signature TEXT NOT NULL, published_at INTEGER NOT NULL,
 UNIQUE(platform,version,abi)
);
INSERT INTO update_manifests_v2(
 id,platform,version,abi,min_supported_version,asset_id,release_notes,signature,published_at
)
SELECT id,platform,version,'universal',min_supported_version,asset_id,release_notes,signature,published_at
FROM update_manifests;
DROP TABLE update_manifests;
ALTER TABLE update_manifests_v2 RENAME TO update_manifests;
