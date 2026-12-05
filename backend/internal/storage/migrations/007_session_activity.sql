ALTER TABLE sessions ADD COLUMN last_seen_at INTEGER;

-- Refresh token rotations record existing client activity for older sessions.
UPDATE sessions
SET last_seen_at = MAX(sessions.created_at, recent.used_at)
FROM (
  SELECT session_id, MAX(used_at) AS used_at
  FROM used_refresh_tokens
  GROUP BY session_id
) AS recent
WHERE sessions.id = recent.session_id;
