package server

import (
	"context"
	"database/sql"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"net/url"
	"os"
	"path/filepath"
	"testing"
	"time"

	"github.com/mynora/noramusic/backend/internal/config"
	"github.com/mynora/noramusic/backend/internal/storage"
)

func TestAdminUserProfiles(t *testing.T) {
	dir := t.TempDir()
	db, err := storage.Open(filepath.Join(dir, "test.db"))
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	s := New(db, config.Config{
		DataDir: dir, DeployMode: "lan", AllowLANHTTP: true,
		AccessTTL: time.Hour, RefreshTTL: time.Hour,
	})
	defer s.syncCancel()

	exec := func(query string, args ...any) {
		t.Helper()
		if _, err := db.Exec(query, args...); err != nil {
			t.Fatal(err)
		}
	}
	exec(`INSERT INTO users(id,email,password_hash,created_at,updated_at,nickname)
		VALUES ('owner','owner@example.test','unused',1,1,''),
		       ('reader','reader@example.test','unused',2,2,''),
		       ('listener','listener@example.test','unused',3,3,'夜间听众')`)
	exec(`INSERT INTO admin_grants VALUES ('owner','owner'),('reader','reader')`)
	exec(`UPDATE users SET last_login_at=10, avatar_kind='custom', avatar_hash='crop', avatar_mime='image/png',
		avatar_original_hash='original', avatar_original_mime='image/jpeg' WHERE id='listener'`)
	exec(`INSERT INTO sync_devices(user_id,device_id,cursor,client_schema_version,last_seen_at)
		VALUES ('listener','phone',0,1,30)`)
	if err := os.Mkdir(filepath.Join(dir, "avatars"), 0700); err != nil {
		t.Fatal(err)
	}
	for file, content := range map[string]string{"crop.png": "cropped avatar", "original.jpg": "original image"} {
		if err := os.WriteFile(filepath.Join(dir, "avatars", file), []byte(content), 0600); err != nil {
			t.Fatal(err)
		}
	}

	var access string
	ctx := context.Background()
	if err := txDo(ctx, db, func(tx *sql.Tx) error {
		session, err := s.issueSession(ctx, tx, "listener")
		if err == nil {
			access = session["accessToken"].(string)
		}
		return err
	}); err != nil {
		t.Fatal(err)
	}
	exec(`UPDATE sessions SET created_at=20 WHERE user_id='listener'`)

	handler := s.Handler()
	adminCookie := func(id string) *http.Cookie {
		t.Helper()
		w := httptest.NewRecorder()
		if err := s.issueAdmin(w, httptest.NewRequest(http.MethodGet, "/", nil), id, false); err != nil {
			t.Fatal(err)
		}
		return w.Result().Cookies()[0]
	}
	owner := adminCookie("owner")
	reader := adminCookie("reader")
	get := func(path string, cookie *http.Cookie, bearer string, expected int) *httptest.ResponseRecorder {
		t.Helper()
		req := httptest.NewRequest(http.MethodGet, path, nil)
		req.RemoteAddr = "127.0.0.1:12345"
		if cookie != nil {
			req.AddCookie(cookie)
		}
		if bearer != "" {
			req.Header.Set("Authorization", "Bearer "+bearer)
		}
		w := httptest.NewRecorder()
		handler.ServeHTTP(w, req)
		if w.Code != expected {
			t.Fatalf("GET %s: status %d, want %d: %s", path, w.Code, expected, w.Body)
		}
		return w
	}
	type row struct {
		ID           string `json:"id"`
		Nickname     string `json:"nickname"`
		AvatarKind   string `json:"avatar_kind"`
		LastActiveAt *int64 `json:"last_active_at"`
	}
	list := func(path string) []row {
		t.Helper()
		w := get(path, owner, "", http.StatusOK)
		var response struct {
			Data struct {
				Items []row `json:"items"`
			} `json:"data"`
		}
		if err := json.Unmarshal(w.Body.Bytes(), &response); err != nil {
			t.Fatal(err)
		}
		return response.Data.Items
	}

	const users = "/admin/v1/users"
	items := list(users)
	if len(items) != 3 || items[2].ID != "owner" || items[2].LastActiveAt != nil {
		t.Fatalf("expected accounts without client activity to have a null timestamp: %+v", items)
	}
	search := users + "?q=" + url.QueryEscape("夜间")
	items = list(search)
	if len(items) != 1 || items[0].ID != "listener" || items[0].Nickname != "夜间听众" ||
		items[0].AvatarKind != "custom" || items[0].LastActiveAt == nil || *items[0].LastActiveAt != 30 {
		t.Fatalf("expected nickname search to return profile with latest historical sync: %+v", items)
	}

	start := now()
	get("/api/v1/account", nil, access, http.StatusOK)
	items = list(search)
	if len(items) != 1 || items[0].LastActiveAt == nil || *items[0].LastActiveAt < start || *items[0].LastActiveAt > now() {
		t.Fatalf("expected an authenticated client request to update activity: %+v", items)
	}

	avatar := users + "/listener/avatar"
	get(avatar, nil, "", http.StatusUnauthorized)
	get(avatar, reader, "", http.StatusForbidden)
	get(users+"/owner/avatar", owner, "", http.StatusNotFound)
	w := get(avatar, owner, "", http.StatusOK)
	if w.Header().Get("Content-Type") != "image/png" || w.Body.String() != "cropped avatar" {
		t.Fatal("the admin avatar must serve the cropped display image")
	}
}
