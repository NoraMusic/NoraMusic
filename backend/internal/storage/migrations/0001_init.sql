CREATE TABLE users (
 id TEXT PRIMARY KEY, email TEXT NOT NULL UNIQUE, password_hash TEXT NOT NULL,
 role TEXT NOT NULL DEFAULT 'user' CHECK(role IN ('user','admin')),
 status TEXT NOT NULL DEFAULT 'active' CHECK(status IN ('active','disabled')),
 created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL, last_login_at INTEGER
);
CREATE TABLE sessions (
 id TEXT PRIMARY KEY, user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
 access_token_hash BLOB NOT NULL UNIQUE, refresh_token_hash BLOB NOT NULL UNIQUE,
 refresh_family_id TEXT NOT NULL, status TEXT NOT NULL DEFAULT 'active',
 created_at INTEGER NOT NULL, access_expires_at INTEGER NOT NULL, refresh_expires_at INTEGER NOT NULL
);
CREATE TABLE used_refresh_tokens (
 token_hash BLOB PRIMARY KEY, session_id TEXT NOT NULL REFERENCES sessions(id) ON DELETE CASCADE,
 used_at INTEGER NOT NULL
);
CREATE TABLE idempotency_records (
 scope TEXT NOT NULL, actor_id TEXT NOT NULL, operation_id TEXT NOT NULL,
 request_hash TEXT NOT NULL, response_json TEXT NOT NULL, created_at INTEGER NOT NULL,
 PRIMARY KEY(scope,actor_id,operation_id)
);
CREATE TABLE playlists (
 id TEXT PRIMARY KEY, owner_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
 title TEXT NOT NULL, description TEXT, version INTEGER NOT NULL DEFAULT 1,
 is_public INTEGER NOT NULL DEFAULT 0, created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL
);
CREATE TABLE playlist_entries (
 id TEXT PRIMARY KEY, playlist_id TEXT NOT NULL REFERENCES playlists(id) ON DELETE CASCADE,
 track_key TEXT NOT NULL, snapshot_json TEXT NOT NULL, position INTEGER NOT NULL,
 added_at INTEGER NOT NULL, UNIQUE(playlist_id,track_key)
);
CREATE TABLE sync_changes (
 sequence INTEGER PRIMARY KEY AUTOINCREMENT, user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
 entity_type TEXT NOT NULL, entity_id TEXT NOT NULL, operation TEXT NOT NULL,
 version INTEGER NOT NULL, payload_json TEXT NOT NULL, created_at INTEGER NOT NULL
);
CREATE INDEX sync_changes_user_seq ON sync_changes(user_id,sequence);
CREATE TABLE sync_retention (
 user_id TEXT PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
 min_supported_cursor INTEGER NOT NULL DEFAULT 0
);
CREATE TABLE shares (
 id TEXT PRIMARY KEY, creator_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
 share_type TEXT NOT NULL, target_id TEXT NOT NULL, title TEXT NOT NULL,
 snapshot_json TEXT NOT NULL, access_policy TEXT NOT NULL,
 status TEXT NOT NULL DEFAULT 'active', expires_at INTEGER, created_at INTEGER NOT NULL
);
CREATE TABLE backups (
 id TEXT PRIMARY KEY, owner_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
 schema_version INTEGER NOT NULL, checksum TEXT NOT NULL, size_bytes INTEGER NOT NULL,
 storage_path TEXT NOT NULL, status TEXT NOT NULL DEFAULT 'available',
 created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL
);
CREATE TABLE rooms (
 id TEXT PRIMARY KEY, owner_id TEXT NOT NULL REFERENCES users(id),
 name TEXT NOT NULL, room_type TEXT NOT NULL, join_policy TEXT NOT NULL,
 access_code_hash TEXT, status TEXT NOT NULL DEFAULT 'active', version INTEGER NOT NULL DEFAULT 1,
 playback_json TEXT NOT NULL, created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL, expires_at INTEGER
);
CREATE TABLE room_members (
 room_id TEXT NOT NULL REFERENCES rooms(id) ON DELETE CASCADE,
 user_id TEXT NOT NULL REFERENCES users(id), role TEXT NOT NULL,
 joined_at INTEGER NOT NULL, left_at INTEGER, PRIMARY KEY(room_id,user_id)
);
CREATE TABLE room_items (
 id TEXT PRIMARY KEY, room_id TEXT NOT NULL REFERENCES rooms(id) ON DELETE CASCADE,
 track_key TEXT NOT NULL, snapshot_json TEXT NOT NULL, position INTEGER NOT NULL,
 requested_by TEXT NOT NULL REFERENCES users(id), created_at INTEGER NOT NULL
);
CREATE INDEX room_items_order ON room_items(room_id,position);
CREATE TABLE room_messages (
 id TEXT PRIMARY KEY, room_id TEXT NOT NULL REFERENCES rooms(id) ON DELETE CASCADE,
 sender_id TEXT NOT NULL REFERENCES users(id), body TEXT NOT NULL, created_at INTEGER NOT NULL
);
CREATE TABLE room_operations (
 room_id TEXT NOT NULL REFERENCES rooms(id) ON DELETE CASCADE,
 operation_id TEXT NOT NULL, actor_id TEXT NOT NULL REFERENCES users(id),
 request_hash TEXT NOT NULL, result_json TEXT NOT NULL, resulting_version INTEGER NOT NULL,
 created_at INTEGER NOT NULL, PRIMARY KEY(room_id,operation_id)
);
CREATE TABLE update_assets (
 id TEXT PRIMARY KEY, storage_path TEXT NOT NULL, size_bytes INTEGER NOT NULL,
 sha256 TEXT NOT NULL, created_at INTEGER NOT NULL
);
CREATE TABLE update_manifests (
 id TEXT PRIMARY KEY, platform TEXT NOT NULL, version TEXT NOT NULL,
 min_supported_version TEXT NOT NULL, asset_id TEXT NOT NULL REFERENCES update_assets(id),
 release_notes TEXT NOT NULL, signature TEXT NOT NULL, published_at INTEGER NOT NULL,
 UNIQUE(platform,version)
);
