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

type roomHub struct {
	mu      sync.Mutex
	clients map[string]map[*roomClient]struct{}
}
type roomClient struct {
	conn    *websocket.Conn
	mu      sync.Mutex
	events  chan []byte
	room    string
	user    string
	session string
}

func newRoomHub() *roomHub    { return &roomHub{clients: map[string]map[*roomClient]struct{}{}} }
func (h *roomHub) count() int { h.mu.Lock(); defer h.mu.Unlock(); return len(h.clients) }
func (h *roomHub) connections() int {
	h.mu.Lock()
	defer h.mu.Unlock()
	count := 0
	for _, clients := range h.clients {
		count += len(clients)
	}
	return count
}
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
func (h *roomHub) broadcast(room string, message any) {
	h.broadcastExcept(room, nil, message)
}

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

// closeEmptyRoom atomically detaches the current connections from the hub.
// The caller must have already observed an empty membership set; the second
// check prevents a concurrent join from having its newly opened connection
// closed as part of stale cleanup.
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

func (s *Server) CloseRooms() { s.rooms.closeAll(); s.waitForObjectStorageSync() }
func (c *roomClient) send(ctx context.Context, value any) error {
	raw, err := json.Marshal(value)
	if err != nil {
		return err
	}
	return c.write(ctx, raw)
}

func (c *roomClient) write(ctx context.Context, raw []byte) error {
	c.mu.Lock()
	defer c.mu.Unlock()
	return c.conn.Write(ctx, websocket.MessageText, raw)
}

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

type roomMessage struct {
	Type        string          `json:"type"`
	RequestID   string          `json:"requestId"`
	OperationID string          `json:"operationId"`
	RoomID      string          `json:"roomId"`
	Version     int64           `json:"version"`
	Payload     json.RawMessage `json:"payload"`
}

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
				// Deliver the leave receipt directly before closing this client's
				// socket; other members receive the same event through the hub.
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
