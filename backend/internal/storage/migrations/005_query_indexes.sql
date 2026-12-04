-- Equality filters followed by the columns used for sorting or range scans.
CREATE INDEX sessions_user_status_refresh ON sessions(user_id,status,refresh_expires_at);
CREATE INDEX users_created ON users(created_at DESC);
CREATE INDEX playlists_owner_updated ON playlists(owner_id,updated_at DESC);
CREATE INDEX playlist_entries_position ON playlist_entries(playlist_id,position,track_key);
CREATE INDEX room_messages_room_created ON room_messages(room_id,created_at DESC);
CREATE INDEX theme_versions_latest ON theme_versions(theme_id,created_at DESC,id DESC);
CREATE INDEX update_manifests_platform_published ON update_manifests(platform,published_at DESC,version,abi);
CREATE INDEX update_manifests_asset_published ON update_manifests(asset_id,published_at DESC);
CREATE INDEX backups_created ON backups(created_at DESC);

-- Keep indexes small for queries that only access available backups or deletions.
CREATE INDEX backups_available_path ON backups(storage_path) WHERE status='available';
CREATE INDEX sync_changes_deleted_playlist ON sync_changes(user_id,entity_id,sequence DESC)
  WHERE entity_type='playlist' AND operation='delete';
CREATE INDEX sync_changes_created_user ON sync_changes(created_at,user_id);

-- Existing UNIQUE constraints still index admins(username) and theme_ratings(theme_id,user_id).
DROP INDEX IF EXISTS idx_admins_username;
DROP INDEX IF EXISTS idx_theme_ratings_theme_id;
