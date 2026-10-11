package server

import (
	"context"
	"database/sql"
	"encoding/json"
	"errors"
	"net/http"
	"strings"
	"sync"
	"time"

	"github.com/coder/websocket"
)

// roomHub 是一起听 WebSocket 连接的内存注册表，按房间 ID 索引客户端集合，
// 负责连接的注册/注销与房间内的消息广播。
type roomHub struct {
	mu      sync.Mutex
	clients map[string]map[*roomClient]struct{}
}

// roomClient 表示一个加入某房间的客户端连接：WebSocket 连接本身、
// 串行化写锁、待广播事件队列，以及所属房间、用户与会话身份。
type roomClient struct {
	conn    *websocket.Conn
	mu      sync.Mutex
	events  chan []byte
	room    string
	user    string
	session string
}

// newRoomHub 创建空的房间连接注册表。
func newRoomHub() *roomHub { return &roomHub{clients: map[string]map[*roomClient]struct{}{}} }

// count 返回当前有活跃连接的房间数。
func (h *roomHub) count() int { h.mu.Lock(); defer h.mu.Unlock(); return len(h.clients) }

// connections 返回所有房间中的活跃连接总数。
func (h *roomHub) connections() int {
	h.mu.Lock()
	defer h.mu.Unlock()
	count := 0
	for _, clients := range h.clients {
		count += len(clients)
	}
	return count
}

// add 把连接注册到其房间；同一用户跨所有房间的并发连接数限制为 4，
// 超限返回 false 由调用方拒绝接入。
func (h *roomHub) add(c *roomClient) bool {
	h.mu.Lock()
	defer h.mu.Unlock()
	count := 0
	for _, members := range h.clients {
		for member := range members {
			if member.user == c.user {
				count++
			}
		}
	}
	if count >= 4 {
		return false
	}
	if h.clients[c.room] == nil {
		h.clients[c.room] = map[*roomClient]struct{}{}
	}
	h.clients[c.room][c] = struct{}{}
	return true
}

// remove 注销连接；若房间因此不再有连接则删除该房间条目并返回 true。
func (h *roomHub) remove(c *roomClient) bool {
	h.mu.Lock()
	defer h.mu.Unlock()
	delete(h.clients[c.room], c)
	if len(h.clients[c.room]) == 0 {
		delete(h.clients, c.room)
		return true
	}
	return false
}

// hasUser 判断指定房间内该用户是否还有其它在线连接，
// 用于断线清理前区分“换设备/多端在线”与真正离开。
func (h *roomHub) hasUser(room, user string) bool {
	h.mu.Lock()
	defer h.mu.Unlock()
	for c := range h.clients[room] {
		if c.user == user {
			return true
		}
	}
	return false
}

// broadcast 向房间内所有连接广播同步协议消息（队列变更、播放同步、成员变更等）。
func (h *roomHub) broadcast(room string, message any) {
	h.broadcastExcept(room, nil, message)
}

// broadcastExcept 向房间内除 skip 外的所有连接广播消息；事件队列满说明
// 消费过慢，直接以策略违规关闭该连接，保护广播不被拖垮。
func (h *roomHub) broadcastExcept(room string, skip *roomClient, message any) {
	raw, err := json.Marshal(message)
	if err != nil {
		return
	}
	h.mu.Lock()
	clients := make([]*roomClient, 0, len(h.clients[room]))
	for c := range h.clients[room] {
		clients = append(clients, c)
	}
	h.mu.Unlock()
	for _, c := range clients {
		if c == skip {
			continue
		}
		select {
		case c.events <- raw:
		default:
			_ = c.conn.Close(websocket.StatusPolicyViolation, "slow consumer")
		}
	}
}

// closeRoom 房间被关闭时注销整个房间条目，并以正常关闭码断开所有连接。
func (h *roomHub) closeRoom(room string) {
	h.mu.Lock()
	clients := make([]*roomClient, 0, len(h.clients[room]))
	for c := range h.clients[room] {
		clients = append(clients, c)
	}
	delete(h.clients, room)
	h.mu.Unlock()
	for _, c := range clients {
		_ = c.conn.Close(websocket.StatusNormalClosure, "room closed")
	}
}

// closeEmptyRoom 原子地把当前连接与 hub 解除关联。
// 调用方必须已经观察到成员集合为空；这里的二次检查防止与并发加入竞态时，
// 把新成员刚建立的连接当作过期清理误关。
func (s *Server) closeEmptyRoom(room string) {
	ctx, cancel := context.WithTimeout(context.Background(), 2*time.Second)
	defer cancel()
	var active int
	if err := s.DB.QueryRowContext(ctx, `SELECT COUNT(*) FROM room_members WHERE room_id=? AND left_at IS NULL`, room).Scan(&active); err != nil || active != 0 {
		return
	}
	s.rooms.mu.Lock()
	if len(s.rooms.clients[room]) == 0 {
		delete(s.rooms.clients, room)
		s.rooms.mu.Unlock()
		return
	}
	if err := s.DB.QueryRowContext(ctx, `SELECT COUNT(*) FROM room_members WHERE room_id=? AND left_at IS NULL`, room).Scan(&active); err != nil || active != 0 {
		s.rooms.mu.Unlock()
		return
	}
	clients := make([]*roomClient, 0, len(s.rooms.clients[room]))
	for c := range s.rooms.clients[room] {
		clients = append(clients, c)
	}
	delete(s.rooms.clients, room)
	s.rooms.mu.Unlock()
	for _, c := range clients {
		_ = c.conn.Close(websocket.StatusNormalClosure, "room empty")
	}
}

// closeUser 成员离开房间后关闭其在该房间的所有连接，其余房间的连接不受影响。
func (h *roomHub) closeUser(room, user string) {
	h.mu.Lock()
	var clients []*roomClient
	for c := range h.clients[room] {
		if c.user == user {
			clients = append(clients, c)
		}
	}
	h.mu.Unlock()
	for _, c := range clients {
		_ = c.conn.Close(websocket.StatusNormalClosure, "member left")
	}
}

// closeSession 用户会话失效（登出/被吊销）时跨所有房间关闭该会话的连接。
func (h *roomHub) closeSession(session string) {
	h.mu.Lock()
	var clients []*roomClient
	for _, members := range h.clients {
		for c := range members {
			if c.session == session {
				clients = append(clients, c)
			}
		}
	}
	h.mu.Unlock()
	for _, c := range clients {
		_ = c.conn.Close(websocket.StatusPolicyViolation, "session ended")
	}
}

// closeAll 服务关闭时断开所有房间连接，并清空注册表。
func (h *roomHub) closeAll() {
	h.mu.Lock()
	clients := []*roomClient{}
	for _, members := range h.clients {
		for c := range members {
			clients = append(clients, c)
		}
	}
	h.clients = map[string]map[*roomClient]struct{}{}
	h.mu.Unlock()
	for _, c := range clients {
		_ = c.conn.Close(websocket.StatusGoingAway, "server shutting down")
	}
}

// CloseRooms 服务优雅关闭：断开全部房间连接并等待对象存储同步收尾。
func (s *Server) CloseRooms() { s.rooms.closeAll(); s.waitForObjectStorageSync() }

// send 将任意值序列化为 JSON 后通过连接写出，用于同步协议中的点对点回执。
func (c *roomClient) send(ctx context.Context, value any) error {
	raw, err := json.Marshal(value)
	if err != nil {
		return err
	}
	return c.write(ctx, raw)
}

// write 在写锁保护下发送一条文本帧，避免多路 goroutine 并发写同一连接。
func (c *roomClient) write(ctx context.Context, raw []byte) error {
	c.mu.Lock()
	defer c.mu.Unlock()
	return c.conn.Write(ctx, websocket.MessageText, raw)
}

// roomSnapshot 在只读事务中读取房间完整快照，供 HTTP 查询与 WebSocket 加入时使用。
func (s *Server) roomSnapshot(ctx context.Context, room, uid string) (map[string]any, error) {
	tx, err := s.DB.BeginTx(ctx, &sql.TxOptions{ReadOnly: true})
	if err != nil {
		return nil, err
	}
	defer tx.Rollback()
	snapshot, err := s.readRoomSnapshot(ctx, tx, room, uid)
	if err != nil {
		return nil, err
	}
	if err := tx.Commit(); err != nil {
		return nil, err
	}
	return snapshot, nil
}

// readRoomSnapshot 在事务内组装房间快照：房间元信息、成员列表、播放队列、
// 当前播放状态、最近 100 条聊天（按时间升序）与待审点歌（仅 owner/admin 可见）。
// 调用者必须是未离开的成员，否则 403；房间关闭或过期返回 410。
func (s *Server) readRoomSnapshot(ctx context.Context, tx *sql.Tx, room, uid string) (map[string]any, error) {
	var name, kind, status, policy, owner, playback, playbackPermission, songRequestPolicy string
	var version int64
	var expiry sql.NullInt64
	err := tx.QueryRowContext(ctx, `SELECT name,room_type,status,join_policy,owner_id,version,playback_json,playback_permission,song_request_policy,expires_at FROM rooms WHERE id=?`, room).
		Scan(&name, &kind, &status, &policy, &owner, &version, &playback, &playbackPermission, &songRequestPolicy, &expiry)
	if errors.Is(err, sql.ErrNoRows) {
		return nil, fail(404, "NOT_FOUND")
	}
	if err != nil {
		return nil, err
	}
	var role string
	err = tx.QueryRowContext(ctx, `SELECT role FROM room_members WHERE room_id=? AND user_id=? AND left_at IS NULL`, room, uid).Scan(&role)
	if errors.Is(err, sql.ErrNoRows) {
		return nil, fail(403, "ROOM_FORBIDDEN")
	}
	if err != nil {
		return nil, err
	}
	if status != "active" || (expiry.Valid && expiry.Int64 <= now()) {
		return nil, fail(410, "ROOM_CLOSED")
	}
	items := []any{}
	rows, err := tx.QueryContext(ctx, `SELECT id,snapshot_json,position,requested_by FROM room_items WHERE room_id=? ORDER BY position`, room)
	if err != nil {
		return nil, err
	}
	for rows.Next() {
		var item, raw, by string
		var pos int
		if err = rows.Scan(&item, &raw, &pos, &by); err != nil {
			rows.Close()
			return nil, err
		}
		items = append(items, map[string]any{"roomItemId": item, "track": json.RawMessage(raw), "position": pos, "requestedBy": by})
	}
	err = rows.Err()
	rows.Close()
	if err != nil {
		return nil, err
	}
	members := []any{}
	rows, err = tx.QueryContext(ctx, `SELECT user_id,role FROM room_members WHERE room_id=? AND left_at IS NULL`, room)
	if err != nil {
		return nil, err
	}
	for rows.Next() {
		var u, role string
		if err = rows.Scan(&u, &role); err != nil {
			rows.Close()
			return nil, err
		}
		members = append(members, map[string]any{"userId": u, "role": role})
	}
	err = rows.Err()
	rows.Close()
	if err != nil {
		return nil, err
	}
	messages := []any{}
	rows, err = tx.QueryContext(ctx, `SELECT id,sender_id,body,created_at FROM room_messages WHERE room_id=? ORDER BY created_at DESC LIMIT 100`, room)
	if err != nil {
		return nil, err
	}
	for rows.Next() {
		var mid, sender, text string
		var created int64
		if err = rows.Scan(&mid, &sender, &text, &created); err != nil {
			rows.Close()
			return nil, err
		}
		messages = append(messages, map[string]any{"messageId": mid, "senderId": sender, "text": text, "createdAt": created})
	}
	err = rows.Err()
	rows.Close()
	if err != nil {
		return nil, err
	}
	for i, j := 0, len(messages)-1; i < j; i, j = i+1, j-1 {
		messages[i], messages[j] = messages[j], messages[i]
	}
	requests := []any{}
	if role == "owner" || role == "admin" {
		rows, err = tx.QueryContext(ctx, `SELECT id,requester_id,snapshot_json FROM room_requests WHERE room_id=? AND status='pending' ORDER BY created_at LIMIT 100`, room)
		if err != nil {
			return nil, err
		}
		for rows.Next() {
			var rid, requester, raw string
			if err = rows.Scan(&rid, &requester, &raw); err != nil {
				rows.Close()
				return nil, err
			}
			requests = append(requests, map[string]any{"requestId": rid, "requestedBy": requester, "track": json.RawMessage(raw)})
		}
		err = rows.Err()
		rows.Close()
		if err != nil {
			return nil, err
		}
	}
	return map[string]any{
		"room":    map[string]any{"roomId": room, "name": name, "type": kind, "status": status, "joinPolicy": policy, "ownerId": owner, "version": version, "playbackPermission": playbackPermission, "songRequestPolicy": songRequestPolicy},
		"members": members, "queue": items, "playback": json.RawMessage(playback), "messages": messages, "requests": requests, "serverTimeMs": now(),
	}, nil
}

// roomMembersChanged 组装成员变更事件载荷：当前在线成员列表、房主、
// 触发用户与原因（join/leave/owner_changed）。
func (s *Server) roomMembersChanged(ctx context.Context, room, user, reason string) (map[string]any, error) {
	var owner string
	if err := s.DB.QueryRowContext(ctx, `SELECT owner_id FROM rooms WHERE id=?`, room).Scan(&owner); err != nil {
		return nil, err
	}
	rows, err := s.DB.QueryContext(ctx, `SELECT user_id,role FROM room_members WHERE room_id=? AND left_at IS NULL ORDER BY joined_at,user_id`, room)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	members := []any{}
	for rows.Next() {
		var id, role string
		if err := rows.Scan(&id, &role); err != nil {
			return nil, err
		}
		members = append(members, map[string]any{"userId": id, "role": role})
	}
	if err := rows.Err(); err != nil {
		return nil, err
	}
	return map[string]any{"members": members, "ownerId": owner, "userId": user, "reason": reason}, nil
}

// broadcastRoomMembersChanged 向房间内所有连接广播 room.members.changed
// 同步事件，携带房间最新版本号供客户端做版本对齐。
func (s *Server) broadcastRoomMembersChanged(ctx context.Context, room, user, reason string, version int64) {
	payload, err := s.roomMembersChanged(ctx, room, user, reason)
	if err != nil {
		return
	}
	s.rooms.broadcast(room, map[string]any{
		"type": "room.members.changed", "roomId": room, "version": version,
		"payload": payload,
	})
}

// createRoom POST /api/v1/rooms：需登录，携带幂等 operationId。
// 创建一起听房间（multi 多人 / duo 双人），可选访问码（存哈希）、播放控制权限
// 与点歌审批策略；创建者自动成为 owner，返回房间信息与 WebSocket 路径。
func (s *Server) createRoom(w http.ResponseWriter, r *http.Request) error {
	var in struct {
		OperationID        string `json:"operationId"`
		Name               string `json:"name"`
		Type               string `json:"type"`
		AccessCode         string `json:"accessCode"`
		JoinPolicy         string `json:"joinPolicy"`
		PlaybackPermission string `json:"playbackPermission"`
		SongRequestPolicy  string `json:"songRequestPolicy"`
	}
	if err := decode(r, &in); err != nil {
		return err
	}
	if err := requiredOperation(in.OperationID); err != nil {
		return err
	}
	if in.PlaybackPermission == "" {
		in.PlaybackPermission = "owner_admin"
	}
	if in.SongRequestPolicy == "" {
		in.SongRequestPolicy = "approval"
	}
	if len(in.Name) < 1 || len(in.Name) > 128 || (in.Type != "multi" && in.Type != "duo") ||
		(in.JoinPolicy != "open" && in.JoinPolicy != "code_required") ||
		(in.JoinPolicy == "code_required" && (len(in.AccessCode) < 6 || len(in.AccessCode) > 64)) ||
		(in.PlaybackPermission != "owner_admin" && in.PlaybackPermission != "all_members") ||
		(in.SongRequestPolicy != "approval" && in.SongRequestPolicy != "direct") {
		return fail(400, "INVALID_ROOM")
	}
	var codeHash any
	if in.JoinPolicy == "code_required" {
		codeHash = passwordHash(in.AccessCode)
	}
	uid := current(r).UserID
	hash := requestHash(in)
	var result any
	status := 201
	err := txDo(r.Context(), s.DB, func(tx *sql.Tx) error {
		old, ok, e := existingOp(r.Context(), tx, "room.create", uid, in.OperationID, hash)
		if e != nil {
			return e
		}
		if ok {
			result = old
			status = 200
			return nil
		}
		rid := id("room_")
		_, e = tx.ExecContext(r.Context(), `INSERT INTO rooms(id,owner_id,name,room_type,join_policy,access_code_hash,status,version,playback_json,playback_permission,song_request_policy,created_at,updated_at)
			VALUES (?,?,?,?,?,?,'active',1,?,?,?,?,?)`, rid, uid, in.Name, in.Type, in.JoinPolicy, codeHash, `{"currentItemId":null,"positionMs":0,"isPlaying":false,"mode":"listLoop"}`, in.PlaybackPermission, in.SongRequestPolicy, now(), now())
		if e != nil {
			return e
		}
		_, e = tx.ExecContext(r.Context(), `INSERT INTO room_members(room_id,user_id,role,joined_at) VALUES (?,?,'owner',?)`, rid, uid, now())
		if e != nil {
			return e
		}
		result = map[string]any{"room": map[string]any{"roomId": rid, "name": in.Name, "type": in.Type, "version": 1}, "connection": map[string]any{"websocketPath": "api/v1/rooms/" + rid + "/ws"}}
		return storeOp(r.Context(), tx, "room.create", uid, in.OperationID, hash, result)
	})
	if err != nil {
		return err
	}
	respond(w, r, status, result)
	return nil
}

// joinRoom POST /api/v1/rooms/join：需登录且按 IP 限流。校验房间状态、访问码
// 与容量（duo 上限 2 人、通用上限 32 人，已在房成员重join不受满员限制）；
// 空房时加入者接管为 owner；新成员使房间版本递增并向全房广播成员变更，
// 返回房间快照与 WebSocket 连接路径。
func (s *Server) joinRoom(w http.ResponseWriter, r *http.Request) error {
	if err := s.limitAuth(r, "room.join"); err != nil {
		return err
	}
	var in struct {
		OperationID string `json:"operationId"`
		RoomID      string `json:"roomId"`
		AccessCode  string `json:"accessCode"`
	}
	if err := decode(r, &in); err != nil {
		return err
	}
	if err := requiredOperation(in.OperationID); err != nil {
		return err
	}
	if in.RoomID == "" || len(in.RoomID) > 128 {
		return fail(400, "INVALID_ROOM")
	}
	uid := current(r).UserID
	var policy, stored, status, kind string
	var expiry sql.NullInt64
	err := s.DB.QueryRowContext(r.Context(), `SELECT join_policy,COALESCE(access_code_hash,''),status,room_type,expires_at FROM rooms WHERE id=?`, in.RoomID).
		Scan(&policy, &stored, &status, &kind, &expiry)
	if errors.Is(err, sql.ErrNoRows) {
		return fail(404, "NOT_FOUND")
	}
	if err != nil {
		return err
	}
	if status != "active" || (expiry.Valid && expiry.Int64 <= now()) {
		return fail(410, "ROOM_CLOSED")
	}
	if policy == "code_required" && !validPassword(stored, in.AccessCode) {
		return fail(403, "ROOM_ACCESS_DENIED")
	}
	var joinedVersion int64
	var snapshot map[string]any
	err = txDo(r.Context(), s.DB, func(tx *sql.Tx) error {
		var count int
		var liveStatus string
		var liveExpiry sql.NullInt64
		if e := tx.QueryRowContext(r.Context(), `SELECT status,expires_at FROM rooms WHERE id=?`, in.RoomID).Scan(&liveStatus, &liveExpiry); e != nil {
			return e
		}
		if liveStatus != "active" || (liveExpiry.Valid && liveExpiry.Int64 <= now()) {
			return fail(410, "ROOM_CLOSED")
		}
		if e := tx.QueryRowContext(r.Context(), `SELECT COUNT(*) FROM room_members WHERE room_id=? AND left_at IS NULL`, in.RoomID).Scan(&count); e != nil {
			return e
		}
		if (kind == "duo" && count >= 2) || count >= 32 {
			var joined int
			if e := tx.QueryRowContext(r.Context(), `SELECT COUNT(*) FROM room_members WHERE room_id=? AND user_id=? AND left_at IS NULL`, in.RoomID, uid).Scan(&joined); e != nil {
				return e
			}
			if joined == 0 {
				return fail(409, "ROOM_FULL")
			}
		}
		var existing int
		var existingRole string
		if e := tx.QueryRowContext(r.Context(), `SELECT COUNT(*),COALESCE(MAX(role),'') FROM room_members WHERE room_id=? AND user_id=? AND left_at IS NULL`, in.RoomID, uid).Scan(&existing, &existingRole); e != nil {
			return e
		}
		role := "member"
		if count == 0 {
			role = "owner"
			if _, e := tx.ExecContext(r.Context(), `UPDATE rooms SET owner_id=?,updated_at=? WHERE id=?`, uid, now(), in.RoomID); e != nil {
				return e
			}
		} else if existing > 0 {
			role = existingRole
		}
		joinedAt := now()
		_, e := tx.ExecContext(r.Context(), `INSERT INTO room_members(room_id,user_id,role,joined_at) VALUES (?,?,?,?)
			ON CONFLICT(room_id,user_id) DO UPDATE SET left_at=NULL,role=excluded.role,
			joined_at=CASE WHEN room_members.left_at IS NULL THEN room_members.joined_at ELSE excluded.joined_at END`, in.RoomID, uid, role, joinedAt)
		if e != nil {
			return e
		}
		if existing == 0 {
			if _, e = tx.ExecContext(r.Context(), `UPDATE rooms SET version=version+1,updated_at=? WHERE id=?`, now(), in.RoomID); e != nil {
				return e
			}
			e = tx.QueryRowContext(r.Context(), `SELECT version FROM rooms WHERE id=?`, in.RoomID).Scan(&joinedVersion)
		}
		if e != nil {
			return e
		}
		snapshot, e = s.readRoomSnapshot(r.Context(), tx, in.RoomID, uid)
		return e
	})
	if err != nil {
		return err
	}
	if joinedVersion > 0 {
		s.broadcastRoomMembersChanged(r.Context(), in.RoomID, uid, "join", joinedVersion)
	}
	respond(w, r, 200, map[string]any{"room": snapshot, "connection": map[string]any{"websocketPath": "api/v1/rooms/" + in.RoomID + "/ws"}})
	return nil
}

// getRoom GET /api/v1/rooms/{id}：需登录且为在房成员。返回房间完整快照，
// 供 WebSocket 之外轮询或调试使用。
func (s *Server) getRoom(w http.ResponseWriter, r *http.Request) error {
	rid, err := pathID(r, "id")
	if err != nil {
		return err
	}
	snapshot, err := s.roomSnapshot(r.Context(), rid, current(r).UserID)
	if err != nil {
		return err
	}
	respond(w, r, 200, snapshot)
	return nil
}

// roomMessage 是一起听 WebSocket 同步协议的消息信封：type 为操作名，
// operationId 提供幂等，version 与 payload.baseVersion 共同构成乐观锁基线。
type roomMessage struct {
	Type        string          `json:"type"`
	RequestID   string          `json:"requestId"`
	OperationID string          `json:"operationId"`
	RoomID      string          `json:"roomId"`
	Version     int64           `json:"version"`
	Payload     json.RawMessage `json:"payload"`
}

// cleanupDisconnectedMember 在连接断开后收尾：若该用户在房间内已无其他在线
// 连接，则标记其离开（left_at）；离开者是房主时按加入顺序把 owner 转给最早
// 的剩余成员，随后广播成员变更；房间空了则调用 closeEmptyRoom 关闭。
func (s *Server) cleanupDisconnectedMember(c *roomClient) {
	if s.rooms.hasUser(c.room, c.user) {
		return
	}
	ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()
	var changed bool
	var version int64
	var empty bool
	err := txDo(ctx, s.DB, func(tx *sql.Tx) error {
		var status, owner, role string
		err := tx.QueryRowContext(ctx, `SELECT r.status,r.owner_id,m.role
			FROM rooms r JOIN room_members m ON m.room_id=r.id
			WHERE r.id=? AND m.user_id=? AND m.left_at IS NULL`, c.room, c.user).
			Scan(&status, &owner, &role)
		if errors.Is(err, sql.ErrNoRows) || status != "active" {
			return nil
		}
		if err != nil {
			return err
		}
		if _, err = tx.ExecContext(ctx, `UPDATE room_members SET left_at=? WHERE room_id=? AND user_id=? AND left_at IS NULL`, now(), c.room, c.user); err != nil {
			return err
		}
		if role == "owner" || owner == c.user {
			var next string
			err = tx.QueryRowContext(ctx, `SELECT user_id FROM room_members
				WHERE room_id=? AND left_at IS NULL ORDER BY joined_at,user_id LIMIT 1`, c.room).Scan(&next)
			if errors.Is(err, sql.ErrNoRows) {
				err = nil
			} else if err != nil {
				return err
			} else {
				if _, err = tx.ExecContext(ctx, `UPDATE rooms SET owner_id=? WHERE id=?`, next, c.room); err != nil {
					return err
				}
				if _, err = tx.ExecContext(ctx, `UPDATE room_members SET role='member' WHERE room_id=? AND role='owner'`, c.room); err != nil {
					return err
				}
				if _, err = tx.ExecContext(ctx, `UPDATE room_members SET role='owner' WHERE room_id=? AND user_id=? AND left_at IS NULL`, c.room, next); err != nil {
					return err
				}
			}
		}
		if err = tx.QueryRowContext(ctx, `SELECT COUNT(*) FROM room_members WHERE room_id=? AND left_at IS NULL`, c.room).Scan(&version); err != nil {
			return err
		}
		empty = version == 0
		if _, err = tx.ExecContext(ctx, `UPDATE rooms SET version=version+1,updated_at=? WHERE id=?`, now(), c.room); err != nil {
			return err
		}
		if err = tx.QueryRowContext(ctx, `SELECT version FROM rooms WHERE id=?`, c.room).Scan(&version); err != nil {
			return err
		}
		changed = true
		return nil
	})
	if err != nil || !changed {
		return
	}
	s.broadcastRoomMembersChanged(ctx, c.room, c.user, "leave", version)
	if empty {
		s.closeEmptyRoom(c.room)
	}
}

// roomSocket GET /api/v1/rooms/{id}/ws：WebSocket 处理器，需登录且为在房成员。
// 消息流向：升级后客户端必须先发 room.join（校验房间匹配、访问码与幂等号），
// 服务端回 room.snapshot（附带未完成操作的幂等回执以便断线重放）；此后每条
// 客户端消息经 applyRoomMessage 落库，成功结果通过 roomHub 广播给全房，
// room.leave 的回执先直发本人再广播给他人。后台 goroutine 分别负责
// 事件队列写出与 20 秒心跳（复核会话有效性，失效即断开）。
func (s *Server) roomSocket(w http.ResponseWriter, r *http.Request) error {
	rid, err := pathID(r, "id")
	if err != nil {
		return err
	}
	if _, err = s.roomSnapshot(r.Context(), rid, current(r).UserID); err != nil {
		return err
	}
	conn, err := websocket.Accept(w, r, nil)
	if err != nil {
		return nil
	}
	defer conn.Close(websocket.StatusNormalClosure, "")
	conn.SetReadLimit(64 << 10)
	c := &roomClient{conn: conn, events: make(chan []byte, 32), room: rid, user: current(r).UserID, session: current(r).SessionID}
	ctx, cancel := context.WithCancel(r.Context())
	defer cancel()
	readCtx, readCancel := context.WithTimeout(ctx, 10*time.Second)
	_, raw, err := conn.Read(readCtx)
	readCancel()
	if err != nil {
		return nil
	}
	var join roomMessage
	if strictJSON(raw, &join) != nil || join.Type != "room.join" || join.RoomID != rid || requiredOperation(join.OperationID) != nil {
		return nil
	}
	var joinPayload struct {
		LastKnownVersion int64    `json:"lastKnownVersion"`
		OperationIDs     []string `json:"operationIds"`
		AccessCode       string   `json:"accessCode"`
	}
	if strictJSON(join.Payload, &joinPayload) != nil || joinPayload.LastKnownVersion < 0 || len(joinPayload.OperationIDs) > 50 {
		return nil
	}
	for _, operationID := range joinPayload.OperationIDs {
		if requiredOperation(operationID) != nil {
			return nil
		}
	}
	var policy, codeHash string
	if err := s.DB.QueryRowContext(ctx, `SELECT join_policy,COALESCE(access_code_hash,'') FROM rooms WHERE id=?`, rid).Scan(&policy, &codeHash); err != nil {
		return nil
	}
	if policy == "code_required" && !validPassword(codeHash, joinPayload.AccessCode) {
		sendCtx, done := context.WithTimeout(ctx, 2*time.Second)
		_ = c.send(sendCtx, map[string]any{"type": "room.error", "requestId": join.RequestID, "operationId": join.OperationID,
			"roomId": rid, "version": join.Version, "error": map[string]any{"code": "ROOM_ACCESS_DENIED", "message": "ROOM_ACCESS_DENIED", "retryable": false}})
		done()
		return nil
	}
	if !s.rooms.add(c) {
		_ = conn.Close(websocket.StatusPolicyViolation, "connection limit")
		return nil
	}
	defer func() {
		s.rooms.remove(c)
		s.cleanupDisconnectedMember(c)
	}()
	snapshot, err := s.roomSnapshot(ctx, rid, c.user)
	if err != nil {
		return nil
	}
	receipts := []json.RawMessage{}
	for _, operationID := range joinPayload.OperationIDs {
		var raw string
		err := s.DB.QueryRowContext(ctx, `SELECT result_json FROM room_operations WHERE room_id=? AND operation_id=? AND actor_id=?`,
			rid, operationID, c.user).Scan(&raw)
		if err == sql.ErrNoRows {
			continue
		}
		if err != nil {
			return nil
		}
		receipts = append(receipts, json.RawMessage(raw))
	}
	snapshot["committedOperations"] = receipts
	room := snapshot["room"].(map[string]any)
	sendCtx, done := context.WithTimeout(ctx, 10*time.Second)
	err = c.send(sendCtx, map[string]any{"type": "room.snapshot", "requestId": join.RequestID, "operationId": join.OperationID, "roomId": rid, "version": room["version"], "payload": snapshot})
	done()
	if err != nil {
		return nil
	}
	go func() {
		for {
			select {
			case <-ctx.Done():
				return
			case raw := <-c.events:
				writeCtx, done := context.WithTimeout(ctx, 2*time.Second)
				err := c.write(writeCtx, raw)
				done()
				if err != nil {
					_ = c.conn.Close(websocket.StatusPolicyViolation, "slow consumer")
					return
				}
			}
		}
	}()
	go func() {
		ticker := time.NewTicker(20 * time.Second)
		defer ticker.Stop()
		for {
			select {
			case <-ctx.Done():
				return
			case <-ticker.C:
				pingCtx, done := context.WithTimeout(ctx, 10*time.Second)
				var active int
				err := s.DB.QueryRowContext(pingCtx, `SELECT COUNT(*) FROM sessions WHERE id=? AND status='active' AND access_expires_at>?`,
					c.session, now()).Scan(&active)
				if err == nil && active == 1 {
					err = conn.Ping(pingCtx)
				} else if err == nil {
					err = fail(401, "AUTH_EXPIRED")
				}
				done()
				if err != nil {
					_ = conn.Close(websocket.StatusGoingAway, "heartbeat timeout")
					return
				}
			}
		}
	}()
	for {
		_, raw, err = conn.Read(ctx)
		if err != nil {
			return nil
		}
		var msg roomMessage
		if strictJSON(raw, &msg) != nil || msg.RoomID != rid || requiredOperation(msg.OperationID) != nil {
			continue
		}
		operationCtx, finish := context.WithTimeout(ctx, 10*time.Second)
		reply, e := s.applyRoomMessage(operationCtx, c.user, current(r).SessionID, msg)
		finish()
		if e != nil {
			var f failure
			if !errors.As(e, &f) {
				f = failure{500, "INTERNAL_ERROR", nil}
			}
			replyCtx, done := context.WithTimeout(ctx, 2*time.Second)
			_ = c.send(replyCtx, map[string]any{"type": "room.error", "requestId": msg.RequestID, "operationId": msg.OperationID, "roomId": rid,
				"version": msg.Version, "error": map[string]any{"code": f.Code, "message": f.Code, "retryable": f.Status >= 500}})
			done()
			if f.Status == 401 || f.Status == 410 {
				return nil
			}
			continue
		}
		if _, replay := reply.(json.RawMessage); replay {
			replyCtx, done := context.WithTimeout(ctx, 2*time.Second)
			_ = c.send(replyCtx, reply)
			done()
		} else {
			if msg.Type == "room.leave" {
				// 在关闭本客户端的 socket 之前先把 leave 回执直发本人；
				// 其他成员通过 hub 收到同一事件。
				replyCtx, done := context.WithTimeout(ctx, 2*time.Second)
				_ = c.send(replyCtx, reply)
				done()
				s.rooms.broadcastExcept(rid, c, reply)
			} else {
				s.rooms.broadcast(rid, reply)
			}
		}
		if msg.Type == "room.leave" {
			if message, ok := reply.(map[string]any); ok {
				if payload, ok := message["payload"].(map[string]any); ok && payload["status"] == "closed" {
					s.rooms.closeRoom(rid)
				} else {
					s.rooms.closeUser(rid, c.user)
					s.closeEmptyRoom(rid)
				}
			}
			return nil
		}
	}
}

// applyRoomMessage 在单个事务内应用一条 WebSocket 操作消息，是房间状态机的
// 唯一写入口：先复核会话有效，再按 operationId+请求哈希做幂等重放；校验成员
// 资格、房间状态与 baseVersion/msg.Version 乐观锁；然后按消息类型分派队列、
// 点歌审批、播放同步、房主移交、聊天、离开等状态迁移；成功后房间版本加一，
// 生成带回执的广播消息并持久化操作记录，供断线重连时经 room.join 重放。
func (s *Server) applyRoomMessage(ctx context.Context, uid, sessionID string, msg roomMessage) (any, error) {
	if len(msg.Payload) > 32<<10 {
		return nil, fail(413, "ROOM_MESSAGE_TOO_LARGE")
	}
	hash := requestHash(struct {
		Type    string
		RoomID  string
		Version int64
		Payload json.RawMessage
	}{msg.Type, msg.RoomID, msg.Version, msg.Payload})
	var reply any
	err := txDo(ctx, s.DB, func(tx *sql.Tx) error {
		var active int
		if err := tx.QueryRowContext(ctx, `SELECT COUNT(*) FROM sessions WHERE id=? AND user_id=? AND status='active' AND access_expires_at>?`,
			sessionID, uid, now()).Scan(&active); err != nil {
			return err
		}
		if active == 0 {
			return fail(401, "AUTH_EXPIRED")
		}
		var priorHash, result, actor string
		err := tx.QueryRowContext(ctx, `SELECT actor_id,request_hash,result_json FROM room_operations WHERE room_id=? AND operation_id=?`, msg.RoomID, msg.OperationID).Scan(&actor, &priorHash, &result)
		if err == nil {
			if actor != uid || priorHash != hash {
				return fail(409, "IDEMPOTENCY_KEY_REUSED")
			}
			reply = json.RawMessage(result)
			return nil
		}
		if err != sql.ErrNoRows {
			return err
		}
		var version int64
		var role, status, playbackPermission, songRequestPolicy string
		var expiry sql.NullInt64
		err = tx.QueryRowContext(ctx, `SELECT r.version,r.status,m.role,r.playback_permission,r.song_request_policy,r.expires_at FROM rooms r JOIN room_members m ON m.room_id=r.id WHERE r.id=? AND m.user_id=? AND m.left_at IS NULL`, msg.RoomID, uid).
			Scan(&version, &status, &role, &playbackPermission, &songRequestPolicy, &expiry)
		if errors.Is(err, sql.ErrNoRows) {
			return fail(403, "ROOM_FORBIDDEN")
		}
		if err != nil {
			return err
		}
		if status != "active" || (expiry.Valid && expiry.Int64 <= now()) {
			return fail(410, "ROOM_CLOSED")
		}
		var base struct {
			BaseVersion int64 `json:"baseVersion"`
		}
		if json.Unmarshal(msg.Payload, &base) != nil || base.BaseVersion != msg.Version || version != msg.Version {
			return fail(409, "VERSION_CONFLICT")
		}
		var payload any
		switch msg.Type {
		// 入队与点歌请求：queue.add 在“direct”策略下直接进队列；
		// request-song 在“approval”策略下生成待审请求，广播给全房供房主/管理员审批。
		case "room.queue.add", "room.request-song":
			var in struct {
				BaseVersion int64         `json:"baseVersion"`
				Track       trackSnapshot `json:"track"`
				AfterItemID *string       `json:"afterItemId"`
			}
			if strictJSON(msg.Payload, &in) != nil || validTrack(in.Track) != nil || strings.HasPrefix(in.Track.Key, "demo:") {
				return fail(400, "INVALID_TRACK_SNAPSHOT")
			}
			if role == "guest" {
				return fail(403, "ROOM_FORBIDDEN")
			}
			privileged := role == "owner" || role == "admin"
			if msg.Type == "room.queue.add" && !privileged && songRequestPolicy != "direct" {
				return fail(403, "ROOM_FORBIDDEN")
			}
			if msg.Type == "room.request-song" && !privileged && songRequestPolicy != "approval" {
				return fail(403, "ROOM_FORBIDDEN")
			}
			raw, _ := json.Marshal(in.Track)
			if msg.Type == "room.request-song" {
				var count int
				if err = tx.QueryRowContext(ctx, `SELECT COUNT(*) FROM room_requests WHERE room_id=? AND status='pending'`, msg.RoomID).Scan(&count); err != nil {
					return err
				}
				if count >= 100 {
					return fail(409, "ROOM_REQUESTS_FULL")
				}
				requestID := id("request_")
				_, err = tx.ExecContext(ctx, `INSERT INTO room_requests(id,room_id,requester_id,snapshot_json,status,created_at) VALUES (?,?,?,?,'pending',?)`,
					requestID, msg.RoomID, uid, string(raw), now())
				payload = map[string]any{"requestId": requestID, "track": in.Track, "requestedBy": uid, "status": "pending"}
			} else {
				var count, position int
				if err = tx.QueryRowContext(ctx, `SELECT COUNT(*) FROM room_items WHERE room_id=?`, msg.RoomID).Scan(&count); err != nil {
					return err
				}
				if count >= 500 {
					return fail(409, "ROOM_QUEUE_FULL")
				}
				position = count
				if in.AfterItemID != nil {
					var previous int
					if e := tx.QueryRowContext(ctx, `SELECT position FROM room_items WHERE id=? AND room_id=?`,
						*in.AfterItemID, msg.RoomID).Scan(&previous); e != nil {
						return fail(400, "INVALID_ROOM_OPERATION")
					}
					position = previous + 1
					if _, e := tx.ExecContext(ctx, `UPDATE room_items SET position=position+1 WHERE room_id=? AND position>=?`,
						msg.RoomID, position); e != nil {
						return e
					}
				}
				itemID := id("item_")
				_, err = tx.ExecContext(ctx, `INSERT INTO room_items(id,room_id,track_key,snapshot_json,position,requested_by,created_at) VALUES (?,?,?,?,?,?,?)`,
					itemID, msg.RoomID, in.Track.Key, string(raw), position, uid, now())
				payload = map[string]any{"roomItemId": itemID, "track": in.Track, "position": position, "requestedBy": uid}
			}
		// 审批点歌请求：仅 owner/admin；批准则将曲目追加到队列尾部，驳回只更新请求状态。
		case "room.request-review":
			if role != "owner" && role != "admin" {
				return fail(403, "ROOM_FORBIDDEN")
			}
			var in struct {
				BaseVersion int64  `json:"baseVersion"`
				ReviewID    string `json:"requestId"`
				Approve     bool   `json:"approve"`
			}
			if strictJSON(msg.Payload, &in) != nil || in.ReviewID == "" {
				return fail(400, "INVALID_ROOM_OPERATION")
			}
			var raw, requester, status string
			if e := tx.QueryRowContext(ctx, `SELECT snapshot_json,requester_id,status FROM room_requests WHERE id=? AND room_id=?`, in.ReviewID, msg.RoomID).Scan(&raw, &requester, &status); e != nil {
				return fail(404, "NOT_FOUND")
			}
			if status != "pending" {
				return fail(409, "REQUEST_ALREADY_REVIEWED")
			}
			nextStatus := "rejected"
			if in.Approve {
				nextStatus = "approved"
				var track trackSnapshot
				if e := json.Unmarshal([]byte(raw), &track); e != nil {
					return e
				}
				var count int
				if e := tx.QueryRowContext(ctx, `SELECT COUNT(*) FROM room_items WHERE room_id=?`, msg.RoomID).Scan(&count); e != nil {
					return e
				}
				if count >= 500 {
					return fail(409, "ROOM_QUEUE_FULL")
				}
				itemID := id("item_")
				if _, e := tx.ExecContext(ctx, `INSERT INTO room_items(id,room_id,track_key,snapshot_json,position,requested_by,created_at) VALUES (?,?,?,?,?,?,?)`,
					itemID, msg.RoomID, track.Key, raw, count, requester, now()); e != nil {
					return e
				}
				payload = map[string]any{"requestId": in.ReviewID, "status": nextStatus, "roomItemId": itemID, "requestedBy": requester}
			} else {
				payload = map[string]any{"requestId": in.ReviewID, "status": nextStatus, "requestedBy": requester}
			}
			_, err = tx.ExecContext(ctx, `UPDATE room_requests SET status=?,reviewed_at=? WHERE id=?`, nextStatus, now(), in.ReviewID)
		// 移出队列：owner/admin 或添加者本人可删；删除后前移后续位置，
		// 若删的是正在播放的曲目则清空播放状态。
		case "room.queue.remove":
			var in struct {
				BaseVersion int64  `json:"baseVersion"`
				RoomItemID  string `json:"roomItemId"`
			}
			if strictJSON(msg.Payload, &in) != nil {
				return fail(400, "INVALID_ROOM_OPERATION")
			}
			var requestedBy string
			if e := tx.QueryRowContext(ctx, `SELECT requested_by FROM room_items WHERE id=? AND room_id=?`, in.RoomItemID, msg.RoomID).Scan(&requestedBy); e != nil {
				return fail(404, "NOT_FOUND")
			}
			if role != "owner" && role != "admin" && requestedBy != uid {
				return fail(403, "ROOM_FORBIDDEN")
			}
			var removedPosition int
			if e := tx.QueryRowContext(ctx, `SELECT position FROM room_items WHERE id=?`, in.RoomItemID).Scan(&removedPosition); e != nil {
				return e
			}
			if _, err = tx.ExecContext(ctx, `DELETE FROM room_items WHERE id=? AND room_id=?`, in.RoomItemID, msg.RoomID); err != nil {
				return err
			}
			_, err = tx.ExecContext(ctx, `UPDATE room_items SET position=position-1 WHERE room_id=? AND position>?`, msg.RoomID, removedPosition)
			if err != nil {
				return err
			}
			var previous string
			if err = tx.QueryRowContext(ctx, `SELECT playback_json FROM rooms WHERE id=?`, msg.RoomID).Scan(&previous); err != nil {
				return err
			}
			var playing struct {
				CurrentItemID string `json:"currentItemId"`
			}
			if err = json.Unmarshal([]byte(previous), &playing); err != nil {
				return err
			}
			if playing.CurrentItemID == in.RoomItemID {
				_, err = tx.ExecContext(ctx, `UPDATE rooms SET playback_json='{}' WHERE id=?`, msg.RoomID)
			}
			payload = map[string]any{"roomItemId": in.RoomItemID}
		// 队列重排：仅 owner/admin。先在内存中重算完整顺序，再逐行回写 position。
		case "room.queue.move":
			if role != "owner" && role != "admin" {
				return fail(403, "ROOM_FORBIDDEN")
			}
			var in struct {
				BaseVersion int64   `json:"baseVersion"`
				RoomItemID  string  `json:"roomItemId"`
				AfterItemID *string `json:"afterItemId"`
			}
			if strictJSON(msg.Payload, &in) != nil {
				return fail(400, "INVALID_ROOM_OPERATION")
			}
			rows, e := tx.QueryContext(ctx, `SELECT id FROM room_items WHERE room_id=? ORDER BY position`, msg.RoomID)
			if e != nil {
				return e
			}
			ids := []string{}
			for rows.Next() {
				var item string
				if e = rows.Scan(&item); e != nil {
					rows.Close()
					return e
				}
				ids = append(ids, item)
			}
			e = rows.Err()
			rows.Close()
			if e != nil {
				return e
			}
			found := false
			remaining := []string{}
			for _, item := range ids {
				if item == in.RoomItemID {
					found = true
				} else {
					remaining = append(remaining, item)
				}
			}
			if !found {
				return fail(404, "NOT_FOUND")
			}
			insert := 0
			if in.AfterItemID != nil {
				insert = -1
				for i, item := range remaining {
					if item == *in.AfterItemID {
						insert = i + 1
						break
					}
				}
				if insert < 0 {
					return fail(400, "INVALID_ROOM_OPERATION")
				}
			}
			remaining = append(remaining[:insert], append([]string{in.RoomItemID}, remaining[insert:]...)...)
			for i, item := range remaining {
				if _, e = tx.ExecContext(ctx, `UPDATE room_items SET position=? WHERE id=? AND room_id=?`, i, item, msg.RoomID); e != nil {
					return e
				}
			}
			payload = map[string]any{"roomItemId": in.RoomItemID, "afterItemId": in.AfterItemID}
		// 播放同步：play/pause/seek 更新房间 playback_json（当前曲目、进度毫秒、
		// 播放态与服务器时间戳），客户端据此对齐各自进度；seek 保持现有播放态；
		// 权限由 playbackPermission 决定（all_members 或仅 owner/admin）。
		case "room.play", "room.pause", "room.seek":
			if playbackPermission != "all_members" && role != "owner" && role != "admin" {
				return fail(403, "ROOM_FORBIDDEN")
			}
			var in struct {
				BaseVersion int64  `json:"baseVersion"`
				RoomItemID  string `json:"roomItemId"`
				PositionMS  int64  `json:"positionMs"`
			}
			if strictJSON(msg.Payload, &in) != nil || in.PositionMS < 0 {
				return fail(400, "INVALID_ROOM_OPERATION")
			}
			if in.RoomItemID != "" {
				var count int
				if e := tx.QueryRowContext(ctx, `SELECT COUNT(*) FROM room_items WHERE id=? AND room_id=?`, in.RoomItemID, msg.RoomID).Scan(&count); e != nil {
					return e
				}
				if count == 0 {
					return fail(404, "NOT_FOUND")
				}
			}
			isPlaying := msg.Type != "room.pause"
			if msg.Type == "room.seek" {
				var previous string
				if err = tx.QueryRowContext(ctx, `SELECT playback_json FROM rooms WHERE id=?`, msg.RoomID).Scan(&previous); err != nil {
					return err
				}
				var state struct {
					IsPlaying bool `json:"isPlaying"`
				}
				if err = json.Unmarshal([]byte(previous), &state); err != nil {
					return err
				}
				isPlaying = state.IsPlaying
			}
			if in.RoomItemID == "" {
				return fail(400, "INVALID_ROOM_OPERATION")
			}
			play := map[string]any{"currentItemId": in.RoomItemID, "positionMs": in.PositionMS, "serverTimeMs": now(), "isPlaying": isPlaying, "mode": "listLoop"}
			raw, _ := json.Marshal(play)
			_, err = tx.ExecContext(ctx, `UPDATE rooms SET playback_json=? WHERE id=?`, string(raw), msg.RoomID)
			payload = play
		// 房主移交：仅 owner；目标必须是正式成员（非 guest），交接 role 与 rooms.owner_id，
		// 回执携带新成员表，广播后各端刷新权限视图。
		case "room.owner.transfer":
			if role != "owner" {
				return fail(403, "ROOM_FORBIDDEN")
			}
			var in struct {
				BaseVersion  int64  `json:"baseVersion"`
				TargetUserID string `json:"targetUserId"`
			}
			if strictJSON(msg.Payload, &in) != nil || in.TargetUserID == "" || in.TargetUserID == uid {
				return fail(400, "INVALID_ROOM_OPERATION")
			}
			var targetRole string
			if e := tx.QueryRowContext(ctx, `SELECT role FROM room_members WHERE room_id=? AND user_id=? AND left_at IS NULL`, msg.RoomID, in.TargetUserID).Scan(&targetRole); errors.Is(e, sql.ErrNoRows) {
				return fail(404, "ROOM_MEMBER_NOT_FOUND")
			} else if e != nil {
				return e
			}
			if targetRole == "guest" {
				return fail(403, "ROOM_FORBIDDEN")
			}
			if _, err = tx.ExecContext(ctx, `UPDATE room_members SET role='member' WHERE room_id=? AND role='owner'`, msg.RoomID); err != nil {
				return err
			}
			if _, err = tx.ExecContext(ctx, `UPDATE room_members SET role='owner' WHERE room_id=? AND user_id=? AND left_at IS NULL`, msg.RoomID, in.TargetUserID); err != nil {
				return err
			}
			if _, err = tx.ExecContext(ctx, `UPDATE rooms SET owner_id=? WHERE id=?`, in.TargetUserID, msg.RoomID); err != nil {
				return err
			}
			members := []any{}
			rows, queryErr := tx.QueryContext(ctx, `SELECT user_id,role FROM room_members WHERE room_id=? AND left_at IS NULL ORDER BY joined_at,user_id`, msg.RoomID)
			if queryErr != nil {
				return queryErr
			}
			for rows.Next() {
				var memberID, memberRole string
				if err = rows.Scan(&memberID, &memberRole); err != nil {
					rows.Close()
					return err
				}
				members = append(members, map[string]any{"userId": memberID, "role": memberRole})
			}
			if err = rows.Err(); err != nil {
				rows.Close()
				return err
			}
			rows.Close()
			payload = map[string]any{"ownerId": in.TargetUserID, "members": members, "userId": in.TargetUserID, "reason": "owner_changed"}
		// 房间内聊天：guest 不可发言；限总量 1000 条、每人每分钟 30 条，
		// messageId 复用幂等号校验保证消息不重发。
		case "room.chat.send":
			if role == "guest" {
				return fail(403, "ROOM_FORBIDDEN")
			}
			var in struct {
				BaseVersion int64  `json:"baseVersion"`
				MessageID   string `json:"messageId"`
				Text        string `json:"text"`
			}
			if strictJSON(msg.Payload, &in) != nil || len(in.Text) == 0 || len(in.Text) > 2048 || requiredOperation(in.MessageID) != nil {
				return fail(400, "INVALID_CHAT")
			}
			var count int
			if e := tx.QueryRowContext(ctx, `SELECT COUNT(*) FROM room_messages WHERE room_id=?`, msg.RoomID).Scan(&count); e != nil {
				return e
			}
			if count >= 1000 {
				return fail(429, "ROOM_CHAT_FULL")
			}
			if e := tx.QueryRowContext(ctx, `SELECT COUNT(*) FROM room_messages WHERE room_id=? AND sender_id=? AND created_at>?`,
				msg.RoomID, uid, now()-60000).Scan(&count); e != nil {
				return e
			}
			if count >= 30 {
				return fail(429, "ROOM_CHAT_RATE_LIMITED")
			}
			_, err = tx.ExecContext(ctx, `INSERT INTO room_messages(id,room_id,sender_id,body,created_at) VALUES (?,?,?,?,?)`, in.MessageID, msg.RoomID, uid, in.Text, now())
			payload = map[string]any{"messageId": in.MessageID, "text": in.Text, "senderId": uid}
		// 主动离开：标记 left_at；离开者是房主时按加入顺序转交 owner；
		// 回执携带最新成员表广播全房，连接循环随后关闭本人 socket。
		case "room.leave":
			var in struct {
				BaseVersion int64 `json:"baseVersion"`
			}
			if strictJSON(msg.Payload, &in) != nil {
				return fail(400, "INVALID_ROOM_OPERATION")
			}
			if _, err = tx.ExecContext(ctx, `UPDATE room_members SET left_at=? WHERE room_id=? AND user_id=? AND left_at IS NULL`, now(), msg.RoomID, uid); err != nil {
				return err
			}
			if role == "owner" {
				var next string
				err = tx.QueryRowContext(ctx, `SELECT user_id FROM room_members
					WHERE room_id=? AND left_at IS NULL ORDER BY joined_at,user_id LIMIT 1`, msg.RoomID).Scan(&next)
				if errors.Is(err, sql.ErrNoRows) {
					err = nil
				} else if err != nil {
					return err
				} else {
					if _, err = tx.ExecContext(ctx, `UPDATE rooms SET owner_id=? WHERE id=?`, next, msg.RoomID); err != nil {
						return err
					}
					if _, err = tx.ExecContext(ctx, `UPDATE room_members SET role='member' WHERE room_id=? AND role='owner'`, msg.RoomID); err != nil {
						return err
					}
					if _, err = tx.ExecContext(ctx, `UPDATE room_members SET role='owner' WHERE room_id=? AND user_id=? AND left_at IS NULL`, msg.RoomID, next); err != nil {
						return err
					}
				}
			}
			var ownerID string
			if err = tx.QueryRowContext(ctx, `SELECT owner_id FROM rooms WHERE id=?`, msg.RoomID).Scan(&ownerID); err != nil {
				return err
			}
			members := []any{}
			rows, queryErr := tx.QueryContext(ctx, `SELECT user_id,role FROM room_members WHERE room_id=? AND left_at IS NULL ORDER BY joined_at,user_id`, msg.RoomID)
			if queryErr != nil {
				return queryErr
			}
			for rows.Next() {
				var memberID, memberRole string
				if err = rows.Scan(&memberID, &memberRole); err != nil {
					rows.Close()
					return err
				}
				members = append(members, map[string]any{"userId": memberID, "role": memberRole})
			}
			if err = rows.Err(); err != nil {
				rows.Close()
				return err
			}
			rows.Close()
			payload = map[string]any{"status": "active", "userId": uid, "ownerId": ownerID, "members": members, "reason": "leave"}
		// 未识别的操作类型一律拒绝，避免协议被随意扩展。
		default:
			return fail(400, "UNSUPPORTED_ROOM_OPERATION")
		}
		if err != nil {
			return err
		}
		_, err = tx.ExecContext(ctx, `UPDATE rooms SET version=version+1,updated_at=? WHERE id=?`, now(), msg.RoomID)
		if err != nil {
			return err
		}
		reply = map[string]any{"type": msg.Type, "requestId": msg.RequestID, "operationId": msg.OperationID, "roomId": msg.RoomID, "version": version + 1, "payload": payload}
		raw, _ := json.Marshal(reply)
		_, err = tx.ExecContext(ctx, `INSERT INTO room_operations(room_id,operation_id,actor_id,request_hash,result_json,resulting_version,created_at) VALUES (?,?,?,?,?,?,?)`,
			msg.RoomID, msg.OperationID, uid, hash, string(raw), version+1, now())
		return err
	})
	return reply, err
}
