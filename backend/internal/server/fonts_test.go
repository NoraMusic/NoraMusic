package server

import (
	"bytes"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"io"
	"mime/multipart"
	"net/http"
	"testing"
)

func (c *adminTestClient) uploadFont(filename string, raw []byte) (int, map[string]any) {
	c.t.Helper()
	var body bytes.Buffer
	w := multipart.NewWriter(&body)
	for key, value := range map[string]string{"name": "Test font", "family": "TestFamily"} {
		if err := w.WriteField(key, value); err != nil {
			c.t.Fatal(err)
		}
	}
	part, err := w.CreateFormFile("file", filename)
	if err != nil {
		c.t.Fatal(err)
	}
	if _, err = part.Write(raw); err != nil {
		c.t.Fatal(err)
	}
	if err = w.Close(); err != nil {
		c.t.Fatal(err)
	}
	req, err := http.NewRequest("POST", c.server.URL+"/admin/v1/fonts/uploads", &body)
	if err != nil {
		c.t.Fatal(err)
	}
	req.Header.Set("Content-Type", w.FormDataContentType())
	req.Header.Set("Origin", c.server.URL)
	req.Header.Set("X-CSRF-Token", c.csrf)
	res, err := c.client.Do(req)
	if err != nil {
		c.t.Fatal(err)
	}
	defer res.Body.Close()
	var out map[string]any
	if err = json.NewDecoder(res.Body).Decode(&out); err != nil {
		c.t.Fatal(err)
	}
	return res.StatusCode, out
}

func TestAdminFontUploadDetectsFormat(t *testing.T) {
	c, s := adminFixture(t, false)
	c.login()
	c.session()
	for _, tc := range []struct {
		name, filename, signature, format string
	}{
		{"truetype", "test.ttf", "\x00\x01\x00\x00", "ttf"},
		{"truetype_otf_extension", "test.otf", "\x00\x01\x00\x00", "otf"},
		{"cff", "test.otf", "OTTO", "otf"},
		{"cff_ttf_extension", "test.ttf", "OTTO", "ttf"},
		{"uppercase_extension", "test.OTF", "\x00\x01\x00\x00", "otf"},
		{"legacy_truetype", "test.ttf", "true", "ttf"},
		{"collection", "test.ttf", "ttcf", "ttf"},
	} {
		t.Run(tc.name, func(t *testing.T) {
			// Synthetic payloads exercise the existing signature check without
			// distributing third-party fonts. Make each hash unique.
			raw := []byte(tc.signature + tc.name)
			status, out := c.uploadFont(tc.filename, raw)
			if status != http.StatusCreated {
				t.Fatalf("upload: %d %v", status, out)
			}
			font := out["data"].(map[string]any)
			fontID := font["id"].(string)
			sum := sha256.Sum256(raw)
			if font["format"] != tc.format || font["sha256"] != hex.EncodeToString(sum[:]) || font["sizeBytes"] != float64(len(raw)) {
				t.Fatalf("upload metadata: %v", font)
			}
			var storedFormat string
			if err := s.DB.QueryRow(`SELECT format FROM font_catalog WHERE id=?`, fontID).Scan(&storedFormat); err != nil {
				t.Fatal(err)
			}
			if storedFormat != tc.format {
				t.Fatalf("stored format: %s, want %s", storedFormat, tc.format)
			}
			res, err := c.client.Get(c.server.URL + "/api/v1/fonts/" + fontID + "/download")
			if err != nil {
				t.Fatal(err)
			}
			defer res.Body.Close()
			downloaded, err := io.ReadAll(res.Body)
			if err != nil {
				t.Fatal(err)
			}
			if res.StatusCode != http.StatusOK || !bytes.Equal(downloaded, raw) || res.Header.Get("Content-Type") != "font/"+tc.format || res.Header.Get("Content-Disposition") != `attachment; filename="font.`+tc.format+`"` {
				t.Fatalf("download: status %d, headers %v, equal bytes %v", res.StatusCode, res.Header, bytes.Equal(downloaded, raw))
			}
		})
	}
}

func TestAdminFontUploadRejectsInvalidFiles(t *testing.T) {
	c, s := adminFixture(t, false)
	c.login()
	c.session()
	for _, tc := range []struct {
		name, filename, data, code string
	}{
		{"truncated", "test.otf", "OTT", "INVALID_FONT_FILE"},
		{"unknown_signature", "test.otf", "junk data", "INVALID_FONT_FILE"},
		{"unsupported_extension", "test.woff", "OTTO", "UNSUPPORTED_FONT_FILE"},
	} {
		t.Run(tc.name, func(t *testing.T) {
			status, out := c.uploadFont(tc.filename, []byte(tc.data))
			expectCode(t, status, out, http.StatusBadRequest, tc.code)
		})
	}
	var count int
	if err := s.DB.QueryRow(`SELECT count(*) FROM font_catalog`).Scan(&count); err != nil {
		t.Fatal(err)
	}
	if count != 0 {
		t.Fatalf("invalid uploads created %d catalog entries", count)
	}
}
