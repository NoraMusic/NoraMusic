-- Legacy draft tables remain for recovery, but their credentials never authorize the new API.
UPDATE admins SET active=0;
UPDATE admin_sessions SET revoked=1;
CREATE TABLE admin_grants(user_id TEXT PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE, role TEXT NOT NULL CHECK(role IN ('owner','admin','themes','reader')));
INSERT INTO admin_grants SELECT id,'owner' FROM users WHERE role='admin';
CREATE TABLE admin_web_sessions(token_hash BLOB PRIMARY KEY,user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,csrf TEXT NOT NULL,created_at INTEGER NOT NULL,last_seen INTEGER NOT NULL,expires_at INTEGER NOT NULL,mfa INTEGER NOT NULL DEFAULT 0);
CREATE TABLE admin_totp(user_id TEXT PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,secret BLOB NOT NULL,last_counter INTEGER NOT NULL DEFAULT -1);
CREATE TABLE admin_challenges(token_hash BLOB PRIMARY KEY,user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,pending_secret BLOB,expires_at INTEGER NOT NULL,attempts INTEGER NOT NULL DEFAULT 0);
CREATE TABLE instance_policy(id INTEGER PRIMARY KEY CHECK(id=1),revision INTEGER NOT NULL,document TEXT NOT NULL);
CREATE TABLE management_audit(id TEXT PRIMARY KEY,actor TEXT NOT NULL,action TEXT NOT NULL,target TEXT NOT NULL,created_at INTEGER NOT NULL);
CREATE TABLE theme_catalog(id TEXT PRIMARY KEY,package_id TEXT NOT NULL UNIQUE,name TEXT NOT NULL,author TEXT NOT NULL,description TEXT NOT NULL,tags TEXT NOT NULL,created_by TEXT NOT NULL REFERENCES users(id),published_version TEXT,created_at INTEGER NOT NULL);
CREATE TABLE theme_versions(id TEXT PRIMARY KEY,theme_id TEXT NOT NULL REFERENCES theme_catalog(id),version TEXT NOT NULL,sha256 TEXT NOT NULL,size_bytes INTEGER NOT NULL,expanded_bytes INTEGER NOT NULL,storage_key TEXT NOT NULL,config_json TEXT NOT NULL,manifest_json TEXT NOT NULL,status TEXT NOT NULL CHECK(status IN ('draft','published','withdrawn')),created_at INTEGER NOT NULL,UNIQUE(theme_id,version));
CREATE TABLE withdrawn_updates(manifest_id TEXT PRIMARY KEY REFERENCES update_manifests(id),created_at INTEGER NOT NULL);
