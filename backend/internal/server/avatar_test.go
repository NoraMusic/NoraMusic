package server

import (
	"bytes"
	"crypto/sha256"
	"encoding/json"
	"mime/multipart"
	"net/http"
	"net/http/httptest"
	"net/url"
	"path/filepath"
	"testing"
	"time"

	"github.com/mynora/noramusic/backend/internal/config"
	"github.com/mynora/noramusic/backend/internal/storage"
)

func newTestAvatarServer(t *testing.T) (*Server, http.Handler, string) {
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
	_, handler, token := newTestAvatarServer(t)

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

func TestAccountAvatarValidation(t *testing.T) {
	_, handler, token := newTestAvatarServer(t)

	// Invalid preset ID.
	req := httptest.NewRequest(http.MethodPut, "/api/v1/account/avatar", bytes.NewBufferString(`{"kind":"preset","presetId":"../bad"}`))
	req.Header.Set("Content-Type", "application/json")
	req.Header.Set("Authorization", "Bearer "+token)
	rec := httptest.NewRecorder()
	handler.ServeHTTP(rec, req)
	if rec.Code != http.StatusBadRequest {
		t.Fatalf("expected 400 for invalid preset, got %d body=%s", rec.Code, rec.Body.String())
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
