package server

import (
	"bytes"
	"context"
	"crypto/ed25519"
	"crypto/rand"
	"crypto/sha256"
	"encoding/base64"
	"encoding/hex"
	"encoding/json"
	"fmt"
	"io"
	"mime/multipart"
	"net/http"
	"net/http/httptest"
	"net/url"
	"os"
	"path/filepath"
	"strings"
	"sync"
	"testing"
	"time"

	"github.com/coder/websocket"
	"github.com/mynora/noramusic/backend/internal/config"
	"github.com/mynora/noramusic/backend/internal/maintenance"
	"github.com/mynora/noramusic/backend/internal/storage"
)

type testClient struct {
	t      *testing.T
	server *httptest.Server
	token  string
}

func setup(t *testing.T, invite string) (*testClient, *Server) {
	t.Helper()
	dir := t.TempDir()
	db, err := storage.Open(filepath.Join(dir, "test.db"))
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { db.Close() })
	base, _ := url.Parse("https://example.invalid/noramusic/")
	cfg := config.Config{DatabasePath: filepath.Join(dir, "test.db"), DataDir: dir, PublicBaseURL: base,
		InviteDigest: sha256.Sum256([]byte(invite)), RegistrationOn: invite != "",
		AccessTTL: 15 * time.Minute, RefreshTTL: 30 * 24 * time.Hour, MaxBackupBytes: 16 << 20, InstanceID: "test"}
	s := New(db, cfg)
	httpServer := httptest.NewServer(s.Handler())
	t.Cleanup(httpServer.Close)
	return &testClient{t: t, server: httpServer}, s
}

func (c *testClient) request(method, path string, body any) (int, map[string]any) {
	c.t.Helper()
	var reader io.Reader
	if body != nil {
		raw, e := json.Marshal(body)
		if e != nil {
			c.t.Fatal(e)
		}
		reader = bytes.NewReader(raw)
	}
	req, e := http.NewRequest(method, c.server.URL+path, reader)
	if e != nil {
		c.t.Fatal(e)
	}
	req.Header.Set("Content-Type", "application/json")
	if c.token != "" {
		req.Header.Set("Authorization", "Bearer "+c.token)
	}
	res, e := http.DefaultClient.Do(req)
	if e != nil {
		c.t.Fatal(e)
	}
	defer res.Body.Close()
	if res.StatusCode == 204 {
		return res.StatusCode, nil
	}
	var result map[string]any
	if e = json.NewDecoder(res.Body).Decode(&result); e != nil {
		c.t.Fatalf("%s: %v", path, e)
	}
	return res.StatusCode, result
}

func (c *testClient) register(email, invite string) map[string]any {
	c.t.Helper()
	status, response := c.request("POST", "/api/v1/auth/register", map[string]any{"email": email, "password": "passphrase-12345", "inviteCode": invite})
	if status != 201 {
		c.t.Fatalf("register: %d %v", status, response)
	}
	data := response["data"].(map[string]any)
	c.token = data["session"].(map[string]any)["accessToken"].(string)
	return data
}

func expectCode(t *testing.T, status int, response map[string]any, wantStatus int, wantCode string) {
	t.Helper()
	if status != wantStatus || response["error"].(map[string]any)["code"] != wantCode {
		t.Fatalf("got %d %v, want %d %s", status, response, wantStatus, wantCode)
	}
}

func TestRegistrationAndRefresh(t *testing.T) {
	c, s := setup(t, "invite-123")
	status, body := c.request("POST", "/api/v1/auth/register", map[string]any{"email": "a@example.com", "password": "passphrase-12345"})
	expectCode(t, status, body, 400, "INVITE_CODE_REQUIRED")
	status, body = c.request("POST", "/api/v1/auth/register", map[string]any{"email": "a@example.com", "password": "passphrase-12345", "inviteCode": "wrong"})
	expectCode(t, status, body, 403, "INVITE_CODE_INVALID")
	created := c.register("a@example.com", "invite-123")
	refresh := created["session"].(map[string]any)["refreshToken"].(string)
	status, body = c.request("GET", "/api/v1/account", nil)
	if status != 200 {
		t.Fatalf("account: %v", body)
	}
	status, body = c.request("POST", "/api/v1/auth/refresh", map[string]any{"refreshToken": refresh})
	if status != 200 {
		t.Fatalf("refresh: %d %v", status, body)
	}
	newToken := body["data"].(map[string]any)["session"].(map[string]any)["accessToken"].(string)
	status, body = c.request("POST", "/api/v1/auth/refresh", map[string]any{"refreshToken": refresh})
	expectCode(t, status, body, 401, "AUTH_EXPIRED")
	c.token = newToken
	status, body = c.request("GET", "/api/v1/account", nil)
	expectCode(t, status, body, 401, "AUTH_EXPIRED")
	s.Config.RegistrationOn = false
	status, body = c.request("POST", "/api/v1/auth/register", map[string]any{"email": "b@example.com", "password": "passphrase-12345", "inviteCode": "invite-123"})
	expectCode(t, status, body, 503, "REGISTRATION_UNAVAILABLE")
	status, body = c.request("POST", "/api/v1/auth/login", map[string]any{"email": "a@example.com", "password": "passphrase-12345"})
	if status != 200 {
		t.Fatalf("existing login: %d %v", status, body)
	}
}

func TestConcurrentRefreshReplay(t *testing.T) {
	c, _ := setup(t, "invite-123")
	created := c.register("race@example.com", "invite-123")
	refresh := created["session"].(map[string]any)["refreshToken"].(string)
	var wg sync.WaitGroup
	statuses := make(chan int, 2)
	for range 2 {
		wg.Add(1)
		go func() {
			defer wg.Done()
			status, _ := c.request("POST", "/api/v1/auth/refresh", map[string]any{"refreshToken": refresh})
			statuses <- status
		}()
	}
	wg.Wait()
	close(statuses)
	success, rejected := 0, 0
	for status := range statuses {
		switch status {
		case 200:
			success++
		case 401:
			rejected++
		default:
			t.Errorf("unexpected refresh status %d", status)
		}
	}
	if success != 1 || rejected != 1 {
		t.Fatalf("refresh statuses: success %d rejected %d", success, rejected)
	}
}

func sampleTrack() map[string]any {
	return map[string]any{"schemaVersion": 1, "key": "kw:100001", "title": "Test", "artistNames": []string{"Artist"}, "albumTitle": nil, "durationMs": 180000, "coverUrl": nil}
}

func TestPlaylistSyncAndShare(t *testing.T) {
	c, _ := setup(t, "invite-123")
	c.register("a@example.com", "invite-123")
	entry := map[string]any{"trackKey": "kw:100001", "snapshot": sampleTrack()}
	create := map[string]any{"operationId": "op_playlist_create", "title": "List", "entries": []any{entry}}
	status, response := c.request("POST", "/api/v1/playlists", create)
	if status != 201 {
		t.Fatalf("create: %d %v", status, response)
	}
	playlist := response["data"].(map[string]any)
	pid := playlist["id"].(string)
	status, response = c.request("POST", "/api/v1/playlists", create)
	if status != 200 || response["data"].(map[string]any)["id"] != pid {
		t.Fatalf("repeat: %d %v", status, response)
	}
	status, response = c.request("POST", "/api/v1/playlists", map[string]any{"operationId": "op_playlist_create", "title": "Different"})
	expectCode(t, status, response, 409, "IDEMPOTENCY_KEY_REUSED")
	update := map[string]any{"operationId": "op_playlist_update", "baseVersion": 1, "title": "Changed", "entries": []any{entry}}
	status, response = c.request("PUT", "/api/v1/playlists/"+pid, update)
	if status != 200 {
		t.Fatalf("update: %d %v", status, response)
	}
	update["operationId"] = "op_playlist_stale"
	status, response = c.request("PUT", "/api/v1/playlists/"+pid, update)
	expectCode(t, status, response, 409, "VERSION_CONFLICT")
	status, response = c.request("POST", "/api/v1/sync", map[string]any{"deviceId": "device-1", "cursor": 0, "operations": []any{}})
	if status != 200 || len(response["data"].(map[string]any)["changes"].([]any)) != 2 {
		t.Fatalf("sync: %d %v", status, response)
	}
	share := map[string]any{"operationId": "op_share_create", "type": "track", "targetId": "kw:100001", "title": "Test", "snapshot": sampleTrack(), "accessPolicy": "public"}
	status, response = c.request("POST", "/api/v1/share", share)
	if status != 201 {
		t.Fatalf("share: %d %v", status, response)
	}
	data := response["data"].(map[string]any)
	if !strings.HasPrefix(data["publicUrl"].(string), "https://example.invalid/noramusic/share/") {
		t.Fatal(data)
	}
	invalid := sampleTrack()
	invalid["providerPayload"] = map[string]any{"musicUrl": "https://example.invalid/audio"}
	share["operationId"] = "op_share_invalid"
	share["snapshot"] = invalid
	status, response = c.request("POST", "/api/v1/share", share)
	expectCode(t, status, response, 400, "INVALID_SHARE")
	c.token = ""
	status, response = c.request("GET", "/api/v1/share/"+data["shareId"].(string), nil)
	if status != 200 {
		t.Fatalf("public share: %d %v", status, response)
	}
}

func TestOfflineSyncBatchAndReplay(t *testing.T) {
	c, s := setup(t, "invite-123")
	account := c.register("offline@example.com", "invite-123")["account"].(map[string]any)
	entry := map[string]any{"trackKey": "kw:100001", "snapshot": sampleTrack()}
	operations := []any{
		map[string]any{"operationId": "op_sync_create", "type": "playlist.create", "entityId": "local_1",
			"baseVersion": 0, "payload": map[string]any{"title": "Offline", "entries": []any{entry}}},
		map[string]any{"operationId": "op_sync_rename", "type": "playlist.rename", "entityId": "local_1",
			"baseVersion": 1, "payload": map[string]any{"title": "Renamed"}},
		map[string]any{"operationId": "op_sync_conflict", "type": "playlist.rename", "entityId": "local_1",
			"baseVersion": 1, "payload": map[string]any{"title": "Stale"}},
		map[string]any{"operationId": "op_sync_update", "type": "playlist.update", "entityId": "local_1",
			"baseVersion": 2, "payload": map[string]any{"title": "Updated", "entries": []any{entry}}},
		map[string]any{"operationId": "op_sync_delete", "type": "playlist.delete", "entityId": "local_1",
			"baseVersion": 3, "payload": map[string]any{}},
	}
	request := map[string]any{"deviceId": "device-offline", "cursor": 0, "operations": operations}
	status, response := c.request("POST", "/api/v1/sync", request)
	if status != 200 {
		t.Fatalf("offline sync: %d %v", status, response)
	}
	data := response["data"].(map[string]any)
	if len(data["ackedOperationIds"].([]any)) != 4 || len(data["conflicts"].([]any)) != 1 ||
		len(data["changes"].([]any)) != 4 || data["nextCursor"] != float64(4) {
		t.Fatalf("unexpected sync results: %v", data)
	}
	links := data["entityLinks"].([]any)
	remoteID := links[0].(map[string]any)["remoteId"].(string)
	if !strings.HasPrefix(remoteID, "pl_") {
		t.Fatal(links)
	}
	status, response = c.request("POST", "/api/v1/sync", request)
	if status != 200 || len(response["data"].(map[string]any)["ackedOperationIds"].([]any)) != 4 ||
		response["data"].(map[string]any)["entityLinks"].([]any)[0].(map[string]any)["remoteId"] != remoteID {
		t.Fatalf("replay: %d %v", status, response)
	}
	var count, cursor int
	if err := s.DB.QueryRow(`SELECT COUNT(*) FROM sync_changes WHERE user_id=?`, account["id"]).Scan(&count); err != nil || count != 4 {
		t.Fatalf("duplicate changes: %d %v", count, err)
	}
	if err := s.DB.QueryRow(`SELECT cursor FROM sync_cursors WHERE user_id=? AND device_id='device-offline'`, account["id"]).Scan(&cursor); err != nil || cursor != 4 {
		t.Fatalf("device cursor: %d %v", cursor, err)
	}
	status, response = c.request("POST", "/api/v1/sync", map[string]any{"deviceId": "device-offline", "cursor": 999999, "operations": []any{}})
	expectCode(t, status, response, 400, "INVALID_CURSOR")
}

func TestSyncRetentionWatermark(t *testing.T) {
	c, s := setup(t, "invite-123")
	owner := c.register("retention@example.com", "invite-123")["account"].(map[string]any)["id"].(string)
	status, response := c.request("POST", "/api/v1/playlists", map[string]any{"operationId": "op_retention_create", "title": "One"})
	if status != 201 {
		t.Fatal(response)
	}
	pid := response["data"].(map[string]any)["id"].(string)
	status, response = c.request("PUT", "/api/v1/playlists/"+pid, map[string]any{"operationId": "op_retention_update", "baseVersion": 1, "title": "Two"})
	if status != 200 {
		t.Fatal(response)
	}
	other := c.register("other@example.com", "invite-123")["account"].(map[string]any)["id"].(string)
	status, response = c.request("POST", "/api/v1/playlists", map[string]any{"operationId": "op_other_create", "title": "Other"})
	if status != 201 {
		t.Fatal(response)
	}
	cutoff := time.Now().Add(-90 * 24 * time.Hour)
	if _, err := s.DB.Exec(`UPDATE sync_changes SET created_at=? WHERE user_id=? AND version=1`, cutoff.Add(-time.Hour).UnixMilli(), owner); err != nil {
		t.Fatal(err)
	}
	if err := storage.PruneSyncChanges(t.Context(), s.DB, cutoff); err != nil {
		t.Fatal(err)
	}
	c.token = ""
	status, response = c.request("POST", "/api/v1/auth/login", map[string]any{"email": "retention@example.com", "password": "passphrase-12345"})
	if status != 200 {
		t.Fatal(response)
	}
	c.token = response["data"].(map[string]any)["session"].(map[string]any)["accessToken"].(string)
	status, response = c.request("POST", "/api/v1/sync", map[string]any{"deviceId": "device-retention", "cursor": 0, "operations": []any{}})
	expectCode(t, status, response, 409, "SYNC_CURSOR_EXPIRED")
	var floor int64
	var count int
	if err := s.DB.QueryRow(`SELECT min_supported_cursor FROM sync_retention WHERE user_id=?`, owner).Scan(&floor); err != nil {
		t.Fatal(err)
	}
	status, response = c.request("POST", "/api/v1/sync", map[string]any{"deviceId": "device-retention", "cursor": floor, "operations": []any{}})
	if status != 200 || len(response["data"].(map[string]any)["changes"].([]any)) != 1 {
		t.Fatalf("remaining changes: %d %v", status, response)
	}
	if err := s.DB.QueryRow(`SELECT COUNT(*) FROM sync_retention WHERE user_id=?`, other).Scan(&count); err != nil || count != 0 {
		t.Fatalf("other account retention: %d %v", count, err)
	}
}

func TestBackupAndRooms(t *testing.T) {
	c, _ := setup(t, "invite-123")
	c.register("a@example.com", "invite-123")
	data := []byte(`{"schemaVersion":1,"encrypted":false,"items":[]}`)
	sum := sha256.Sum256(data)
	upload := func(checksum string) (int, map[string]any) {
		t.Helper()
		var body bytes.Buffer
		mw := multipartWriter(t, &body, map[string]string{"operationId": "op_backup_test", "schemaVersion": "1", "encrypted": "false", "checksum": checksum}, data)
		req, e := http.NewRequest("POST", c.server.URL+"/api/v1/backup", &body)
		if e != nil {
			t.Fatal(e)
		}
		req.Header.Set("Authorization", "Bearer "+c.token)
		req.Header.Set("Content-Type", mw)
		res, e := http.DefaultClient.Do(req)
		if e != nil {
			t.Fatal(e)
		}
		defer res.Body.Close()
		var response map[string]any
		if e = json.NewDecoder(res.Body).Decode(&response); e != nil {
			t.Fatal(e)
		}
		return res.StatusCode, response
	}
	status, response := upload("sha256:" + strings.Repeat("0", 64))
	expectCode(t, status, response, 400, "BACKUP_CHECKSUM_MISMATCH")
	status, response = upload("sha256:" + hex.EncodeToString(sum[:]))
	if status != 201 {
		t.Fatalf("upload: %d %v", status, response)
	}
	status, response = upload("sha256:" + hex.EncodeToString(sum[:]))
	if status != 200 {
		t.Fatalf("duplicate upload: %d %v", status, response)
	}
	status, response = c.request("GET", "/api/v1/backup", nil)
	if status != 200 || len(response["data"].([]any)) != 1 {
		t.Fatalf("list: %d %v", status, response)
	}
	backupID := response["data"].([]any)[0].(map[string]any)["backupId"].(string)
	for range 2 {
		status, response = c.request("DELETE", "/api/v1/backup/"+backupID, nil)
		if status != 204 {
			t.Fatalf("delete backup: %d %v", status, response)
		}
	}
	status, response = c.request("GET", "/api/v1/backup", nil)
	if status != 200 || len(response["data"].([]any)) != 0 {
		t.Fatalf("deleted backup listed: %d %v", status, response)
	}
	create := map[string]any{"operationId": "op_room_create", "name": "Room", "type": "multi", "accessCode": "123456", "joinPolicy": "code_required"}
	status, response = c.request("POST", "/api/v1/rooms", create)
	if status != 201 {
		t.Fatalf("room: %d %v", status, response)
	}
	rid := response["data"].(map[string]any)["room"].(map[string]any)["roomId"].(string)
	wsURL := "ws" + strings.TrimPrefix(c.server.URL, "http") + "/api/v1/rooms/" + rid + "/ws"
	conn, _, err := websocket.Dial(t.Context(), wsURL, &websocket.DialOptions{HTTPHeader: http.Header{"Authorization": []string{"Bearer " + c.token}}})
	if err != nil {
		t.Fatal(err)
	}
	defer conn.CloseNow()
	join := fmt.Sprintf(`{"type":"room.join","requestId":"req_join","operationId":"op_join","roomId":"%s","version":0,"payload":{"accessCode":"123456","lastKnownVersion":0}}`, rid)
	if err = conn.Write(t.Context(), websocket.MessageText, []byte(join)); err != nil {
		t.Fatal(err)
	}
	_, raw, err := conn.Read(t.Context())
	if err != nil {
		t.Fatal(err)
	}
	var snapshot map[string]any
	if err = json.Unmarshal(raw, &snapshot); err != nil || snapshot["type"] != "room.snapshot" {
		t.Fatalf("snapshot %v %s", err, raw)
	}
	op := fmt.Sprintf(`{"type":"room.queue.add","requestId":"req_add","operationId":"op_add","roomId":"%s","version":1,"payload":{"baseVersion":1,"track":{"schemaVersion":1,"key":"kw:100001","title":"Test","artistNames":["Artist"]}}}`, rid)
	if err = conn.Write(t.Context(), websocket.MessageText, []byte(op)); err != nil {
		t.Fatal(err)
	}
	_, raw, err = conn.Read(t.Context())
	if err != nil {
		t.Fatal(err)
	}
	var event map[string]any
	if err = json.Unmarshal(raw, &event); err != nil || event["version"] != float64(2) {
		t.Fatalf("event %v %s", err, raw)
	}
	retry := strings.Replace(op, `"req_add"`, `"req_retry"`, 1)
	if err = conn.Write(t.Context(), websocket.MessageText, []byte(retry)); err != nil {
		t.Fatal(err)
	}
	_, raw, err = conn.Read(t.Context())
	if err != nil {
		t.Fatal(err)
	}
	if err = json.Unmarshal(raw, &event); err != nil || event["version"] != float64(2) {
		t.Fatalf("retry event %v %s", err, raw)
	}
	conflict := strings.Replace(op, "op_add", "op_stale", 1)
	if err = conn.Write(t.Context(), websocket.MessageText, []byte(conflict)); err != nil {
		t.Fatal(err)
	}
	_, raw, err = conn.Read(t.Context())
	if err != nil {
		t.Fatal(err)
	}
	if err = json.Unmarshal(raw, &event); err != nil || event["type"] != "room.error" || event["error"].(map[string]any)["code"] != "VERSION_CONFLICT" {
		t.Fatalf("conflict %v %s", err, raw)
	}
	status, response = c.request("GET", "/api/v1/rooms/"+rid, nil)
	if status != 200 || len(response["data"].(map[string]any)["queue"].([]any)) != 1 {
		t.Fatalf("persisted room: %d %v", status, response)
	}
	if err := conn.Close(websocket.StatusNormalClosure, "reconnect"); err != nil {
		t.Fatal(err)
	}
	status, response = c.request("POST", "/api/v1/rooms/join", map[string]any{
		"operationId": "op_rejoin_rest", "roomId": rid, "accessCode": "123456",
	})
	if status != http.StatusOK {
		t.Fatalf("rejoin room: %d %v", status, response)
	}
	joinedSnapshot, ok := response["data"].(map[string]any)["room"].(map[string]any)
	if !ok {
		t.Fatalf("rejoin response missing room snapshot: %v", response)
	}
	joinedRoom, ok := joinedSnapshot["room"].(map[string]any)
	if !ok {
		t.Fatalf("rejoin snapshot missing room metadata: %v", joinedSnapshot)
	}
	rejoinVersion, ok := joinedRoom["version"].(float64)
	if !ok {
		t.Fatalf("rejoin room version missing or invalid: %v", joinedRoom)
	}
	conn, _, err = websocket.Dial(t.Context(), wsURL, &websocket.DialOptions{HTTPHeader: http.Header{"Authorization": []string{"Bearer " + c.token}}})
	if err != nil {
		t.Fatal(err)
	}
	defer conn.CloseNow()
	rejoin := fmt.Sprintf(`{"type":"room.join","requestId":"req_rejoin","operationId":"op_rejoin","roomId":"%s","version":2,"payload":{"accessCode":"123456","lastKnownVersion":1,"operationIds":["op_add"]}}`, rid)
	if err = conn.Write(t.Context(), websocket.MessageText, []byte(rejoin)); err != nil {
		t.Fatal(err)
	}
	_, raw, err = conn.Read(t.Context())
	if err != nil {
		t.Fatal(err)
	}
	if err = json.Unmarshal(raw, &snapshot); err != nil || snapshot["version"] != rejoinVersion ||
		len(snapshot["payload"].(map[string]any)["committedOperations"].([]any)) != 1 {
		t.Fatalf("reconnect snapshot %v %s", err, raw)
	}
}

func TestEmptyUpdatesAndCleanupPendingBackup(t *testing.T) {
	c, s := setup(t, "invite-123")
	status, response := c.request("GET", "/api/v1/updates?platform=android&currentVersion=1.0.0", nil)
	if status != 200 || response["data"].(map[string]any)["available"] != false {
		t.Fatalf("empty update catalogue: %d %v", status, response)
	}
	status, response = c.request("GET", "/api/v1/updates?platform=android&currentVersion=invalid", nil)
	expectCode(t, status, response, 400, "INVALID_VERSION")
	account := c.register("cleanup@example.com", "invite-123")["account"].(map[string]any)["id"].(string)
	path := filepath.Join(s.Config.DataDir, "backups", account, "pending.json")
	if err := os.MkdirAll(filepath.Dir(path), 0700); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(path, []byte("{}"), 0600); err != nil {
		t.Fatal(err)
	}
	if _, err := s.DB.Exec(`INSERT INTO backups(id,owner_id,schema_version,checksum,size_bytes,storage_path,status,created_at,updated_at)
		VALUES ('bkp_pending',?,1,'sha256:test',2,?,'deleting',?,?)`, account, path, now(), now()); err != nil {
		t.Fatal(err)
	}
	if err := s.Cleanup(); err != nil {
		t.Fatal(err)
	}
	var savedStatus string
	if err := s.DB.QueryRow(`SELECT status FROM backups WHERE id='bkp_pending'`).Scan(&savedStatus); err != nil || savedStatus != "deleted" {
		t.Fatalf("cleanup status: %s %v", savedStatus, err)
	}
	if _, err := os.Stat(path); !os.IsNotExist(err) {
		t.Fatalf("cleanup file still present: %v", err)
	}
}

func TestRoomQueueOrderingAndSocketCode(t *testing.T) {
	c, s := setup(t, "invite-123")
	owner := c.register("queue@example.com", "invite-123")["account"].(map[string]any)["id"].(string)
	status, response := c.request("POST", "/api/v1/rooms", map[string]any{
		"operationId": "op_queue_room", "name": "Queue", "type": "multi", "joinPolicy": "code_required", "accessCode": "123456",
	})
	if status != 201 {
		t.Fatal(response)
	}
	rid := response["data"].(map[string]any)["room"].(map[string]any)["roomId"].(string)
	wsURL := "ws" + strings.TrimPrefix(c.server.URL, "http") + "/api/v1/rooms/" + rid + "/ws"
	conn, _, err := websocket.Dial(t.Context(), wsURL, &websocket.DialOptions{HTTPHeader: http.Header{"Authorization": []string{"Bearer " + c.token}}})
	if err != nil {
		t.Fatal(err)
	}
	defer conn.CloseNow()
	badJoin := fmt.Sprintf(`{"type":"room.join","requestId":"req_bad","operationId":"op_bad_join","roomId":"%s","version":0,"payload":{"accessCode":"bad","lastKnownVersion":0}}`, rid)
	if err := conn.Write(t.Context(), websocket.MessageText, []byte(badJoin)); err != nil {
		t.Fatal(err)
	}
	_, raw, err := conn.Read(t.Context())
	if err != nil {
		t.Fatal(err)
	}
	var denied map[string]any
	if err := json.Unmarshal(raw, &denied); err != nil || denied["type"] != "room.error" ||
		denied["error"].(map[string]any)["code"] != "ROOM_ACCESS_DENIED" {
		t.Fatalf("wrong code: %v %s", err, raw)
	}
	var sessionID string
	if err := s.DB.QueryRow(`SELECT id FROM sessions WHERE user_id=?`, owner).Scan(&sessionID); err != nil {
		t.Fatal(err)
	}
	send := func(kind, operation string, version int64, payload map[string]any) map[string]any {
		t.Helper()
		body, err := json.Marshal(payload)
		if err != nil {
			t.Fatal(err)
		}
		result, err := s.applyRoomMessage(t.Context(), owner, sessionID, roomMessage{
			Type: kind, OperationID: operation, RoomID: rid, Version: version, Payload: body,
		})
		if err != nil {
			t.Fatal(err)
		}
		return result.(map[string]any)
	}
	first := send("room.queue.add", "op_queue_first", 1, map[string]any{"baseVersion": 1, "track": sampleTrack()})
	firstID := first["payload"].(map[string]any)["roomItemId"].(string)
	last := send("room.queue.add", "op_queue_last", 2, map[string]any{"baseVersion": 2, "track": sampleTrack()})
	lastID := last["payload"].(map[string]any)["roomItemId"].(string)
	middle := send("room.queue.add", "op_queue_middle", 3, map[string]any{"baseVersion": 3, "track": sampleTrack(), "afterItemId": firstID})
	middleID := middle["payload"].(map[string]any)["roomItemId"].(string)
	check := func(ids ...string) {
		t.Helper()
		rows, err := s.DB.Query(`SELECT id,position FROM room_items WHERE room_id=? ORDER BY position`, rid)
		if err != nil {
			t.Fatal(err)
		}
		defer rows.Close()
		for i, expected := range ids {
			if !rows.Next() {
				t.Fatalf("queue shorter than %v", ids)
			}
			var id string
			var position int
			if err := rows.Scan(&id, &position); err != nil || id != expected || position != i {
				t.Fatalf("queue[%d]=%s @%d, expected %s: %v", i, id, position, expected, err)
			}
		}
		if rows.Next() {
			t.Fatalf("queue longer than %v", ids)
		}
	}
	check(firstID, middleID, lastID)
	send("room.queue.remove", "op_queue_remove", 4, map[string]any{"baseVersion": 4, "roomItemId": middleID})
	check(firstID, lastID)
	valid, _, err := websocket.Dial(t.Context(), wsURL, &websocket.DialOptions{HTTPHeader: http.Header{"Authorization": []string{"Bearer " + c.token}}})
	if err != nil {
		t.Fatal(err)
	}
	defer valid.CloseNow()
	join := fmt.Sprintf(`{"type":"room.join","requestId":"req_valid","operationId":"op_valid_join","roomId":"%s","version":5,"payload":{"accessCode":"123456","lastKnownVersion":0}}`, rid)
	if err := valid.Write(t.Context(), websocket.MessageText, []byte(join)); err != nil {
		t.Fatal(err)
	}
	if _, _, err := valid.Read(t.Context()); err != nil {
		t.Fatal(err)
	}
	status, response = c.request("POST", "/api/v1/auth/logout", map[string]any{})
	if status != 204 {
		t.Fatalf("logout: %d %v", status, response)
	}
	readCtx, cancel := context.WithTimeout(t.Context(), 3*time.Second)
	defer cancel()
	if _, _, err := valid.Read(readCtx); err == nil || readCtx.Err() != nil {
		t.Fatalf("room connection not closed after logout: %v", err)
	}
}

func TestMemberAccessAndPersistence(t *testing.T) {
	c, s := setup(t, "invite-123")
	first := c.register("owner@example.com", "invite-123")
	ownerToken := first["session"].(map[string]any)["accessToken"].(string)
	status, response := c.request("POST", "/api/v1/rooms", map[string]any{
		"operationId": "op_create_private", "name": "Private", "type": "multi",
		"joinPolicy": "code_required", "accessCode": "782911",
	})
	if status != 201 {
		t.Fatalf("create room: %d %v", status, response)
	}
	roomID := response["data"].(map[string]any)["room"].(map[string]any)["roomId"].(string)
	other := c.register("member@example.com", "invite-123")
	memberToken := other["session"].(map[string]any)["accessToken"].(string)
	status, response = c.request("GET", "/api/v1/rooms/"+roomID, nil)
	expectCode(t, status, response, 403, "ROOM_FORBIDDEN")
	status, response = c.request("POST", "/api/v1/rooms/join", map[string]any{
		"operationId": "op_join_private", "roomId": roomID, "accessCode": "wrong",
	})
	expectCode(t, status, response, 403, "ROOM_ACCESS_DENIED")
	status, response = c.request("POST", "/api/v1/rooms/join", map[string]any{
		"operationId": "op_join_private", "roomId": roomID, "accessCode": "782911",
	})
	if status != 200 {
		t.Fatalf("join room: %d %v", status, response)
	}
	c.token = ownerToken
	status, response = c.request("GET", "/api/v1/diagnostics", nil)
	expectCode(t, status, response, 403, "FORBIDDEN")
	if err := maintenance.InitAdmin(t.Context(), s.DB, "owner@example.com", "admin-private-password"); err != nil {
		t.Fatal(err)
	}
	status, response = c.request("GET", "/api/v1/diagnostics", nil)
	if status != 200 {
		t.Fatalf("admin diagnostics: %d %v", status, response)
	}
	c.token = memberToken
	status, response = c.request("GET", "/api/v1/rooms/"+roomID, nil)
	if status != 200 {
		t.Fatalf("member snapshot: %d %v", status, response)
	}
	reopened, err := storage.Open(s.Config.DatabasePath)
	if err != nil {
		t.Fatal(err)
	}
	defer reopened.Close()
	var count int
	if err := reopened.QueryRow(`SELECT COUNT(*) FROM room_members WHERE room_id=? AND left_at IS NULL`, roomID).Scan(&count); err != nil || count != 2 {
		t.Fatalf("persisted room membership: %d %v", count, err)
	}
}

func TestEncryptedBackupManifest(t *testing.T) {
	c, _ := setup(t, "invite-123")
	c.register("encrypted@example.com", "invite-123")
	upload := func(op string, data []byte) (int, map[string]any) {
		t.Helper()
		sum := sha256.Sum256(data)
		var body bytes.Buffer
		contentType := multipartWriter(t, &body, map[string]string{
			"operationId": op, "schemaVersion": "1", "encrypted": "true",
			"checksum": "sha256:" + hex.EncodeToString(sum[:]),
		}, data)
		req, err := http.NewRequest("POST", c.server.URL+"/api/v1/backup", &body)
		if err != nil {
			t.Fatal(err)
		}
		req.Header.Set("Content-Type", contentType)
		req.Header.Set("Authorization", "Bearer "+c.token)
		res, err := http.DefaultClient.Do(req)
		if err != nil {
			t.Fatal(err)
		}
		defer res.Body.Close()
		var value map[string]any
		if err := json.NewDecoder(res.Body).Decode(&value); err != nil {
			t.Fatal(err)
		}
		return res.StatusCode, value
	}
	status, response := upload("op_encrypted_invalid", []byte("opaque bytes without manifest"))
	expectCode(t, status, response, 400, "INVALID_BACKUP")
	status, response = upload("op_encrypted_valid", []byte(`{"schemaVersion":1,"encrypted":true,"algorithm":"AES-256-GCM","nonce":"AAAAAAAAAAAAAAAA","ciphertext":"AAAAAAAAAAAAAAAAAAAAAA=="}`))
	if status != 201 {
		t.Fatalf("encrypted backup: %d %v", status, response)
	}
	status, response = c.request("GET", "/api/v1/backup", nil)
	if status != 200 || len(response["data"].([]any)) != 1 {
		t.Fatalf("encrypted backup list: %d %v", status, response)
	}
}

func TestPublishedUpdate(t *testing.T) {
	c, s := setup(t, "invite-123")
	dir := s.Config.DataDir
	asset := filepath.Join(dir, "release.apk")
	content := []byte("release-test")
	if err := os.WriteFile(asset, content, 0600); err != nil {
		t.Fatal(err)
	}
	pub, priv, err := ed25519.GenerateKey(rand.Reader)
	if err != nil {
		t.Fatal(err)
	}
	sum := sha256.Sum256(content)
	sig := ed25519.Sign(priv, maintenance.SignedReleaseMessage(
		"android", "2.0.0", "1.0.0", hex.EncodeToString(sum[:]), int64(len(content))))
	if err := maintenance.PublishUpdate(t.Context(), s.DB, dir, maintenance.Release{
		Platform: "android", Version: "2.0.0", MinVersion: "1.0.0",
		SourceFile: asset, PublicKey: base64.StdEncoding.EncodeToString(pub),
		Signature: base64.StdEncoding.EncodeToString(sig),
	}); err != nil {
		t.Fatal(err)
	}
	status, response := c.request("GET", "/api/v1/updates?platform=android&currentVersion=1.0.0", nil)
	if status != 200 || response["data"].(map[string]any)["upToDate"] != false {
		t.Fatalf("available update: %d %v", status, response)
	}
	assetID := response["data"].(map[string]any)["assetId"].(string)
	res, err := http.Get(c.server.URL + "/api/v1/updates/assets/" + assetID)
	if err != nil {
		t.Fatal(err)
	}
	defer res.Body.Close()
	received, err := io.ReadAll(res.Body)
	if err != nil || res.StatusCode != 200 || !bytes.Equal(received, content) {
		t.Fatalf("asset download: %d %q %v", res.StatusCode, received, err)
	}
	status, response = c.request("GET", "/api/v1/updates?platform=android&currentVersion=2.1.0", nil)
	if status != 200 || response["data"].(map[string]any)["upToDate"] != true {
		t.Fatalf("newer client: %d %v", status, response)
	}
}

func TestPublishedUpdateSelectsRequestedABI(t *testing.T) {
	c, s := setup(t, "invite-123")
	pub, private, err := ed25519.GenerateKey(rand.Reader)
	if err != nil {
		t.Fatal(err)
	}
	publicKey := base64.StdEncoding.EncodeToString(pub)
	for _, item := range []struct {
		abi     string
		content []byte
	}{
		{maintenance.ABIARMv7, []byte("armv7-release")},
		{maintenance.ABIARM64, []byte("arm64-release")},
	} {
		asset := filepath.Join(s.Config.DataDir, item.abi+".apk")
		if err := os.WriteFile(asset, item.content, 0600); err != nil {
			t.Fatal(err)
		}
		sum := sha256.Sum256(item.content)
		sig := ed25519.Sign(private, maintenance.SignedReleaseMessage(
			"android", "3.0.0", "1.0.0", hex.EncodeToString(sum[:]), int64(len(item.content)),
		))
		if err := maintenance.PublishUpdate(t.Context(), s.DB, s.Config.DataDir, maintenance.Release{
			Platform: "android", ABI: item.abi, Version: "3.0.0", MinVersion: "1.0.0",
			SourceFile: asset, PublicKey: publicKey,
			Signature: base64.StdEncoding.EncodeToString(sig),
		}); err != nil {
			t.Fatal(err)
		}
	}
	status, response := c.request("GET", "/api/v1/updates?platform=android&currentVersion=1.0.0&abi=arm64-v8a", nil)
	if status != 200 {
		t.Fatalf("arm64 update: %d %v", status, response)
	}
	data := response["data"].(map[string]any)
	if data["abi"] != maintenance.ABIARM64 {
		t.Fatalf("selected ABI %v", data["abi"])
	}
	status, response = c.request("GET", "/api/v1/updates?platform=android&currentVersion=1.0.0&abi=armeabi-v7a", nil)
	if status != 200 || response["data"].(map[string]any)["abi"] != maintenance.ABIARMv7 {
		t.Fatalf("armv7 update: %d %v", status, response)
	}
	status, response = c.request("GET", "/api/v1/updates?platform=android&currentVersion=1.0.0&abi=x86_64", nil)
	expectCode(t, status, response, 400, "INVALID_ABI")
}

func multipartWriter(t *testing.T, body *bytes.Buffer, fields map[string]string, data []byte) string {
	t.Helper()
	writer := multipart.NewWriter(body)
	for key, value := range fields {
		if err := writer.WriteField(key, value); err != nil {
			t.Fatal(err)
		}
	}
	file, err := writer.CreateFormFile("file", "backup.json")
	if err != nil {
		t.Fatal(err)
	}
	if _, err = file.Write(data); err != nil {
		t.Fatal(err)
	}
	if err = writer.Close(); err != nil {
		t.Fatal(err)
	}
	return writer.FormDataContentType()
}
