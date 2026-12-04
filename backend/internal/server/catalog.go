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

// sourcePattern 约束 track key 中来源标识段（冒号左侧）的字符集与长度。
var sourcePattern = regexp.MustCompile(`^[a-z0-9_-]{1,32}$`)

// remotePattern 约束 track key 中远程 ID 段允许的（已百分号编码）字符集。
var remotePattern = regexp.MustCompile(`^[A-Za-z0-9._~!$&'()*+,;=:@%-]+$`)

// trackSnapshot 是曲目元数据的客户端快照，用于云歌单条目与一起听队列，
// 与服务端解耦：不保存可播放地址，只保存展示所需字段。
type trackSnapshot struct {
	SchemaVersion int      `json:"schemaVersion"`
	Key           string   `json:"key"`
	Title         string   `json:"title"`
	ArtistNames   []string `json:"artistNames"`
	AlbumTitle    *string  `json:"albumTitle"`
	DurationMS    *int64   `json:"durationMs"`
	CoverURL      *string  `json:"coverUrl"`
}

// validTrack 校验曲目快照是否符合 schema 约束：版本、标题/歌手长度、
// track key 的“来源:远程ID”格式与规范编码，以及封面 URL 安全性。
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

// validCover 要求封面是 http/https 绝对地址、无内嵌账号且长度受限，
// 并拒绝查询参数中出现 token/cookie/secret 等敏感字样，防止凭据入库。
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

// canonicalComponent 按 RFC 3986 把字节重新编码为“非保留字符 + 大写百分号转义”
// 的规范形式，用于验证 track key 远程 ID 段是唯一的规范编码，避免同一曲目多个键。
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

// playlistEntry 是歌单中的一个条目：曲目 key、其元数据快照与排序位置。
type playlistEntry struct {
	ID       string        `json:"id,omitempty"`
	TrackKey string        `json:"trackKey"`
	Snapshot trackSnapshot `json:"snapshot"`
	Position int           `json:"position"`
}

// playlistInput 是创建/整体更新云歌单的请求体：幂等操作号、乐观锁基版本、
// 歌单元信息与全量条目列表。
type playlistInput struct {
	OperationID string          `json:"operationId"`
	BaseVersion int64           `json:"baseVersion,omitempty"`
	Title       string          `json:"title"`
	Description string          `json:"description"`
	Entries     []playlistEntry `json:"entries"`
}

// validate 校验歌单输入：幂等号必填、标题/描述/条目数量受限，
// 每个条目的 trackKey 必须与快照 key 一致且整体不重复。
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

// readPlaylist 读取歌单元信息与按 position 排序的全部条目，组装成对外
// 响应结构；q 可以是 *sql.DB 或 *sql.Tx，便于在事务内读取未提交结果。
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

// existingOp 查询幂等记录：同一操作者重放相同 operationId 且请求哈希一致时
// 返回缓存响应；哈希不一致说明操作号被复用，返回 409 冲突。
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

// storeOp 在事务内写入幂等记录及其响应快照，供客户端重试时重放结果。
func storeOp(ctx context.Context, tx *sql.Tx, scope, actor, op, hash string, result any) error {
	raw, err := json.Marshal(result)
	if err != nil {
		return err
	}
	_, err = tx.ExecContext(ctx, `INSERT INTO idempotency_records(scope,actor_id,operation_id,request_hash,response_json,created_at) VALUES (?,?,?,?,?,?)`,
		scope, actor, op, hash, string(raw), now())
	return err
}

// writeChange 在事务内追加一条云同步变更日志，供其他设备按版本增量拉取。
func writeChange(ctx context.Context, tx *sql.Tx, user, kind, id, op string, version int64, data any) error {
	raw, err := json.Marshal(data)
	if err != nil {
		return err
	}
	_, err = tx.ExecContext(ctx, `INSERT INTO sync_changes(user_id,entity_type,entity_id,operation,version,payload_json,created_at) VALUES (?,?,?,?,?,?,?)`,
		user, kind, id, op, version, string(raw), now())
	return err
}

// listPlaylists GET /api/v1/playlists：需登录。按更新时间倒序列出当前用户
// 最多 200 个云歌单的完整内容。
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

// createPlaylist POST /api/v1/playlists：需登录，携带幂等 operationId。
// 创建歌单及全量条目，写入首条同步变更；重试请求重放首次创建的响应。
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

// replaceEntries 以全量替换方式重写歌单条目：清空旧行后按输入顺序
// 重排 position（从 0 开始），保留条目已有 ID 以维持跨设备稳定引用。
func (s *Server) replaceEntries(ctx context.Context, tx *sql.Tx, pid string, entries []playlistEntry) error {
	if _, err := tx.ExecContext(ctx, `DELETE FROM playlist_entries WHERE playlist_id=?`, pid); err != nil {
		return err
	}
	// 限制每条语句的参数数量，减少 SQLite 驱动的绑定开销。
	const batchSize = 25
	const entryValues = "(?,?,?,?,?,?)"
	args := make([]any, 0, 6*min(len(entries), batchSize))
	for start := 0; start < len(entries); start += batchSize {
		end := min(start+batchSize, len(entries))
		args = args[:0]
		for offset, e := range entries[start:end] {
			raw, _ := json.Marshal(e.Snapshot)
			eid := e.ID
			if eid == "" {
				eid = id("entry_")
			}
			args = append(args, eid, pid, e.TrackKey, string(raw), start+offset, now())
		}
		query := `INSERT INTO playlist_entries(id,playlist_id,track_key,snapshot_json,position,added_at) VALUES ` +
			strings.Repeat(entryValues+",", end-start-1) + entryValues
		if _, err := tx.ExecContext(ctx, query, args...); err != nil {
			return err
		}
	}
	return nil
}

// updatePlaylist PUT /api/v1/playlists/{id}：需登录且为歌单所有者。
// 以 baseVersion 做乐观锁的整体更新；版本不一致返回 409 并携带服务端最新
// 实体供客户端合并；成功时版本号加一并写入同步变更。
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

// deletePlaylist DELETE /api/v1/playlists/{id}：需登录且为所有者。
// 校验 baseVersion 乐观锁后删除歌单，写入 delete 同步变更供其他设备收敛。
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
