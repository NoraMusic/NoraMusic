package server

import (
	"bytes"
	"crypto/ed25519"
	"crypto/rand"
	"crypto/sha256"
	"encoding/base64"
	"encoding/hex"
	"io"
	"net/http"
	"os"
	"path/filepath"
	"strings"
	"testing"

	"github.com/mynora/noramusic/backend/internal/maintenance"
)

func publishSiteRelease(t *testing.T, s *Server, version string, abis map[string][]byte) {
	t.Helper()
	pub, priv, err := ed25519.GenerateKey(rand.Reader)
	if err != nil {
		t.Fatal(err)
	}
	publicKey := base64.StdEncoding.EncodeToString(pub)
	for abi, content := range abis {
		asset := filepath.Join(s.Config.DataDir, "site-"+abi+".apk")
		if err := os.WriteFile(asset, content, 0600); err != nil {
			t.Fatal(err)
		}
		sum := sha256.Sum256(content)
		sig := ed25519.Sign(priv, maintenance.SignedReleaseMessage(
			"android", version, "1.0.0", hex.EncodeToString(sum[:]), int64(len(content))))
		if err := maintenance.PublishUpdate(t.Context(), s.DB, s.Config.DataDir, maintenance.Release{
			Platform: "android", ABI: abi, Version: version, MinVersion: "1.0.0", Notes: "site test notes",
			SourceFile: asset, PublicKey: publicKey,
			Signature: base64.StdEncoding.EncodeToString(sig),
		}); err != nil {
			t.Fatal(err)
		}
	}
}

func TestSiteIndex(t *testing.T) {
	c, _ := setup(t, "")
	res, err := http.Get(c.server.URL + "/")
	if err != nil {
		t.Fatal(err)
	}
	defer res.Body.Close()
	body, err := io.ReadAll(res.Body)
	if err != nil {
		t.Fatal(err)
	}
	if res.StatusCode != 200 || !strings.Contains(res.Header.Get("Content-Type"), "text/html") {
		t.Fatalf("site index: %d %v", res.StatusCode, res.Header.Get("Content-Type"))
	}
	if !strings.Contains(string(body), "NoraMusic") {
		t.Fatal("site index missing brand")
	}
}

func TestSiteRelease(t *testing.T) {
	c, s := setup(t, "")
	status, response := c.request("GET", "/api/v1/site/release", nil)
	expectCode(t, status, response, 404, "NO_RELEASE")

	publishSiteRelease(t, s, "2.0.0", map[string][]byte{
		maintenance.ABIARM64: []byte("arm64-site"),
		maintenance.ABIARMv7: []byte("armv7-site"),
	})
	status, response = c.request("GET", "/api/v1/site/release", nil)
	if status != 200 {
		t.Fatalf("site release: %d %v", status, response)
	}
	data := response["data"].(map[string]any)
	if data["version"] != "2.0.0" || data["releaseNotes"] != "site test notes" {
		t.Fatalf("site release data: %v", data)
	}
	assets := data["assets"].([]any)
	if len(assets) != 2 {
		t.Fatalf("asset count: %v", assets)
	}
	for _, item := range assets {
		asset := item.(map[string]any)
		if asset["url"] != "download/apk?abi="+asset["abi"].(string) {
			t.Fatalf("asset url: %v", asset)
		}
	}
}

func TestDownloadAPK(t *testing.T) {
	c, s := setup(t, "")
	content := []byte("arm64-site")
	publishSiteRelease(t, s, "2.0.0", map[string][]byte{
		maintenance.ABIARM64: content,
		maintenance.ABIARMv7: []byte("armv7-site"),
	})

	res, err := http.Get(c.server.URL + "/download/apk?abi=arm64-v8a")
	if err != nil {
		t.Fatal(err)
	}
	defer res.Body.Close()
	received, err := io.ReadAll(res.Body)
	if err != nil {
		t.Fatal(err)
	}
	if res.StatusCode != 200 || !bytes.Equal(received, content) {
		t.Fatalf("apk download: %d %q", res.StatusCode, received)
	}
	disposition := res.Header.Get("Content-Disposition")
	if !strings.Contains(disposition, "nora-music-2.0.0-arm64-v8a.apk") {
		t.Fatalf("content disposition: %q", disposition)
	}

	res, err = http.Get(c.server.URL + "/download/apk?abi=x86_64")
	if err != nil {
		t.Fatal(err)
	}
	res.Body.Close()
	if res.StatusCode != 400 {
		t.Fatalf("invalid abi: %d", res.StatusCode)
	}
}

func TestDownloadAPKNoRelease(t *testing.T) {
	c, _ := setup(t, "")
	res, err := http.Get(c.server.URL + "/download/apk")
	if err != nil {
		t.Fatal(err)
	}
	defer res.Body.Close()
	if res.StatusCode != 404 {
		t.Fatalf("no release: %d", res.StatusCode)
	}
}
