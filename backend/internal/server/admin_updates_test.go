package server

import (
	"context"
	"crypto/sha256"
	"encoding/base64"
	"encoding/json"
	"fmt"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"strings"
	"testing"

	"github.com/go-chi/chi/v5"
	"github.com/mynora/noramusic/backend/internal/config"
	"github.com/mynora/noramusic/backend/internal/maintenance"
	"github.com/mynora/noramusic/backend/internal/objectstorage"
	"github.com/mynora/noramusic/backend/internal/storage"
)

// 模拟已由外部上传的 APK。任何 PUT 或 DELETE 都会使同步任务失败。
type existingAPKTransport map[string]maintenance.BundleRelease

func (objects existingAPKTransport) RoundTrip(r *http.Request) (*http.Response, error) {
	apk, ok := objects[r.URL.Path]
	if r.Method != http.MethodHead || !ok {
		return nil, fmt.Errorf("unexpected OSS request: %s %s", r.Method, r.URL.Path)
	}
	header := http.Header{}
	header.Set("Content-Length", fmt.Sprint(apk.SizeBytes))
	header.Set("X-Oss-Meta-Sha256", apk.SHA256)
	return &http.Response{StatusCode: 200, Header: header, Body: http.NoBody}, nil
}

func TestAdminUpdateOSSStatus(t *testing.T) {
	dir := t.TempDir()
	db, err := storage.Open(filepath.Join(dir, "test.db"))
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { db.Close() })
	manifest := filepath.Join(dir, "manifest.json")
	s := New(db, config.Config{DataDir: dir, UpdateManifestPath: manifest})
	t.Cleanup(s.CloseRooms)
	exec := func(query string, args ...any) {
		t.Helper()
		if _, err := db.Exec(query, args...); err != nil {
			t.Fatal(err)
		}
	}
	importAPK := func(id, version, abi, hash string, size int64) {
		t.Helper()
		exec(`INSERT INTO update_assets(id,storage_path,sha256,size_bytes,created_at) VALUES(?,?,?,?,1)`,
			id, filepath.Join(dir, "updates", id), hash, size)
		exec(`INSERT INTO update_manifests(id,platform,version,abi,min_supported_version,asset_id,release_notes,signature,published_at)
			VALUES(?,'android',?,?,'0.0.0',?,'','',1)`, id, version, abi, id)
	}
	importAPK("old", "0.1.7", maintenance.ABIARM64, strings.Repeat("a", 64), 100)

	const version = "0.1.49"
	var bundle maintenance.BundleManifest
	remote := existingAPKTransport{}
	for _, abi := range []string{maintenance.ABIARM64, maintenance.ABIARMv7} {
		content := []byte("release " + abi)
		apk := maintenance.BundleRelease{
			Version: version, ABI: abi, Asset: abi + ".apk", MinVersion: "0.0.0",
			SHA256: fmt.Sprintf("%x", sha256.Sum256(content)), SizeBytes: int64(len(content)),
			Signature: base64.StdEncoding.EncodeToString(make([]byte, 64)),
		}
		if err := os.WriteFile(filepath.Join(dir, apk.Asset), content, 0600); err != nil {
			t.Fatal(err)
		}
		bundle.Releases = append(bundle.Releases, apk)
		remote["/dist/apk/"+version+"/"+apk.Asset] = apk
	}
	raw, err := json.Marshal(bundle)
	if err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(manifest, raw, 0600); err != nil {
		t.Fatal(err)
	}
	arm64, armv7 := bundle.Releases[0], bundle.Releases[1]

	type row struct {
		ID, Version, ABI, SHA256, Status string
		ManifestID                       string `json:"manifest_id"`
		OSSStatus                        string `json:"oss_status"`
		Source                           string `json:"release_source"`
	}
	list := func() []row {
		t.Helper()
		rec := httptest.NewRecorder()
		if err := s.adminListUpdates(rec, httptest.NewRequest(http.MethodGet, "/admin/v1/updates", nil)); err != nil {
			t.Fatal(err)
		}
		var response struct{ Data struct{ Items []row } }
		if err := json.Unmarshal(rec.Body.Bytes(), &response); err != nil {
			t.Fatal(err)
		}
		return response.Data.Items
	}
	rows := list()
	if len(rows) != 3 || rows[0].Version != version || rows[1].Version != version || rows[2].Version != "0.1.7" {
		t.Fatalf("missing image releases when only 0.1.7 was imported: %+v", rows)
	}

	// 同版本同 ABI 已导入过另一份等长文件。另一架构则完全相同，可复用发布 ID。
	importAPK("stale", version, arm64.ABI, strings.Repeat("b", 64), arm64.SizeBytes)
	importAPK("imported", version, armv7.ABI, armv7.SHA256, armv7.SizeBytes)
	if err := s.recordObjectSync(t.Context(), "apk", "apk/"+version+"/"+arm64.Asset,
		strings.Repeat("b", 64), arm64.SizeBytes, "ok", ""); err != nil {
		t.Fatal(err)
	}
	rows = list()
	if len(rows) != 3 || rows[0].SHA256 != arm64.SHA256 || rows[0].Source != "bundle" ||
		rows[0].ManifestID != "" || rows[0].OSSStatus != "unverified" || rows[1].ID != "imported" ||
		rows[1].OSSStatus != "unverified" || rows[2].Source != "database" || rows[2].Version != "0.1.7" {
		t.Fatalf("unexpected release catalog before sync: %+v", rows)
	}

	s.objectStore, err = objectstorage.New(objectstorage.Config{
		Provider: "aliyun", Endpoint: "https://oss-cn-hangzhou.aliyuncs.com", Bucket: "test",
		AccessKey: "test", SecretKey: "test", Prefix: "dist",
	}, &http.Client{Transport: remote})
	if err != nil {
		t.Fatal(err)
	}
	s.SyncObjectStorageOnStart()
	s.syncWG.Wait()
	rows = list()
	if rows[0].OSSStatus != "ok" || rows[1].OSSStatus != "ok" || rows[2].OSSStatus != "unverified" {
		t.Fatalf("incorrect OSS status after startup reconciliation: %+v", rows)
	}

	// 使用管理页实际发送的 version 和 abi，验证镜像独有的资源可按行重新核验。
	router := chi.NewRouter()
	router.Post("/updates/{id}/oss-sync", wrap(func(w http.ResponseWriter, r *http.Request) error {
		return s.adminSyncResource(w, r, "apk")
	}))
	req := httptest.NewRequest(http.MethodPost, "/updates/"+rows[0].ID+"/oss-sync",
		strings.NewReader(fmt.Sprintf(`{"version":%q,"abi":%q}`, version, arm64.ABI)))
	rec := httptest.NewRecorder()
	router.ServeHTTP(rec, req.WithContext(context.WithValue(req.Context(), adminContextKey{}, adminIdentity{ID: "test", Role: "admin"})))
	if rec.Code != http.StatusAccepted {
		t.Fatalf("manual sync returned %d: %s", rec.Code, rec.Body)
	}
	s.syncWG.Wait()
	task, err := s.latestObjectTask(t.Context())
	if err != nil || task == nil || task.Target != "apk/"+version+"/"+arm64.Asset || task.Status != "ok" ||
		task.Skipped != 1 || task.Uploaded != 0 || list()[0].OSSStatus != "ok" {
		t.Fatalf("manual sync did not verify existing APK: task=%+v err=%v", task, err)
	}

	conflict := arm64
	conflict.SHA256 = strings.Repeat("c", 64)
	remote["/dist/apk/"+version+"/"+arm64.Asset] = conflict
	if err := s.syncAPKs(t.Context(), s.objectStore); err == nil || !strings.Contains(err.Error(), "remote APK conflict") {
		t.Fatalf("expected checksum conflict, got %v", err)
	}
	rows = list()
	if rows[0].OSSStatus != "error" || rows[1].OSSStatus != "ok" {
		t.Fatalf("incorrect OSS status after checksum conflict: %+v", rows)
	}

	exec(`INSERT INTO withdrawn_updates(manifest_id,created_at) VALUES('old',2)`)
	if err := os.Remove(manifest); err != nil {
		t.Fatal(err)
	}
	rows = list()
	if len(rows) != 3 || rows[0].Source != "database" {
		t.Fatalf("missing database fallback: %+v", rows)
	}
	for _, r := range rows {
		if r.ID == "old" && r.Status != "withdrawn" || r.ID == "stale" && r.OSSStatus == "ok" {
			t.Fatalf("incorrect historical release: %+v", r)
		}
	}
}
