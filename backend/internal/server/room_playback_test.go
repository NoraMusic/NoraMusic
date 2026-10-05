package server

import (
	"context"
	"encoding/json"
	"net/http"
	"strings"
	"testing"
	"time"

	"github.com/coder/websocket"
)

func TestRoomSeekRetainsPauseAndRemovingCurrentClearsPlayback(t *testing.T) {
	c, s := setup(t, "invite-123")
	owner := c.register("room-controls@example.com", "invite-123")["account"].(map[string]any)["id"].(string)
	status, response := c.request("POST", "/api/v1/rooms", map[string]any{
		"operationId": "op_controls_room", "name": "Controls", "type": "multi", "joinPolicy": "open",
	})
	if status != 201 {
		t.Fatal(response)
	}
	rid := response["data"].(map[string]any)["room"].(map[string]any)["roomId"].(string)
	var sid string
	if err := s.DB.QueryRow(`SELECT id FROM sessions WHERE user_id=?`, owner).Scan(&sid); err != nil {
		t.Fatal(err)
	}
	var version int64 = 1
	send := func(kind string, payload map[string]any) map[string]any {
		t.Helper()
		payload["baseVersion"] = version
		body, _ := json.Marshal(payload)
		reply, err := s.applyRoomMessage(t.Context(), owner, sid, roomMessage{
			Type: kind, OperationID: id("op_"), RoomID: rid, Version: version, Payload: body,
		})
		if err != nil {
			t.Fatal(err)
		}
		version++
		return reply.(map[string]any)["payload"].(map[string]any)
	}
	item := send("room.queue.add", map[string]any{"track": sampleTrack()})["roomItemId"]
	send("room.play", map[string]any{"roomItemId": item, "positionMs": 0})
	send("room.pause", map[string]any{"roomItemId": item, "positionMs": 1000})
	seek := send("room.seek", map[string]any{"roomItemId": item, "positionMs": 3000})
	if seek["isPlaying"] != false {
		t.Fatalf("seeking a paused room resumed playback: %v", seek)
	}
	send("room.queue.remove", map[string]any{"roomItemId": item})
	snapshot, err := s.roomSnapshot(t.Context(), rid, owner)
	if err != nil {
		t.Fatal(err)
	}
	var playback map[string]any
	if err = json.Unmarshal(snapshot["playback"].(json.RawMessage), &playback); err != nil {
		t.Fatal(err)
	}
	if len(playback) != 0 {
		t.Fatalf("removed current item retained playback: %v", playback)
	}
	if snapshot["serverTimeMs"] == nil {
		t.Fatal("missing clock calibration")
	}
}

func TestTwoRoomClientsRequestChatPlaybackReconnectAndClose(t *testing.T) {
	owner, _ := setup(t, "invite-123")
	owner.register("room-owner@example.com", "invite-123")
	member := &testClient{t: t, server: owner.server}
	memberID := member.register("room-member@example.com", "invite-123")["account"].(map[string]any)["id"].(string)
	status, response := owner.request("POST", "/api/v1/rooms", map[string]any{
		"operationId": "op_two_room", "name": "Two clients", "type": "duo", "joinPolicy": "open",
	})
	if status != 201 {
		t.Fatal(response)
	}
	rid := response["data"].(map[string]any)["room"].(map[string]any)["roomId"].(string)
	ctx, cancel := context.WithTimeout(t.Context(), 15*time.Second)
	defer cancel()
	read := func(conn *websocket.Conn) map[string]any {
		t.Helper()
		_, raw, err := conn.Read(ctx)
		if err != nil {
			t.Fatal(err)
		}
		var message map[string]any
		if err = json.Unmarshal(raw, &message); err != nil {
			t.Fatal(err)
		}
		return message
	}
	dial := func(client *testClient, operations []string) (*websocket.Conn, map[string]any) {
		t.Helper()
		conn, _, err := websocket.Dial(ctx,
			"ws"+strings.TrimPrefix(owner.server.URL, "http")+"/api/v1/rooms/"+rid+"/ws",
			&websocket.DialOptions{HTTPHeader: http.Header{"Authorization": {"Bearer " + client.token}}})
		if err != nil {
			t.Fatal(err)
		}
		t.Cleanup(func() { conn.CloseNow() })
		raw, _ := json.Marshal(map[string]any{
			"type": "room.join", "operationId": id("op_"), "roomId": rid, "version": 0,
			"payload": map[string]any{"lastKnownVersion": 0, "operationIds": operations},
		})
		if err = conn.Write(ctx, websocket.MessageText, raw); err != nil {
			t.Fatal(err)
		}
		return conn, read(conn)
	}
	ownerWS, _ := dial(owner, []string{})
	status, response = member.request("POST", "/api/v1/rooms/join", map[string]any{
		"operationId": "op_two_join", "roomId": rid,
	})
	if status != 200 {
		t.Fatal(response)
	}
	joined := read(ownerWS)
	if joined["type"] != "room.members.changed" {
		t.Fatal(joined)
	}
	memberWS, joinedSnapshot := dial(member, []string{})
	if len(joinedSnapshot["payload"].(map[string]any)["members"].([]any)) != 2 {
		t.Fatal(joinedSnapshot)
	}
	version := int64(2)
	send := func(conn *websocket.Conn, kind, operation string, payload map[string]any) {
		t.Helper()
		payload["baseVersion"] = version
		raw, _ := json.Marshal(map[string]any{
			"type": kind, "operationId": operation, "roomId": rid,
			"version": version, "payload": payload,
		})
		if err := conn.Write(ctx, websocket.MessageText, raw); err != nil {
			t.Fatal(err)
		}
	}
	send(memberWS, "room.queue.add", "op_two_denied", map[string]any{"track": sampleTrack()})
	if denied := read(memberWS); denied["error"].(map[string]any)["code"] != "ROOM_FORBIDDEN" {
		t.Fatal(denied)
	}
	send(memberWS, "room.request-song", "op_two_request", map[string]any{"track": sampleTrack()})
	request := read(ownerWS)
	read(memberWS)
	version++
	requestID := request["payload"].(map[string]any)["requestId"]
	if request["payload"].(map[string]any)["requestedBy"] != memberID {
		t.Fatalf("request notification recipient missing: %v", request)
	}
	send(ownerWS, "room.request-review", "op_two_approve", map[string]any{"requestId": requestID, "approve": true})
	approved := read(ownerWS)
	read(memberWS)
	version++
	if approved["payload"].(map[string]any)["requestedBy"] != memberID {
		t.Fatalf("review notification recipient missing: %v", approved)
	}
	item := approved["payload"].(map[string]any)["roomItemId"]
	send(ownerWS, "room.play", "op_two_play", map[string]any{"roomItemId": item, "positionMs": 4000})
	read(ownerWS)
	playing := read(memberWS)
	version++
	if playing["payload"].(map[string]any)["currentItemId"] != item {
		t.Fatal(playing)
	}
	send(memberWS, "room.chat.send", "op_two_chat", map[string]any{"messageId": "msg_two", "text": "hello"})
	read(ownerWS)
	read(memberWS)
	version++
	memberWS.CloseNow()
	left := read(ownerWS)
	if left["type"] != "room.members.changed" {
		t.Fatalf("unexpected member leave event: %v", left)
	}
	leftPayload, ok := left["payload"].(map[string]any)
	if !ok || leftPayload["reason"] != "leave" || leftPayload["userId"] != memberID {
		t.Fatalf("member leave was not committed before rejoin: %v", left)
	}
	status, response = member.request("POST", "/api/v1/rooms/join", map[string]any{
		"operationId": "op_two_rejoin", "roomId": rid,
	})
	if status != http.StatusOK {
		t.Fatalf("member rejoin: %d %v", status, response)
	}
	joinedEvent := read(ownerWS)
	if joinedEvent["type"] != "room.members.changed" {
		t.Fatalf("unexpected member rejoin event: %v", joinedEvent)
	}
	joinedPayload, ok := joinedEvent["payload"].(map[string]any)
	if !ok || joinedPayload["reason"] != "join" || joinedPayload["userId"] != memberID {
		t.Fatalf("member rejoin was not committed: %v", joinedEvent)
	}
	joinedSnapshot, ok = response["data"].(map[string]any)["room"].(map[string]any)
	if !ok {
		t.Fatalf("member rejoin missing room snapshot: %v", response)
	}
	joinedRoom, ok := joinedSnapshot["room"].(map[string]any)
	if !ok {
		t.Fatalf("member rejoin snapshot missing room metadata: %v", joinedSnapshot)
	}
	joinedVersion, ok := joinedRoom["version"].(float64)
	if !ok {
		t.Fatalf("member rejoin room version missing or invalid: %v", joinedRoom)
	}
	version = int64(joinedVersion)
	memberWS, restored := dial(member, []string{"op_two_chat"})
	payload := restored["payload"].(map[string]any)
	if len(payload["committedOperations"].([]any)) != 1 || len(payload["messages"].([]any)) != 1 {
		t.Fatalf("reconciliation failed: %v", restored)
	}
	send(ownerWS, "room.leave", "op_two_close", map[string]any{})
	// The owner leaves without closing the room; the remaining member becomes owner.
	leaveEvent := read(memberWS)
	if leaveEvent["type"] != "room.leave" {
		t.Fatalf("unexpected leave event: %v", leaveEvent)
	}
	status, response = member.request("GET", "/api/v1/rooms/"+rid, nil)
	if status != http.StatusOK {
		t.Fatalf("room remained unavailable after owner leave: %d %v", status, response)
	}
	roomData := response["data"].(map[string]any)
	roomSnapshot := roomData["room"].(map[string]any)
	if roomSnapshot["ownerId"] != memberID {
		t.Fatalf("remaining member did not become owner: %v", roomSnapshot)
	}
}
