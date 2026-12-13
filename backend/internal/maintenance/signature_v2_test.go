package maintenance

import (
	"crypto/ed25519"
	"crypto/rand"
	"crypto/sha256"
	"encoding/base64"
	"encoding/hex"
	"os"
	"path/filepath"
	"testing"
)

func TestSignAssetFormatV2(t *testing.T) {
	public, private, err := ed25519.GenerateKey(rand.Reader)
	if err != nil {
		t.Fatal(err)
	}
	body := []byte("fake apk payload")
	path := filepath.Join(t.TempDir(), "nora-music-1.2.3-arm64-v8a.apk")
	if err := os.WriteFile(path, body, 0o600); err != nil {
		t.Fatal(err)
	}
	key := base64.StdEncoding.EncodeToString(private)

	signed, err := SignAssetFormat(path, "android", "1.2.3", "", key, SignatureFormatV2)
	if err != nil {
		t.Fatalf("v2 signing must not require min version: %v", err)
	}
	digest := sha256.Sum256(body)
	if signed.SHA256 != hex.EncodeToString(digest[:]) || signed.SizeBytes != int64(len(body)) {
		t.Fatalf("unexpected digest metadata: %+v", signed)
	}
	sig, err := base64.StdEncoding.DecodeString(signed.Signature)
	if err != nil {
		t.Fatal(err)
	}
	v2 := SignedReleaseMessageV2("android", "1.2.3", signed.SHA256, signed.SizeBytes)
	if !ed25519.Verify(public, v2, sig) {
		t.Fatal("v2 signature does not verify against the v2 message")
	}
	v1 := SignedReleaseMessage("android", "1.2.3", "0.1.0", signed.SHA256, signed.SizeBytes)
	if ed25519.Verify(public, v1, sig) {
		t.Fatal("v2 signature must not be replayable as v1")
	}

	if _, err := SignAssetFormat(path, "android", "1.2.3", "", key, SignatureFormatV1); err == nil {
		t.Fatal("v1 signing must still require a min version")
	}
	if _, err := SignAssetFormat(path, "android", "1.2.3", "", key, "v3"); err == nil {
		t.Fatal("unknown signature format must be rejected")
	}
}
