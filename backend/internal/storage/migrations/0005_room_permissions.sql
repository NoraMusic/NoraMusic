ALTER TABLE rooms ADD COLUMN playback_permission TEXT NOT NULL DEFAULT 'owner_admin'
  CHECK(playback_permission IN ('owner_admin','all_members'));
ALTER TABLE rooms ADD COLUMN song_request_policy TEXT NOT NULL DEFAULT 'approval'
  CHECK(song_request_policy IN ('approval','direct'));

CREATE INDEX room_members_active_joined
  ON room_members(room_id, left_at, joined_at, user_id);
