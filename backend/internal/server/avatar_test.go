package server

import (
	"bytes"
	"context"
	"database/sql"
	"encoding/json"
	"image"
	"image/jpeg"
	"image/png"
	"mime/multipart"
	"net/http"
	"net/http/httptest"
	"path/filepath"
	"strconv"
	"testing"
	"time"

	"github.com/mynora/noramusic/backend/internal/config"
	"github.com/mynora/noramusic/backend/internal/storage"
)

func TestAccountAvatarImages(t *testing.T) {
	dir := t.TempDir()
	db, err := storage.Open(filepath.Join(dir, "test.db"))
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	s := New(db, config.Config{
		DataDir: dir, AccessTTL: time.Hour, RefreshTTL: time.Hour,
	})
	defer s.syncCancel()

	ctx := context.Background()
	if _, err := db.Exec(`INSERT INTO users(id,email,password_hash,created_at,updated_at)
		VALUES ('avatar-user','avatar@example.test','unused',0,0)`); err != nil {
		t.Fatal(err)
	}
	var session map[string]any
	if err := storage.WithTx(ctx, db, func(tx *sql.Tx) error {
		session, err = s.issueSession(ctx, tx, "avatar-user")
		return err
	}); err != nil {
		t.Fatal(err)
	}

	var cropped, original bytes.Buffer
	if err := png.Encode(&cropped, image.NewRGBA(image.Rect(0, 0, 32, 32))); err != nil {
		t.Fatal(err)
	}
	if err := jpeg.Encode(&original, image.NewRGBA(image.Rect(0, 0, 80, 48)), nil); err != nil {
		t.Fatal(err)
	}

	handler := s.Handler()
	const avatarURL = "/api/v1/account/avatar"
	const imagesURL = avatarURL + "/images"
	const originalURL = avatarURL + "/original"
	modifiedAt := now()
	send := func(req *http.Request, status int) *httptest.ResponseRecorder {
		t.Helper()
		req.Header.Set("Authorization", "Bearer "+session["accessToken"].(string))
		w := httptest.NewRecorder()
		handler.ServeHTTP(w, req)
		if w.Code != status {
			t.Fatalf("%s %s: got status %d, want %d (%s)", req.Method, req.URL, w.Code, status, w.Body)
		}
		return w
	}
	upload := func(url string, crop, full []byte, editTime int64, status int) {
		t.Helper()
		var body bytes.Buffer
		writer := multipart.NewWriter(&body)
		for _, part := range []struct {
			name string
			data []byte
		}{{"file", crop}, {"original", full}} {
			if part.data == nil {
				continue
			}
			file, err := writer.CreateFormFile(part.name, part.name)
			if err != nil {
				t.Fatal(err)
			}
			if _, err := file.Write(part.data); err != nil {
				t.Fatal(err)
			}
		}
		if err := writer.Close(); err != nil {
			t.Fatal(err)
		}
		req := httptest.NewRequest(http.MethodPut, url, &body)
		req.Header.Set("Content-Type", writer.FormDataContentType())
		req.Header.Set("X-Nora-Avatar-Updated-At", strconv.FormatInt(editTime, 10))
		send(req, status)
	}
	assertImages := func() {
		t.Helper()
		crop := send(httptest.NewRequest(http.MethodGet, avatarURL, nil), http.StatusOK)
		if crop.Header().Get("Content-Type") != "image/png" || !bytes.Equal(crop.Body.Bytes(), cropped.Bytes()) {
			t.Fatal("the default avatar GET did not return the cropped PNG")
		}
		full := send(httptest.NewRequest(http.MethodGet, originalURL, nil), http.StatusOK)
		if full.Header().Get("Content-Type") != "image/jpeg" || !bytes.Equal(full.Body.Bytes(), original.Bytes()) {
			t.Fatal("the original GET did not return the unchanged JPEG")
		}
		account := send(httptest.NewRequest(http.MethodGet, "/api/v1/account", nil), http.StatusOK)
		var envelope struct {
			Data struct {
				Avatar map[string]any `json:"avatar"`
			} `json:"data"`
		}
		if err := json.Unmarshal(account.Body.Bytes(), &envelope); err != nil {
			t.Fatal(err)
		}
		meta := envelope.Data.Avatar
		if crop.Header().Get("ETag") != strconv.Quote(meta["hash"].(string)) ||
			full.Header().Get("ETag") != strconv.Quote(meta["originalHash"].(string)) {
			t.Fatal("account metadata does not match the two downloaded variants")
		}
	}

	upload(avatarURL, cropped.Bytes(), nil, modifiedAt, http.StatusOK)
	send(httptest.NewRequest(http.MethodGet, originalURL, nil), http.StatusNotFound)

	upload(imagesURL, cropped.Bytes(), original.Bytes(), modifiedAt+1, http.StatusOK)
	assertImages()

	upload(imagesURL, original.Bytes(), nil, modifiedAt+2, http.StatusBadRequest)
	upload(imagesURL, original.Bytes(), []byte("invalid"), modifiedAt+2, http.StatusBadRequest)
	upload(imagesURL, original.Bytes(), cropped.Bytes(), modifiedAt, http.StatusOK)
	assertImages()

	upload(avatarURL, original.Bytes(), nil, modifiedAt+2, http.StatusOK)
	send(httptest.NewRequest(http.MethodGet, originalURL, nil), http.StatusNotFound)
}
