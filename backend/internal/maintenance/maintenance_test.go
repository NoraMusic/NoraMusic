package maintenance

import (
	"context"
	"crypto/ed25519"
	"crypto/rand"
	"crypto/sha256"
	"encoding/base64"
	"encoding/hex"
	"os"
	"path/filepath"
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
	release.Version = "1.2.0"
	if err := PublishUpdate(context.Background(), db, dir, release); err == nil {
		t.Fatal("accepted signature for different version")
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
