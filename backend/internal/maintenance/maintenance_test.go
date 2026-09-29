package maintenance

import (
	"context"
	"crypto/ed25519"
	"crypto/rand"
	"crypto/sha256"
	"encoding/base64"
	"encoding/hex"
	"encoding/json"
	"os"
	"path/filepath"
	"strings"
	"testing"

	"github.com/mynora/noramusic/backend/internal/storage"
)

func TestPublishUpdateRequiresValidSignature(t *testing.T) {
	dir := t.TempDir()
	db, err := storage.Open(filepath.Join(dir, "test.db"))
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	asset := filepath.Join(dir, "test.apk")
	content := []byte("test-release-bytes")
	if err := os.WriteFile(asset, content, 0600); err != nil {
		t.Fatal(err)
	}
	pub, private, err := ed25519.GenerateKey(rand.Reader)
	if err != nil {
		t.Fatal(err)
	}
	hash := sha256.Sum256(content)
	sig := ed25519.Sign(private, SignedReleaseMessage("android", "1.1.0", "1.0.0", hex.EncodeToString(hash[:]), int64(len(content))))
	release := Release{
		Platform: "android", Version: "1.1.0", MinVersion: "1.0.0", SourceFile: asset,
		PublicKey: base64.StdEncoding.EncodeToString(pub), Signature: base64.StdEncoding.EncodeToString(sig),
	}
	if err := PublishUpdate(context.Background(), db, dir, release); err != nil {
		t.Fatal(err)
	}
	var count int
	if err := db.QueryRow(`SELECT COUNT(*) FROM update_manifests`).Scan(&count); err != nil || count != 1 {
		t.Fatalf("published count %d: %v", count, err)
	}
	if err := PublishUpdate(context.Background(), db, dir, release); err != nil {
		t.Fatalf("republishing identical update: %v", err)
	}
	if err := db.QueryRow(`SELECT COUNT(*) FROM update_manifests`).Scan(&count); err != nil || count != 1 {
		t.Fatalf("republished count %d: %v", count, err)
	}
	release.Version = "1.2.0"
	if err := PublishUpdate(context.Background(), db, dir, release); err == nil {
		t.Fatal("accepted signature for different version")
	}
}

func TestPublishBundlePublishesABIsIdempotently(t *testing.T) {
	dir := t.TempDir()
	db, err := storage.Open(filepath.Join(dir, "test.db"))
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	pub, private, err := ed25519.GenerateKey(rand.Reader)
	if err != nil {
		t.Fatal(err)
	}
	publicKey := base64.StdEncoding.EncodeToString(pub)
	privateKey := base64.StdEncoding.EncodeToString(private)
	entries := make([]BundleRelease, 0, 2)
	for _, item := range []struct {
		abi     string
		content []byte
	}{
		{abi: ABIARMv7, content: []byte("armv7")},
		{abi: ABIARM64, content: []byte("arm64")},
	} {
		name := item.abi + ".apk"
		path := filepath.Join(dir, name)
		if err := os.WriteFile(path, item.content, 0600); err != nil {
			t.Fatal(err)
		}
		signed, err := SignAsset(path, "android", "2.0.0", "1.0.0", privateKey)
		if err != nil {
			t.Fatal(err)
		}
		entries = append(entries, BundleRelease{
			ABI: item.abi, Version: "2.0.0", MinVersion: "1.0.0",
			Asset: name, Signature: signed.Signature,
		})
	}
	manifestPath := filepath.Join(dir, "manifest.json")
	raw, err := json.Marshal(BundleManifest{Releases: entries})
	if err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(manifestPath, raw, 0600); err != nil {
		t.Fatal(err)
	}
	if err := PublishBundle(context.Background(), db, dir, manifestPath, publicKey); err != nil {
		t.Fatal(err)
	}
	if err := PublishBundle(context.Background(), db, dir, manifestPath, publicKey); err != nil {
		t.Fatal(err)
	}
	var count int
	if err := db.QueryRow(`SELECT COUNT(*) FROM update_manifests`).Scan(&count); err != nil || count != 2 {
		t.Fatalf("published ABI count %d: %v", count, err)
	}
}

func TestPublishBundlePreflight(t *testing.T) {
	public, private, err := ed25519.GenerateKey(rand.Reader)
	if err != nil {
		t.Fatal(err)
	}
	otherPublic, _, err := ed25519.GenerateKey(rand.Reader)
	if err != nil {
		t.Fatal(err)
	}
	publicKey := base64.StdEncoding.EncodeToString(public)
	privateKey := base64.StdEncoding.EncodeToString(private)

	for _, tc := range []struct {
		name      string
		notes     string
		key       string
		tamper    bool
		wantError string
	}{
		{name: "valid", key: publicKey},
		{name: "notes at byte limit", key: publicKey, notes: strings.Repeat("a", 8192)},
		{name: "UTF-8 notes at byte limit", key: publicKey, notes: strings.Repeat("\u4e2d", 2730) + "ab"},
		{name: "wrong public key", key: base64.StdEncoding.EncodeToString(otherPublic), wantError: "update signature verification failed"},
		{name: "invalid public key", key: "invalid", wantError: "invalid Ed25519 public key"},
		{name: "changed APK", key: publicKey, tamper: true, wantError: "update signature verification failed"},
		{name: "notes over byte limit", key: publicKey, notes: strings.Repeat("a", 8193), wantError: "invalid update metadata"},
		{name: "multiline notes over byte limit", key: publicKey, notes: strings.Repeat("a", 5000) + "\n" + strings.Repeat("b", 5000), wantError: "invalid update metadata"},
		{name: "UTF-8 notes over byte limit", key: publicKey, notes: strings.Repeat("\u4e2d", 2731), wantError: "invalid update metadata"},
	} {
		t.Run(tc.name, func(t *testing.T) {
			dir := t.TempDir()
			asset := filepath.Join(dir, "arm64-v8a.apk")
			if err := os.WriteFile(asset, []byte("test-release-bytes"), 0600); err != nil {
				t.Fatal(err)
			}
			signed, err := SignAsset(asset, "android", "2.0.0", "1.0.0", privateKey)
			if err != nil {
				t.Fatal(err)
			}
			if tc.tamper {
				if err := os.WriteFile(asset, []byte("changed-release-bytes"), 0600); err != nil {
					t.Fatal(err)
				}
			}
			raw, err := json.Marshal(BundleManifest{Releases: []BundleRelease{{
				ABI: ABIARM64, Version: "2.0.0", MinVersion: "1.0.0",
				Asset: filepath.Base(asset), Notes: tc.notes, Signature: signed.Signature,
			}}})
			if err != nil {
				t.Fatal(err)
			}
			manifest := filepath.Join(dir, "manifest.json")
			if err := os.WriteFile(manifest, raw, 0600); err != nil {
				t.Fatal(err)
			}
			db, err := storage.Open(filepath.Join(dir, "test.db"))
			if err != nil {
				t.Fatal(err)
			}
			defer db.Close()
			err = PublishBundle(context.Background(), db, dir, manifest, tc.key)
			if tc.wantError == "" {
				if err != nil {
					t.Fatal(err)
				}
			} else if err == nil || !strings.Contains(err.Error(), tc.wantError) {
				t.Fatalf("expected error containing %q, got %v", tc.wantError, err)
			}
			wantCount := 1
			if tc.wantError != "" {
				wantCount = 0
			}
			var count int
			if err := db.QueryRow("SELECT COUNT(*) FROM update_manifests").Scan(&count); err != nil || count != wantCount {
				t.Fatalf("published count %d, want %d: %v", count, wantCount, err)
			}
		})
	}
}

func TestInitAdmin(t *testing.T) {
	dir := t.TempDir()
	db, err := storage.Open(filepath.Join(dir, "test.db"))
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	if err := InitAdmin(context.Background(), db, "admin@example.com", "a-long-private-password"); err != nil {
		t.Fatal(err)
	}
	var role string
	if err := db.QueryRow(`SELECT role FROM users WHERE email=?`, "admin@example.com").Scan(&role); err != nil || role != "admin" {
		t.Fatalf("role %q: %v", role, err)
	}
	if err := InitAdmin(context.Background(), db, "admin@example.com", "a-long-private-password"); err != nil {
		t.Fatal(err)
	}
}
