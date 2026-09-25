package server

import (
	"context"
	"database/sql"
	"encoding/json"
	"errors"
	"net/http"
	"net/url"
	"regexp"
	"strings"
	"time"
)

var sourcePattern = regexp.MustCompile(`^[a-z0-9_-]{1,32}$`)
var remotePattern = regexp.MustCompile(`^[A-Za-z0-9._~!$&'()*+,;=:@%-]+$`)

type trackSnapshot struct {
	SchemaVersion int      `json:"schemaVersion"`
	Key           string   `json:"key"`
	Title         string   `json:"title"`
	ArtistNames   []string `json:"artistNames"`
	AlbumTitle    *string  `json:"albumTitle"`
	DurationMS    *int64   `json:"durationMs"`
	CoverURL      *string  `json:"coverUrl"`
}

func validTrack(t trackSnapshot) error {
	if t.SchemaVersion != 1 || len(t.Key) > 600 || len(t.Title) > 256 || strings.TrimSpace(t.Title) == "" ||
		len(t.ArtistNames) == 0 || len(t.ArtistNames) > 20 {
		return fail(400, "INVALID_TRACK_SNAPSHOT")
	}
	for _, a := range t.ArtistNames {
		if len(a) > 128 || strings.TrimSpace(a) == "" {
			return fail(400, "INVALID_TRACK_SNAPSHOT")
		}
	}
	if t.DurationMS != nil && (*t.DurationMS < 0 || *t.DurationMS > 86400000) {
		return fail(400, "INVALID_TRACK_SNAPSHOT")
	}
	parts := strings.SplitN(t.Key, ":", 2)
	if len(parts) != 2 || !sourcePattern.MatchString(parts[0]) || parts[0] == "local" || !remotePattern.MatchString(parts[1]) {
		return fail(400, "INVALID_TRACK_SNAPSHOT")
	}
	decoded, err := url.PathUnescape(parts[1])
	if err != nil || decoded == "" || strings.TrimSpace(decoded) == "" || len(decoded) > 512 || strings.ContainsAny(decoded, "\x00\r\n") {
		return fail(400, "INVALID_TRACK_SNAPSHOT")
	}
	if canonicalComponent(decoded) != parts[1] {
		return fail(400, "INVALID_TRACK_SNAPSHOT")
	}
	if t.CoverURL != nil {
		if err := validCover(*t.CoverURL); err != nil {
			return err
		}
	}
	return nil
}

func validCover(raw string) error {
	u, e := url.Parse(raw)
	if e != nil || !u.IsAbs() || u.Hostname() == "" || u.User != nil || (u.Scheme != "https" && u.Scheme != "http") || len(raw) > 2048 {
		return fail(400, "INVALID_TRACK_SNAPSHOT")
	}
	for k := range u.Query() {
		lower := strings.ToLower(k)
		for _, bad := range []string{"token", "cookie", "password", "secret", "api_key", "apikey", "auth"} {
			if strings.Contains(lower, bad) {
				return fail(400, "INVALID_TRACK_SNAPSHOT")
			}
		}
	}
	return nil
}

func canonicalComponent(raw string) string {
	const hexDigits = "0123456789ABCDEF"
	var b strings.Builder
	for _, v := range []byte(raw) {
		if v >= 'a' && v <= 'z' || v >= 'A' && v <= 'Z' || v >= '0' && v <= '9' || strings.ContainsRune("-_.!~*'()", rune(v)) {
			b.WriteByte(v)
		} else {
			b.WriteByte('%')
			b.WriteByte(hexDigits[v>>4])
			b.WriteByte(hexDigits[v&15])
		}
	}
	return b.String()
}

type playlistEntry struct {
	ID       string        `json:"id,omitempty"`
	TrackKey string        `json:"trackKey"`
	Snapshot trackSnapshot `json:"snapshot"`
	Position int           `json:"position"`
}

type playlistInput struct {
	OperationID string          `json:"operationId"`
	BaseVersion int64           `json:"baseVersion,omitempty"`
	Title       string          `json:"title"`
	Description string          `json:"description"`
	Entries     []playlistEntry `json:"entries"`
}

func (p playlistInput) validate() error {
	if err := requiredOperation(p.OperationID); err != nil {
		return err
	}
	if len(p.Title) > 256 || strings.TrimSpace(p.Title) == "" || len(p.Description) > 2048 || len(p.Entries) > 500 {
		return fail(400, "INVALID_PLAYLIST")
	}
	seen := map[string]bool{}
	for _, e := range p.Entries {
		if e.TrackKey == "" {
			return fail(400, "INVALID_PLAYLIST")
		}
		if err := validTrack(e.Snapshot); err != nil {
			return err
		}
		if e.TrackKey != e.Snapshot.Key || seen[e.TrackKey] {
			return fail(400, "INVALID_PLAYLIST")
		}
		seen[e.TrackKey] = true
	}
	return nil
}

func (s *Server) readPlaylist(ctx context.Context, q interface {
	QueryRowContext(context.Context, string, ...any) *sql.Row
	QueryContext(context.Context, string, ...any) (*sql.Rows, error)
}, owner, id string) (map[string]any, error) {
	var title, desc string
	var version, created, updated int64
	err := q.QueryRowContext(ctx, `SELECT title,COALESCE(description,''),version,created_at,updated_at FROM playlists WHERE id=? AND owner_id=?`, id, owner).Scan(&title, &desc, &version, &created, &updated)
	if errors.Is(err, sql.ErrNoRows) {
		return nil, fail(404, "NOT_FOUND")
	}
	if err != nil {
		return nil, err
	}
	rows, err := q.QueryContext(ctx, `SELECT id,track_key,snapshot_json,position FROM playlist_entries WHERE playlist_id=? ORDER BY position`, id)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	entries := make([]map[string]any, 0)
	for rows.Next() {
		var eid, key, raw string
		var pos int
		if err := rows.Scan(&eid, &key, &raw, &pos); err != nil {
			return nil, err
		}
		var snapshot any
		if err := json.Unmarshal([]byte(raw), &snapshot); err != nil {
			return nil, err
		}
		entries = append(entries, map[string]any{"id": eid, "trackKey": key, "snapshot": snapshot, "position": pos})
	}
	if err := rows.Err(); err != nil {
		return nil, err
	}
	return map[string]any{"id": id, "title": title, "description": desc, "version": version, "ownerId": owner, "entries": entries,
		"createdAt": time.UnixMilli(created).UTC().Format(time.RFC3339), "updatedAt": time.UnixMilli(updated).UTC().Format(time.RFC3339)}, nil
}

func existingOp(ctx context.Context, tx *sql.Tx, scope, actor, op, hash string) (json.RawMessage, bool, error) {
	var oldHash, result string
	err := tx.QueryRowContext(ctx, `SELECT request_hash,response_json FROM idempotency_records WHERE scope=? AND actor_id=? AND operation_id=?`, scope, actor, op).Scan(&oldHash, &result)
	if errors.Is(err, sql.ErrNoRows) {
		return nil, false, nil
	}
	if err != nil {
		return nil, false, err
	}
	if oldHash != hash {
		return nil, false, fail(409, "IDEMPOTENCY_KEY_REUSED")
	}
	return json.RawMessage(result), true, nil
}

func storeOp(ctx context.Context, tx *sql.Tx, scope, actor, op, hash string, result any) error {
	raw, err := json.Marshal(result)
	if err != nil {
		return err
	}
	_, err = tx.ExecContext(ctx, `INSERT INTO idempotency_records(scope,actor_id,operation_id,request_hash,response_json,created_at) VALUES (?,?,?,?,?,?)`,
		scope, actor, op, hash, string(raw), now())
	return err
}

func writeChange(ctx context.Context, tx *sql.Tx, user, kind, id, op string, version int64, data any) error {
	raw, err := json.Marshal(data)
	if err != nil {
		return err
	}
	_, err = tx.ExecContext(ctx, `INSERT INTO sync_changes(user_id,entity_type,entity_id,operation,version,payload_json,created_at) VALUES (?,?,?,?,?,?,?)`,
		user, kind, id, op, version, string(raw), now())
	return err
}

func (s *Server) listPlaylists(w http.ResponseWriter, r *http.Request) error {
	ctx, cancel := context.WithTimeout(r.Context(), 10*time.Second)
	defer cancel()
	rows, err := s.DB.QueryContext(ctx, `SELECT id FROM playlists WHERE owner_id=? ORDER BY updated_at DESC LIMIT 200`, current(r).UserID)
	if err != nil {
		return err
	}
	ids := []string{}
	for rows.Next() {
		var id string
		if e := rows.Scan(&id); e != nil {
			rows.Close()
			return e
		}
		ids = append(ids, id)
	}
	err = rows.Err()
	rows.Close()
	if err != nil {
		return err
	}
	list := make([]any, 0, len(ids))
	for _, pid := range ids {
		v, e := s.readPlaylist(ctx, s.DB, current(r).UserID, pid)
		if e != nil {
			return e
		}
		list = append(list, v)
	}
	respond(w, r, 200, list)
	return nil
}

func (s *Server) createPlaylist(w http.ResponseWriter, r *http.Request) error {
	var in playlistInput
	if err := decode(r, &in); err != nil {
		return err
	}
	if err := in.validate(); err != nil {
		return err
	}
	ctx, cancel := context.WithTimeout(r.Context(), 15*time.Second)
	defer cancel()
	user := current(r).UserID
	hash := requestHash(in)
	var result any
	status := 201
	err := txDo(ctx, s.DB, func(tx *sql.Tx) error {
		old, ok, err := existingOp(ctx, tx, "playlist.create", user, in.OperationID, hash)
		if err != nil {
			return err
		}
		if ok {
			result = old
			status = 200
			return nil
		}
		pid := id("pl_")
		_, err = tx.ExecContext(ctx, `INSERT INTO playlists(id,owner_id,title,description,version,created_at,updated_at) VALUES (?,?,?,?,1,?,?)`,
			pid, user, strings.TrimSpace(in.Title), in.Description, now(), now())
		if err != nil {
			return err
		}
		if err = s.replaceEntries(ctx, tx, pid, in.Entries); err != nil {
			return err
		}
		result, err = s.readPlaylist(ctx, tx, user, pid)
		if err != nil {
			return err
		}
		if err = writeChange(ctx, tx, user, "playlist", pid, "upsert", 1, result); err != nil {
			return err
		}
		return storeOp(ctx, tx, "playlist.create", user, in.OperationID, hash, result)
	})
	if err != nil {
		return err
	}
	respond(w, r, status, result)
	return nil
}

func (s *Server) replaceEntries(ctx context.Context, tx *sql.Tx, pid string, entries []playlistEntry) error {
	if _, err := tx.ExecContext(ctx, `DELETE FROM playlist_entries WHERE playlist_id=?`, pid); err != nil {
		return err
	}
	for i, e := range entries {
		raw, _ := json.Marshal(e.Snapshot)
		eid := e.ID
		if eid == "" {
			eid = id("entry_")
		}
		_, err := tx.ExecContext(ctx, `INSERT INTO playlist_entries(id,playlist_id,track_key,snapshot_json,position,added_at) VALUES (?,?,?,?,?,?)`,
			eid, pid, e.TrackKey, string(raw), i, now())
		if err != nil {
			return err
		}
	}
	return nil
}

func (s *Server) updatePlaylist(w http.ResponseWriter, r *http.Request) error {
	pid, err := pathID(r, "id")
	if err != nil {
		return err
	}
	var in playlistInput
	if err = decode(r, &in); err != nil {
		return err
	}
	if err = in.validate(); err != nil {
		return err
	}
	if in.BaseVersion < 1 {
		return fail(400, "INVALID_VERSION")
	}
	ctx, cancel := context.WithTimeout(r.Context(), 15*time.Second)
	defer cancel()
	user := current(r).UserID
	hash := requestHash(struct {
		ID    string
		Input playlistInput
	}{pid, in})
	var result any
	err = txDo(ctx, s.DB, func(tx *sql.Tx) error {
		old, ok, e := existingOp(ctx, tx, "playlist.update", user, in.OperationID, hash)
		if e != nil {
			return e
		}
		if ok {
			result = old
			return nil
		}
		var version int64
		e = tx.QueryRowContext(ctx, `SELECT version FROM playlists WHERE id=? AND owner_id=?`, pid, user).Scan(&version)
		if errors.Is(e, sql.ErrNoRows) {
			return fail(404, "NOT_FOUND")
		}
		if e != nil {
			return e
		}
		if version != in.BaseVersion {
			entity, e := s.readPlaylist(ctx, tx, user, pid)
			if e != nil {
				return e
			}
			return failure{409, "VERSION_CONFLICT", map[string]any{"serverVersion": version, "serverEntity": entity}}
		}
		_, e = tx.ExecContext(ctx, `UPDATE playlists SET title=?,description=?,version=version+1,updated_at=? WHERE id=?`, strings.TrimSpace(in.Title), in.Description, now(), pid)
		if e != nil {
			return e
		}
		if e = s.replaceEntries(ctx, tx, pid, in.Entries); e != nil {
			return e
		}
		result, e = s.readPlaylist(ctx, tx, user, pid)
		if e != nil {
			return e
		}
		if e = writeChange(ctx, tx, user, "playlist", pid, "upsert", version+1, result); e != nil {
			return e
		}
		return storeOp(ctx, tx, "playlist.update", user, in.OperationID, hash, result)
	})
	if err != nil {
		return err
	}
	respond(w, r, 200, result)
	return nil
}

func (s *Server) deletePlaylist(w http.ResponseWriter, r *http.Request) error {
	pid, err := pathID(r, "id")
	if err != nil {
		return err
	}
	var in struct {
		OperationID string `json:"operationId"`
		BaseVersion int64  `json:"baseVersion"`
	}
	if err = decode(r, &in); err != nil {
		return err
	}
	if err = requiredOperation(in.OperationID); err != nil {
		return err
	}
	ctx, cancel := context.WithTimeout(r.Context(), 15*time.Second)
	defer cancel()
	user := current(r).UserID
	hash := requestHash(struct {
		ID   string
		Data any
	}{pid, in})
	status := 204
	err = txDo(ctx, s.DB, func(tx *sql.Tx) error {
		_, ok, e := existingOp(ctx, tx, "playlist.delete", user, in.OperationID, hash)
		if e != nil {
			return e
		}
		if ok {
			return nil
		}
		var version int64
		e = tx.QueryRowContext(ctx, `SELECT version FROM playlists WHERE id=? AND owner_id=?`, pid, user).Scan(&version)
		if errors.Is(e, sql.ErrNoRows) {
			return fail(404, "NOT_FOUND")
		}
		if e != nil {
			return e
		}
		if in.BaseVersion != version {
			return failure{409, "VERSION_CONFLICT", map[string]any{"serverVersion": version}}
		}
		_, e = tx.ExecContext(ctx, `DELETE FROM playlists WHERE id=?`, pid)
		if e != nil {
			return e
		}
		if e = writeChange(ctx, tx, user, "playlist", pid, "delete", version+1, map[string]any{"id": pid}); e != nil {
			return e
		}
		return storeOp(ctx, tx, "playlist.delete", user, in.OperationID, hash, map[string]any{"id": pid})
	})
	if err != nil {
		return err
	}
	w.WriteHeader(status)
	return nil
}
