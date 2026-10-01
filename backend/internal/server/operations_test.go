package server

import (
	"encoding/base64"
	"encoding/json"
	"io"
	"net/http"
	"os"
	"path/filepath"
	"testing"

	"github.com/mynora/noramusic/backend/internal/maintenance"
)

func TestCompareVersions(t *testing.T) {
	for _, tc := range []struct {
		current, available string
		want               int
	}{
		{"1.0.0", "1.2.0", -1},
		{"1.2.0", "1.2.0", 0},
		{"2.0.0", "1.9.9", 1},
		{"1.10.0", "1.9.0", 1},
	} {
		got, err := compareVersions(tc.current, tc.available)
		if err != nil || got != tc.want {
			t.Errorf("%s vs %s: got %d, %v", tc.current, tc.available, got, err)
		}
	}
	if _, err := compareVersions("1.x.0", "2.0.0"); err == nil {
		t.Fatal("accepted invalid version")
	}
}

func TestUpdatesReadLatestBundleFromManifestWithoutDatabaseImport(t *testing.T) {
	c, s := setup(t, "")
	releases := filepath.Join(s.Config.DataDir, "releases")
	if err := os.MkdirAll(releases, 0700); err != nil {
		t.Fatal(err)
	}
	asset := filepath.Join(releases, "nora-music-2.0.0-arm64-v8a.apk")
	content := []byte("apk-bytes")
	if err := os.WriteFile(asset, content, 0600); err != nil {
		t.Fatal(err)
	}
	manifest := maintenance.BundleManifest{Releases: []maintenance.BundleRelease{{
		ABI: maintenance.ABIARM64, Version: "2.0.0", MinVersion: "1.0.0",
		Asset: filepath.Base(asset), SHA256: "", SizeBytes: int64(len(content)),
		Signature: base64.StdEncoding.EncodeToString(make([]byte, 64)),
	}}}
	raw, err := json.Marshal(manifest)
	if err != nil {
		t.Fatal(err)
	}
	manifestPath := filepath.Join(releases, "manifest.json")
	if err := os.WriteFile(manifestPath, raw, 0600); err != nil {
		t.Fatal(err)
	}
	s.Config.UpdateManifestPath = manifestPath

	status, response := c.request("GET", "/api/v1/updates?platform=android&currentVersion=1.0.0&abi=arm64-v8a", nil)
	if status != http.StatusOK {
		t.Fatalf("updates: %d %v", status, response)
	}
	data := response["data"].(map[string]any)
	if data["version"] != "2.0.0" || data["sizeBytes"] != float64(len(content)) || data["assetId"] == "" {
		t.Fatalf("manifest update: %v", data)
	}

	assetID := data["assetId"].(string)
	res, err := http.Get(c.server.URL + "/api/v1/updates/assets/" + assetID)
	if err != nil {
		t.Fatal(err)
	}
	defer res.Body.Close()
	received, err := io.ReadAll(res.Body)
	if err != nil {
		t.Fatal(err)
	}
	if res.StatusCode != http.StatusOK || string(received) != string(content) {
		t.Fatalf("asset: %d %q", res.StatusCode, received)
	}
}

func TestRoomHubConnectionLimit(t *testing.T) {
	hub := newRoomHub()
	var clients []*roomClient
	for range 4 {
		client := &roomClient{user: "same-user", room: "room-1"}
		if !hub.add(client) {
			t.Fatal("rejected a permitted connection")
		}
		clients = append(clients, client)
	}
	extra := &roomClient{user: "same-user", room: "room-2"}
	if hub.add(extra) {
		t.Fatal("accepted more than four connections")
	}
	hub.remove(clients[0])
	if !hub.add(extra) {
		t.Fatal("did not release the connection slot")
	}
}
