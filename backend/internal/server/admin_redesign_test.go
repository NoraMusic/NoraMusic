package server

import (
	"archive/zip"
	"bytes"
	"context"
	"crypto/hmac"
	"crypto/sha1"
	"encoding/base32"
	"encoding/binary"
	"encoding/json"
	"fmt"
	"github.com/mynora/noramusic/backend/internal/maintenance"
	"io"
	"mime/multipart"
	"net/http"
	"net/http/cookiejar"
	"net/http/httptest"
	"net/url"
	"strings"
	"testing"
	"time"
)

const adminTestPassword = "management-test-passphrase"

type adminTestClient struct {
	t      *testing.T
	server *httptest.Server
	client *http.Client
	csrf   string
}

func adminFixture(t *testing.T, public bool) (*adminTestClient, *Server) {
	_, s := setup(t, "")
	s.Config.DeployMode = "lan"
	s.Config.AllowLANHTTP = true
	if public {
		s.Config.DeployMode = "public"
		s.Config.AllowLANHTTP = false
	}
	if e := maintenance.InitAdmin(context.Background(), s.DB, "owner@example.invalid", adminTestPassword); e != nil {
		t.Fatal(e)
	}
	var ts *httptest.Server
	if public {
		ts = httptest.NewTLSServer(s.Handler())
	} else {
		ts = httptest.NewServer(s.Handler())
	}
	t.Cleanup(ts.Close)
	s.Config.PublicBaseURL, _ = url.Parse(ts.URL + "/")
	client := ts.Client()
	client.Jar, _ = cookiejar.New(nil)
	return &adminTestClient{t: t, server: ts, client: client}, s
}
func (c *adminTestClient) request(method, path string, body any) (int, map[string]any) {
	c.t.Helper()
	var reader io.Reader
	if body != nil {
		raw, _ := json.Marshal(body)
		reader = bytes.NewReader(raw)
	}
	req, _ := http.NewRequest(method, c.server.URL+path, reader)
	req.Header.Set("Origin", c.server.URL)
	req.Header.Set("Content-Type", "application/json")
	req.Header.Set("X-CSRF-Token", c.csrf)
	res, e := c.client.Do(req)
	if e != nil {
		c.t.Fatal(e)
	}
	defer res.Body.Close()
	var out map[string]any
	if e = json.NewDecoder(res.Body).Decode(&out); e != nil {
		c.t.Fatal(e)
	}
	return res.StatusCode, out
}
func (c *adminTestClient) login() map[string]any {
	c.t.Helper()
	status, out := c.request("POST", "/admin/v1/auth/login", map[string]string{"email": "owner@example.invalid", "password": adminTestPassword})
	if status != 200 {
		c.t.Fatalf("login %d %v", status, out)
	}
	return out["data"].(map[string]any)
}
func (c *adminTestClient) session() {
	c.t.Helper()
	status, out := c.request("GET", "/admin/v1/auth/session", nil)
	if status != 200 {
		c.t.Fatalf("session %d %v", status, out)
	}
	c.csrf = out["data"].(map[string]any)["csrfToken"].(string)
}
func themeArchive(t *testing.T, extra map[string]string, omit string) []byte {
	t.Helper()
	files := map[string]string{"manifest.json": `{"schemaVersion":2,"id":"my-theme","version":"1.0.0","name":"My theme","description":"Uploaded by a user","author":{"name":"User"},"tags":[]}`, "theme.json": `{"id":"my-theme","name":"My theme","colors":{"canvas":"#F2F4F0","accent":"#287653","textPrimary":"#222222"}}`}
	for name, value := range extra {
		files[name] = value
	}
	delete(files, omit)
	var b bytes.Buffer
	z := zip.NewWriter(&b)
	for name, value := range files {
		f, e := z.Create(name)
		if e != nil {
			t.Fatal(e)
		}
		f.Write([]byte(value))
	}
	z.Close()
	return b.Bytes()
}
func (c *adminTestClient) upload(raw []byte) (int, map[string]any) {
	var b bytes.Buffer
	m := multipart.NewWriter(&b)
	f, _ := m.CreateFormFile("file", "custom.noratheme")
	f.Write(raw)
	m.Close()
	req, _ := http.NewRequest("POST", c.server.URL+"/admin/v1/themes/uploads", &b)
	req.Header.Set("Content-Type", m.FormDataContentType())
	req.Header.Set("Origin", c.server.URL)
	req.Header.Set("X-CSRF-Token", c.csrf)
	res, e := c.client.Do(req)
	if e != nil {
		c.t.Fatal(e)
	}
	defer res.Body.Close()
	var out map[string]any
	json.NewDecoder(res.Body).Decode(&out)
	return res.StatusCode, out
}
func TestAdminThemeLifecycle(t *testing.T) {
	c, s := adminFixture(t, false)
	c.login()
	c.session()
	status, out := c.request("GET", "/api/v1/themes", nil)
	if status != 200 || len(out["data"].(map[string]any)["items"].([]any)) != 0 {
		t.Fatal(status, out)
	}
	status, out = c.upload(themeArchive(t, nil, ""))
	if status != 201 {
		t.Fatal(status, out)
	}
	theme := out["data"].(map[string]any)
	tid := theme["id"].(string)
	hash := theme["sha256"].(string)
	status, out = c.request("GET", "/api/v1/themes/"+tid, nil)
	expectCode(t, status, out, 404, "THEME_NOT_FOUND")
	status, out = c.upload(themeArchive(t, nil, ""))
	expectCode(t, status, out, 409, "THEME_VERSION_EXISTS")
	status, out = c.request("POST", "/admin/v1/themes/"+tid+"/publish", map[string]string{"version": "1.0.0"})
	if status != 200 {
		t.Fatal(status, out)
	}
	status, out = c.request("GET", "/api/v1/themes/"+tid, nil)
	if status != 200 || out["data"].(map[string]any)["sha256"] != hash {
		t.Fatal(status, out)
	}
	lease := map[string]string{"id": tid, "version": "1.0.0", "sha256": hash}
	status, out = c.request("POST", "/api/v1/themes/validate-installed", lease)
	if status != 200 {
		t.Fatal(status, out)
	}
	// Permission is read from grants on every request, not retained in cookies.
	_, e := s.DB.Exec(`UPDATE admin_grants SET role='reader'`)
	if e != nil {
		t.Fatal(e)
	}
	status, out = c.request("POST", "/admin/v1/themes/"+tid+"/withdraw", map[string]string{"version": "1.0.0"})
	expectCode(t, status, out, 403, "ADMIN_PERMISSION_DENIED")
	s.DB.Exec(`UPDATE admin_grants SET role='owner'`)
	status, out = c.request("POST", "/admin/v1/themes/"+tid+"/withdraw", map[string]string{"version": "1.0.0"})
	if status != 200 {
		t.Fatal(status, out)
	}
	status, out = c.request("POST", "/api/v1/themes/validate-installed", lease)
	expectCode(t, status, out, 410, "THEME_UNAVAILABLE")
	res, e := c.client.Get(c.server.URL + "/api/v1/themes/" + tid + "/versions/1.0.0/download")
	if e != nil {
		t.Fatal(e)
	}
	defer res.Body.Close()
	if res.StatusCode != 404 {
		t.Fatal(res.StatusCode)
	}
	// The catalog list is one row per theme, even when a theme has multiple
	// uploaded versions. Deleting the catalog removes all of its versions.
	status, out = c.upload(themeArchive(t, map[string]string{
		"manifest.json": `{"schemaVersion":2,"id":"my-theme","version":"1.1.0","name":"My theme","description":"Uploaded by a user","author":{"name":"User"},"tags":[]}`,
	}, ""))
	if status != 201 {
		t.Fatal(status, out)
	}
	status, out = c.request("GET", "/admin/v1/themes", nil)
	if status != 200 {
		t.Fatal(status, out)
	}
	items := out["data"].(map[string]any)["items"].([]any)
	if len(items) != 1 {
		t.Fatalf("grouped themes: %v", items)
	}
	row := items[0].(map[string]any)
	if row["version_count"] != float64(2) || row["latest_version"] != "1.1.0" {
		t.Fatalf("grouped theme row: %v", row)
	}
	status, out = c.request("DELETE", "/admin/v1/themes/"+tid, nil)
	if status != 200 {
		t.Fatal(status, out)
	}
	status, out = c.request("GET", "/admin/v1/themes", nil)
	if status != 200 || len(out["data"].(map[string]any)["items"].([]any)) != 0 {
		t.Fatalf("deleted theme remains: %d %v", status, out)
	}
	var n int
	s.DB.QueryRow(`SELECT count(*) FROM management_audit`).Scan(&n)
	if n != 5 {
		t.Fatalf("audit %d", n)
	}
}

func TestAdminUpdateListShowsPublishedBundle(t *testing.T) {
	c, s := adminFixture(t, false)
	c.login()
	c.session()
	publishSiteRelease(t, s, "2.0.0", map[string][]byte{
		"arm64-v8a":   []byte("arm64-release"),
		"armeabi-v7a": []byte("armv7-release"),
	})
	status, out := c.request("GET", "/admin/v1/updates", nil)
	if status != 200 {
		t.Fatal(status, out)
	}
	items := out["data"].(map[string]any)["items"].([]any)
	if len(items) != 2 {
		t.Fatalf("published update rows: %v", items)
	}
	for _, raw := range items {
		row := raw.(map[string]any)
		if row["version"] != "2.0.0" || row["status"] != "published" {
			t.Fatalf("published update row: %v", row)
		}
	}
}

func TestAdminSecurityAndPolicy(t *testing.T) {
	c, s := adminFixture(t, false)
	c.login()
	c.session()
	csrf := c.csrf
	c.csrf = "wrong"
	status, out := c.request("POST", "/admin/v1/auth/logout", nil)
	expectCode(t, status, out, 403, "CSRF_REQUIRED")
	c.csrf = csrf
	req, _ := http.NewRequest("POST", c.server.URL+"/admin/v1/auth/login", strings.NewReader(`{}`))
	req.Header.Set("Origin", "https://evil.invalid")
	res, e := c.client.Do(req)
	if e != nil {
		t.Fatal(e)
	}
	res.Body.Close()
	if res.StatusCode != 403 {
		t.Fatal(res.StatusCode)
	}
	// Spoofed source headers cannot bypass the whitelist without a trusted proxy.
	req, _ = http.NewRequest("GET", c.server.URL+"/admin/v1/dashboard", nil)
	req.Header.Set("X-Real-IP", "127.0.0.1")
	s.Config.AdminCIDRs = nil
	s.Config.AllowLANHTTP = false
	res, e = c.client.Do(req)
	if e != nil {
		t.Fatal(e)
	}
	res.Body.Close()
	if res.StatusCode != 403 {
		t.Fatal(res.StatusCode)
	}
	s.Config.AllowLANHTTP = true
	p, _ := s.securityPolicy()
	p.ThemeAccess = "login"
	p.OfflinePolicy = "strict"
	status, out = c.request("PUT", "/admin/v1/settings", map[string]any{"policy": p, "password": adminTestPassword})
	if status != 200 {
		t.Fatal(status, out)
	}
	status, out = c.request("PUT", "/admin/v1/settings", map[string]any{"policy": p, "password": adminTestPassword})
	expectCode(t, status, out, 409, "POLICY_CONFLICT")
	status, out = c.request("GET", "/api/v1/themes", nil)
	expectCode(t, status, out, 401, "AUTH_EXPIRED")
	var uid string
	s.DB.QueryRow(`SELECT id FROM users WHERE email='owner@example.invalid'`).Scan(&uid)
	status, out = c.request("POST", "/admin/v1/users/"+uid+"/status", map[string]string{"status": "disabled", "password": adminTestPassword})
	expectCode(t, status, out, 409, "CANNOT_DISABLE_SELF")
}
func testTOTP(secret []byte, at int64) string {
	b := make([]byte, 8)
	binary.BigEndian.PutUint64(b, uint64(at/30))
	h := hmac.New(sha1.New, secret)
	h.Write(b)
	sum := h.Sum(nil)
	o := sum[19] & 15
	return fmt.Sprintf("%06d", (binary.BigEndian.Uint32(sum[o:o+4])&0x7fffffff)%1000000)
}
func TestAdminPublicMFA(t *testing.T) {
	c, _ := adminFixture(t, true)
	login := c.login()
	if login["enroll"] != true {
		t.Fatal(login)
	}
	status, out := c.request("GET", "/admin/v1/auth/session", nil)
	expectCode(t, status, out, 401, "ADMIN_LOGIN_REQUIRED")
	secret, e := base32.StdEncoding.WithPadding(base32.NoPadding).DecodeString(login["secret"].(string))
	if e != nil {
		t.Fatal(e)
	}
	verify := map[string]string{"challenge": login["challenge"].(string), "code": testTOTP(secret, time.Now().Unix())}
	status, out = c.request("POST", "/admin/v1/auth/verify-mfa", verify)
	if status != 200 {
		t.Fatal(status, out)
	}
	c.session()
	status, out = c.request("POST", "/admin/v1/auth/verify-mfa", verify)
	expectCode(t, status, out, 401, "INVALID_MFA_CHALLENGE")
	c.request("POST", "/admin/v1/auth/logout", nil)
	again := c.login()
	if again["enroll"] != false {
		t.Fatal(again)
	}
	verify["challenge"] = again["challenge"].(string)
	status, out = c.request("POST", "/admin/v1/auth/verify-mfa", verify)
	expectCode(t, status, out, 401, "INVALID_MFA_CODE")
}

func TestAdminBootstrapRegistrationAndMFAQRCode(t *testing.T) {
	_, s := setup(t, "")
	s.Config.DeployMode = "lan"
	s.Config.AllowLANHTTP = true
	ts := httptest.NewServer(s.Handler())
	t.Cleanup(ts.Close)
	s.Config.PublicBaseURL, _ = url.Parse(ts.URL + "/")
	client := ts.Client()
	client.Jar, _ = cookiejar.New(nil)
	c := &adminTestClient{t: t, server: ts, client: client}

	status, out := c.request("GET", "/admin/v1/auth/bootstrap", nil)
	if status != 200 || out["data"].(map[string]any)["setupRequired"] != true {
		t.Fatalf("bootstrap before registration: %d %v", status, out)
	}
	status, out = c.request("POST", "/admin/v1/auth/register", map[string]any{
		"email": "first-owner@example.invalid", "password": adminTestPassword, "bindMfa": true,
	})
	if status != 201 {
		t.Fatalf("register: %d %v", status, out)
	}
	data := out["data"].(map[string]any)
	if data["registered"] != true || !strings.HasPrefix(data["qrCode"].(string), "data:image/png;base64,") {
		t.Fatalf("missing QR enrollment data: %v", data)
	}
	secret, err := base32.StdEncoding.WithPadding(base32.NoPadding).DecodeString(data["secret"].(string))
	if err != nil {
		t.Fatal(err)
	}
	status, out = c.request("POST", "/admin/v1/auth/verify-mfa", map[string]string{
		"challenge": data["challenge"].(string), "code": testTOTP(secret, time.Now().Unix()),
	})
	if status != 200 {
		t.Fatalf("verify registration MFA: %d %v", status, out)
	}
	c.session()
	status, out = c.request("GET", "/admin/v1/auth/bootstrap", nil)
	if status != 200 || out["data"].(map[string]any)["setupRequired"] != false {
		t.Fatalf("bootstrap after registration: %d %v", status, out)
	}
	status, out = c.request("POST", "/admin/v1/auth/register", map[string]any{
		"email": "second-owner@example.invalid", "password": adminTestPassword, "bindMfa": false,
	})
	expectCode(t, status, out, 409, "ADMIN_ALREADY_INITIALIZED")
}

func TestTOTPStandardVectorAndReplay(t *testing.T) {
	counter, ok := totpCounter([]byte("12345678901234567890"), "287082", 59, -1)
	if !ok || counter != 1 {
		t.Fatal(counter, ok)
	}
	if _, ok = totpCounter([]byte("12345678901234567890"), "287082", 59, 1); ok {
		t.Fatal("replayed counter")
	}
	if _, ok = totpCounter([]byte("12345678901234567890"), "abcdef", 59, -1); ok {
		t.Fatal("non-numeric code")
	}
}
func TestThemeArchiveRejectsUnsafeContent(t *testing.T) {
	cases := []struct {
		name  string
		extra map[string]string
		omit  string
	}{{"traversal", map[string]string{"../escape.png": "x"}, ""}, {"script", map[string]string{"script.lua": "print('x')"}, ""}, {"remote", map[string]string{"theme.json": `{"colors":{"canvas":"#ffffff"},"backgroundImage":"https://evil.invalid/a.png"}`}, ""}, {"nested script", map[string]string{"theme.json": `{"colors":{"canvas":"#ffffff"},"effects":{"script":"evil"}}`}, ""}, {"missing manifest", nil, "manifest.json"}, {"invalid colors", map[string]string{"theme.json": `{"colors":{"canvas":123}}`}, ""}, {"missing asset", map[string]string{"theme.json": `{"colors":{"canvas":"#ffffff"},"assets":{"background":"missing.png"}}`}, ""}}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			if _, e := checkThemePackage(themeArchive(t, tc.extra, tc.omit)); e == nil {
				t.Fatal("accepted unsafe theme")
			}
		})
	}
}
