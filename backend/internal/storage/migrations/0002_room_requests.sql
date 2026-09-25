CREATE TABLE room_requests (
 id TEXT PRIMARY KEY,
 room_id TEXT NOT NULL REFERENCES rooms(id) ON DELETE CASCADE,
 requester_id TEXT NOT NULL REFERENCES users(id),
 snapshot_json TEXT NOT NULL,
 status TEXT NOT NULL CHECK(status IN ('pending','approved','rejected')),
 created_at INTEGER NOT NULL,
 reviewed_at INTEGER
);
CREATE INDEX room_requests_pending ON room_requests(room_id,status,created_at);
