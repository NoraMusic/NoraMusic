package server

import (
	"bytes"
	"io"
	"net/http"
	"os"
	"testing"
)

func TestLocalFontUpload(t *testing.T) {
	path := os.Getenv("FONT_UPLOAD_TEST_FILE")
	if path == "" {
		t.Skip("set FONT_UPLOAD_TEST_FILE to exercise a real font file")
	}
	raw, err := os.ReadFile(path)
	if err != nil {
		t.Fatal(err)
	}
	c, _ := adminFixture(t, false)
	c.login()
	c.session()
	status, out := c.uploadFont("sample.otf", raw)
	if status != http.StatusCreated {
		t.Fatalf("upload: %d %v", status, out)
	}
	font := out["data"].(map[string]any)
	if font["format"] != "otf" {
		t.Fatalf("format: %v", font["format"])
	}
	res, err := c.client.Get(c.server.URL + "/api/v1/fonts/" + font["id"].(string) + "/download")
	if err != nil {
		t.Fatal(err)
	}
	defer res.Body.Close()
	downloaded, err := io.ReadAll(res.Body)
	if err != nil {
		t.Fatal(err)
	}
	if res.StatusCode != http.StatusOK || !bytes.Equal(raw, downloaded) || res.Header.Get("Content-Type") != "font/otf" {
		t.Fatal("font download did not match uploaded font")
	}
	t.Logf("Uploaded and downloaded real font successfully (%d bytes)", len(raw))
}
