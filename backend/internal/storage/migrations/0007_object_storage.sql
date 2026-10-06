CREATE TABLE object_storage_config(
  id INTEGER PRIMARY KEY CHECK(id=1),
  provider TEXT NOT NULL CHECK(provider IN ('none','aliyun','tencent','qiniu')),
  endpoint TEXT NOT NULL DEFAULT '',
  region TEXT NOT NULL DEFAULT '',
  bucket TEXT NOT NULL DEFAULT '',
  app_id TEXT NOT NULL DEFAULT '',
  secret_ciphertext BLOB NOT NULL DEFAULT X'',
  public_base TEXT NOT NULL DEFAULT '',
  prefix TEXT NOT NULL DEFAULT '',
  revision INTEGER NOT NULL DEFAULT 1,
  updated_at INTEGER NOT NULL,
  full_sync_at INTEGER,
  last_sync_at INTEGER,
  last_sync_status TEXT NOT NULL DEFAULT 'idle',
  last_sync_error TEXT NOT NULL DEFAULT ''
);
INSERT INTO object_storage_config(id,provider,updated_at) VALUES(1,'none',0);

CREATE TABLE object_storage_sync(
  object_key TEXT PRIMARY KEY,
  kind TEXT NOT NULL,
  sha256 TEXT NOT NULL,
  size_bytes INTEGER NOT NULL,
  status TEXT NOT NULL,
  last_error TEXT NOT NULL DEFAULT '',
  updated_at INTEGER NOT NULL
);
