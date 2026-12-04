package server

import (
	"bytes"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"mime/multipart"
	"net/http"
	"net/http/httptest"
	"net/url"
	"path/filepath"
	"strconv"
	"testing"
	"time"

	"github.com/mynora/noramusic/backend/internal/config"
	"github.com/mynora/noramusic/backend/internal/storage"
)

func newTestAccountServer(t *testing.T) (*Server, http.Handler, string) {
	t.Helper()
	dir := t.TempDir()
	db, err := storage.Open(filepath.Join(dir, "test.db"))
	if err != nil {
		t.Fatalf("open db: %v", err)
	}
	t.Cleanup(func() { _ = db.Close() })
	baseURL, _ := url.Parse("https://nora.example.com/")
	cfg := config.Config{
		DataDir:        dir,
		PublicBaseURL:  baseURL,
		InviteDigest:   sha256.Sum256([]byte("invite-123456")),
		RegistrationOn: true,
		AccessTTL:      15 * time.Minute,
		RefreshTTL:     24 * time.Hour,
		DeployMode:     "public",
	}
	srv := New(db, cfg)
	t.Cleanup(srv.syncCancel)
	handler := srv.Handler()

	// Register a test user and return access token.
	regBody := `{"email":"tester@example.com","password":"password-123456","inviteCode":"invite-123456"}`
	req := httptest.NewRequest(http.MethodPost, "/api/v1/auth/register", bytes.NewBufferString(regBody))
	req.Header.Set("Content-Type", "application/json")
	rec := httptest.NewRecorder()
	handler.ServeHTTP(rec, req)
	if rec.Code != http.StatusCreated {
		t.Fatalf("register status=%d body=%s", rec.Code, rec.Body.String())
	}
	var regResp struct {
		Data struct {
			Session struct {
				AccessToken string `json:"accessToken"`
			} `json:"session"`
		} `json:"data"`
	}
	if err := json.Unmarshal(rec.Body.Bytes(), &regResp); err != nil {
		t.Fatalf("decode register response: %v", err)
	}
	return srv, handler, regResp.Data.Session.AccessToken
}

func TestAccountAvatarPresetAndCustomSync(t *testing.T) {
	_, handler, token := newTestAccountServer(t)

	// 1. Set built-in preset avatar.
	req := httptest.NewRequest(http.MethodPut, "/api/v1/account/avatar", bytes.NewBufferString(`{"kind":"preset","presetId":"vinyl_rose"}`))
	req.Header.Set("Content-Type", "application/json")
	req.Header.Set("Authorization", "Bearer "+token)
	rec := httptest.NewRecorder()
	handler.ServeHTTP(rec, req)
	if rec.Code != http.StatusOK {
		t.Fatalf("put preset status=%d body=%s", rec.Code, rec.Body.String())
	}

	// Verify GET /api/v1/account reflects preset.
	req = httptest.NewRequest(http.MethodGet, "/api/v1/account", nil)
	req.Header.Set("Authorization", "Bearer "+token)
	rec = httptest.NewRecorder()
	handler.ServeHTTP(rec, req)
	if rec.Code != http.StatusOK {
		t.Fatalf("get account status=%d body=%s", rec.Code, rec.Body.String())
	}
	var acctResp struct {
		Data struct {
			Avatar struct {
				Kind     string `json:"kind"`
				PresetID string `json:"presetId"`
				Hash     string `json:"hash"`
			} `json:"avatar"`
		} `json:"data"`
	}
	if err := json.Unmarshal(rec.Body.Bytes(), &acctResp); err != nil {
		t.Fatalf("decode account: %v", err)
	}
	if acctResp.Data.Avatar.Kind != "preset" || acctResp.Data.Avatar.PresetID != "vinyl_rose" {
		t.Fatalf("unexpected preset avatar: %+v", acctResp.Data.Avatar)
	}

	// 2. Upload custom PNG avatar.
	pngBytes := []byte{
		0x89, 'P', 'N', 'G', '\r', '\n', 0x1a, '\n',
		0x00, 0x00, 0x00, 0x0d, 'I', 'H', 'D', 'R',
	}
	var buf bytes.Buffer
	mw := multipart.NewWriter(&buf)
	part, err := mw.CreateFormFile("file", "avatar.png")
	if err != nil {
		t.Fatal(err)
	}
	_, _ = part.Write(pngBytes)
	_ = mw.Close()

	req = httptest.NewRequest(http.MethodPut, "/api/v1/account/avatar", &buf)
	req.Header.Set("Content-Type", mw.FormDataContentType())
	req.Header.Set("Authorization", "Bearer "+token)
	rec = httptest.NewRecorder()
	handler.ServeHTTP(rec, req)
	if rec.Code != http.StatusOK {
		t.Fatalf("upload avatar status=%d body=%s", rec.Code, rec.Body.String())
	}
	var upResp struct {
		Data struct {
			Avatar struct {
				Kind string `json:"kind"`
				Hash string `json:"hash"`
				Mime string `json:"mime"`
			} `json:"avatar"`
		} `json:"data"`
	}
	if err := json.Unmarshal(rec.Body.Bytes(), &upResp); err != nil {
		t.Fatalf("decode upload: %v", err)
	}
	if upResp.Data.Avatar.Kind != "custom" || upResp.Data.Avatar.Hash == "" || upResp.Data.Avatar.Mime != "image/png" {
		t.Fatalf("unexpected uploaded avatar: %+v", upResp.Data.Avatar)
	}

	// 3. Download custom avatar on another device (simulated by fresh login).
	loginReq := httptest.NewRequest(http.MethodPost, "/api/v1/auth/login", bytes.NewBufferString(`{"email":"tester@example.com","password":"password-123456"}`))
	loginReq.Header.Set("Content-Type", "application/json")
	loginRec := httptest.NewRecorder()
	handler.ServeHTTP(loginRec, loginReq)
	if loginRec.Code != http.StatusOK {
		t.Fatalf("login status=%d body=%s", loginRec.Code, loginRec.Body.String())
	}
	var loginResp struct {
		Data struct {
			Account struct {
				Avatar struct {
					Kind string `json:"kind"`
					Hash string `json:"hash"`
				} `json:"avatar"`
			} `json:"account"`
			Session struct {
				AccessToken string `json:"accessToken"`
			} `json:"session"`
		} `json:"data"`
	}
	if err := json.Unmarshal(loginRec.Body.Bytes(), &loginResp); err != nil {
		t.Fatalf("decode login: %v", err)
	}
	if loginResp.Data.Account.Avatar.Kind != "custom" || loginResp.Data.Account.Avatar.Hash != upResp.Data.Avatar.Hash {
		t.Fatalf("login did not sync avatar metadata: %+v", loginResp.Data.Account.Avatar)
	}

	// Download bytes with new device token.
	dlReq := httptest.NewRequest(http.MethodGet, "/api/v1/account/avatar", nil)
	dlReq.Header.Set("Authorization", "Bearer "+loginResp.Data.Session.AccessToken)
	dlRec := httptest.NewRecorder()
	handler.ServeHTTP(dlRec, dlReq)
	if dlRec.Code != http.StatusOK {
		t.Fatalf("download avatar status=%d body=%s", dlRec.Code, dlRec.Body.String())
	}
	if !bytes.Equal(dlRec.Body.Bytes(), pngBytes) {
		t.Fatalf("downloaded avatar bytes mismatch")
	}
	etag := dlRec.Header().Get("ETag")
	if etag == "" {
		t.Fatalf("expected ETag header")
	}

	// Conditional GET returns 304.
	condReq := httptest.NewRequest(http.MethodGet, "/api/v1/account/avatar", nil)
	condReq.Header.Set("Authorization", "Bearer "+loginResp.Data.Session.AccessToken)
	condReq.Header.Set("If-None-Match", etag)
	condRec := httptest.NewRecorder()
	handler.ServeHTTP(condRec, condReq)
	if condRec.Code != http.StatusNotModified {
		t.Fatalf("expected 304 Not Modified, got %d", condRec.Code)
	}
}

func TestAccountAvatarKeepsLatestModification(t *testing.T) {
	_, handler, token := newTestAccountServer(t)
	put := func(req *http.Request, updatedAt int64) userAvatar {
		t.Helper()
		req.Header.Set("Authorization", "Bearer "+token)
		if updatedAt > 0 {
			req.Header.Set(avatarUpdatedAtHeader, strconv.FormatInt(updatedAt, 10))
		}
		rec := httptest.NewRecorder()
		handler.ServeHTTP(rec, req)
		if rec.Code != http.StatusOK {
			t.Fatalf("PUT status=%d body=%s", rec.Code, rec.Body.String())
		}
		var response struct {
			Data struct {
				Avatar  userAvatar
				Account struct{ Avatar userAvatar }
			} `json:"data"`
		}
		if err := json.Unmarshal(rec.Body.Bytes(), &response); err != nil {
			t.Fatal(err)
		}
		if response.Data.Avatar != response.Data.Account.Avatar {
			t.Fatalf("PUT response has inconsistent avatar metadata: %+v", response.Data)
		}
		return response.Data.Avatar
	}
	jsonRequest := func(body string) *http.Request {
		req := httptest.NewRequest(http.MethodPut, "/api/v1/account/avatar", bytes.NewBufferString(body))
		req.Header.Set("Content-Type", "application/json")
		return req
	}
	png := []byte{0x89, 'P', 'N', 'G', '\r', '\n', 0x1a, '\n'}
	pngRequest := func() *http.Request {
		t.Helper()
		var buf bytes.Buffer
		mw := multipart.NewWriter(&buf)
		file, err := mw.CreateFormFile("file", "avatar.png")
		if err != nil {
			t.Fatal(err)
		}
		if _, err := file.Write(png); err != nil {
			t.Fatal(err)
		}
		if err := mw.Close(); err != nil {
			t.Fatal(err)
		}
		req := httptest.NewRequest(http.MethodPut, "/api/v1/account/avatar", &buf)
		req.Header.Set("Content-Type", mw.FormDataContentType())
		return req
	}

	const moon = `{"kind":"preset","presetId":"moon_indigo"}`
	const rose = `{"kind":"preset","presetId":"vinyl_rose"}`
	const clear = `{"kind":"none"}`
	updatedAt := now() - time.Minute.Milliseconds()
	preset := userAvatar{Kind: "preset", PresetID: "moon_indigo", UpdatedAt: updatedAt}
	if got := put(jsonRequest(moon), updatedAt); got != preset {
		t.Fatalf("first version = %+v, want %+v", got, preset)
	}
	if got := put(jsonRequest(rose), updatedAt); got != preset {
		t.Fatalf("same timestamp replaced the stored version: %+v", got)
	}
	if got := put(pngRequest(), updatedAt-1); got != preset {
		t.Fatalf("older photo replaced the newer preset: %+v", got)
	}
	sum := sha256.Sum256(png)
	custom := userAvatar{
		Kind: "custom", Hash: hex.EncodeToString(sum[:]), Mime: "image/png", UpdatedAt: updatedAt + 1,
	}
	if got := put(pngRequest(), custom.UpdatedAt); got != custom {
		t.Fatalf("newer photo = %+v, want %+v", got, custom)
	}
	if got := put(jsonRequest(rose), updatedAt); got != custom {
		t.Fatalf("older preset replaced the newer photo: %+v", got)
	}
	cleared := userAvatar{Kind: "none", UpdatedAt: updatedAt + 2}
	if got := put(jsonRequest(clear), cleared.UpdatedAt); got != cleared {
		t.Fatalf("newer clear = %+v, want %+v", got, cleared)
	}
	if got := put(pngRequest(), custom.UpdatedAt); got != cleared {
		t.Fatalf("retry restored a cleared avatar: %+v", got)
	}
	if got := put(jsonRequest(rose), 0); got.PresetID != "vinyl_rose" || got.UpdatedAt <= cleared.UpdatedAt {
		t.Fatalf("legacy update did not receive a newer timestamp: %+v", got)
	}
}

func TestAccountAvatarValidation(t *testing.T) {
	_, handler, token := newTestAccountServer(t)

	// Invalid preset ID.
	req := httptest.NewRequest(http.MethodPut, "/api/v1/account/avatar", bytes.NewBufferString(`{"kind":"preset","presetId":"../bad"}`))
	req.Header.Set("Content-Type", "application/json")
	req.Header.Set("Authorization", "Bearer "+token)
	rec := httptest.NewRecorder()
	handler.ServeHTTP(rec, req)
	if rec.Code != http.StatusBadRequest {
		t.Fatalf("expected 400 for invalid preset, got %d body=%s", rec.Code, rec.Body.String())
	}

	req = httptest.NewRequest(http.MethodPut, "/api/v1/account/avatar", bytes.NewBufferString(`{"kind":"preset","presetId":"vinyl_rose"}`))
	req.Header.Set("Content-Type", "application/json")
	req.Header.Set("Authorization", "Bearer "+token)
	req.Header.Set(avatarUpdatedAtHeader, strconv.FormatInt(now()+time.Hour.Milliseconds(), 10))
	rec = httptest.NewRecorder()
	handler.ServeHTTP(rec, req)
	if rec.Code != http.StatusBadRequest || !bytes.Contains(rec.Body.Bytes(), []byte("INVALID_AVATAR_UPDATED_AT")) {
		t.Fatalf("future timestamp status=%d body=%s", rec.Code, rec.Body.String())
	}

	// Invalid file content (not an image).
	var buf bytes.Buffer
	mw := multipart.NewWriter(&buf)
	part, _ := mw.CreateFormFile("file", "evil.png")
	_, _ = part.Write([]byte("not a real image"))
	_ = mw.Close()
	req = httptest.NewRequest(http.MethodPut, "/api/v1/account/avatar", &buf)
	req.Header.Set("Content-Type", mw.FormDataContentType())
	req.Header.Set("Authorization", "Bearer "+token)
	rec = httptest.NewRecorder()
	handler.ServeHTTP(rec, req)
	if rec.Code != http.StatusBadRequest {
		t.Fatalf("expected 400 for invalid file, got %d body=%s", rec.Code, rec.Body.String())
	}
}
