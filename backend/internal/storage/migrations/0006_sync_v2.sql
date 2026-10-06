CREATE TABLE IF NOT EXISTS sync_entities (
 user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
 entity_type TEXT NOT NULL, entity_id TEXT NOT NULL, version INTEGER NOT NULL DEFAULT 1,
 payload_json TEXT NOT NULL, deleted_at INTEGER, updated_at INTEGER NOT NULL,
 PRIMARY KEY(user_id,entity_type,entity_id)
);
CREATE TABLE IF NOT EXISTS sync_events (
 user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE, event_id TEXT NOT NULL,
 event_type TEXT NOT NULL, track_key TEXT NOT NULL, track_snapshot_json TEXT NOT NULL,
 occurred_at TEXT NOT NULL, duration_ms INTEGER NOT NULL, completion_ratio REAL NOT NULL,
 source_platform TEXT, device_id TEXT NOT NULL, created_at INTEGER NOT NULL,
 PRIMARY KEY(user_id,event_id)
);
CREATE INDEX IF NOT EXISTS sync_events_user_occurred ON sync_events(user_id,occurred_at);
CREATE TABLE IF NOT EXISTS sync_daily_aggregates (
 user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE, day TEXT NOT NULL,
 track_key TEXT NOT NULL, artist_key TEXT NOT NULL DEFAULT '', source_platform TEXT NOT NULL DEFAULT '',
 play_count INTEGER NOT NULL DEFAULT 0, listened_ms INTEGER NOT NULL DEFAULT 0,
 completed_count INTEGER NOT NULL DEFAULT 0, skipped_count INTEGER NOT NULL DEFAULT 0,
 PRIMARY KEY(user_id,day,track_key,artist_key,source_platform)
);
CREATE TABLE IF NOT EXISTS sync_devices (
 user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE, device_id TEXT NOT NULL,
 cursor INTEGER NOT NULL DEFAULT 0, client_schema_version INTEGER NOT NULL DEFAULT 1,
 last_seen_at INTEGER NOT NULL, PRIMARY KEY(user_id,device_id)
);
CREATE TABLE IF NOT EXISTS sync_tombstones (
 user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE, entity_type TEXT NOT NULL,
 entity_id TEXT NOT NULL, version INTEGER NOT NULL, deleted_at INTEGER NOT NULL,
 PRIMARY KEY(user_id,entity_type,entity_id)
);
