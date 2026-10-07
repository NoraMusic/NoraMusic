package objectstorage

import (
	"bytes"
	"context"
	"crypto/hmac"
	"crypto/sha1"
	"crypto/sha256"
	"encoding/base64"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"mime/multipart"
	"net/http"
	"net/url"
	"path/filepath"
	"strings"
	"time"
)

type qiniuStore struct {
	cfg                                Config
	client                             *http.Client
	uploadEndpoint, managementEndpoint string
}

func newQiniu(cfg Config, client *http.Client) (Store, error) {
	if cfg.PublicBase == "" {
		return nil, errors.New("qiniu public domain is required")
	}
	up := cfg.Endpoint
	if up == "" {
		up = "https://up.qiniup.com"
		switch cfg.Region {
		case "z1":
			up = "https://up-z1.qiniup.com"
		case "z2":
			up = "https://up-z2.qiniup.com"
		case "na0":
			up = "https://up-na0.qiniup.com"
		case "as0":
			up = "https://up-as0.qiniup.com"
		case "cn-east-2":
			up = "https://up-cn-east-2.qiniup.com"
		}
	}
	up = strings.TrimRight(up, "/")
	if strings.HasPrefix(up, "http://") {
		return nil, errors.New("qiniu endpoint must use https")
	}
	if !strings.HasPrefix(up, "https://") {
		up = "https://" + up
	}
	u, err := url.Parse(up)
	if err != nil || u.Host == "" || u.User != nil || u.RawQuery != "" || u.Fragment != "" {
		return nil, errors.New("invalid qiniu endpoint")
	}
	return &qiniuStore{cfg: cfg, client: client, uploadEndpoint: up, managementEndpoint: "https://rs.qiniu.com"}, nil
}
func (s *qiniuStore) PublicURL(key string) string {
	return PublicURL(s.cfg.PublicBase, Key(s.cfg, key))
}
func q64(v string) string {
	return strings.TrimRight(base64.URLEncoding.EncodeToString([]byte(v)), "=")
}
func (s *qiniuStore) uploadToken(key string) string {
	policy, _ := json.Marshal(map[string]any{"scope": s.cfg.Bucket + ":" + Key(s.cfg, key), "deadline": time.Now().Add(10 * time.Minute).Unix()})
	encoded := q64(string(policy))
	h := hmac.New(sha1.New, []byte(s.cfg.SecretKey))
	_, _ = h.Write([]byte(encoded))
	return s.cfg.AccessKey + ":" + strings.TrimRight(base64.URLEncoding.EncodeToString(h.Sum(nil)), "=") + ":" + encoded
}
func (s *qiniuStore) Put(ctx context.Context, key string, r io.Reader, size int64, contentType, hash string) error {
	body, actual, actualHash, err := bodyHash(r)
	if err != nil {
		return err
	}
	if size != actual || hash != actualHash {
		return errors.New("object checksum mismatch")
	}
	var buf bytes.Buffer
	mw := multipart.NewWriter(&buf)
	_ = mw.WriteField("token", s.uploadToken(key))
	_ = mw.WriteField("key", Key(s.cfg, key))
	part, err := mw.CreateFormFile("file", filepath.Base(key))
	if err != nil {
		return err
	}
	_, _ = io.Copy(part, body)
	if contentType != "" {
		_ = mw.WriteField("mimeType", contentType)
	}
	_ = mw.WriteField("x-qn-meta-sha256", hash)
	if err = mw.Close(); err != nil {
		return err
	}
	req, err := http.NewRequest(http.MethodPost, s.uploadEndpoint, &buf)
	if err != nil {
		return err
	}
	req.Header.Set("Content-Type", mw.FormDataContentType())
	req.Header.Set("Content-Length", fmt.Sprint(buf.Len()))
	resp, err := do(ctx, s.client, req)
	if err != nil {
		return err
	}
	defer resp.Body.Close()
	if resp.StatusCode < 200 || resp.StatusCode >= 300 {
		return fmt.Errorf("qiniu upload failed: %s", resp.Status)
	}
	return nil
}
func (s *qiniuStore) Head(ctx context.Context, key string) (Object, error) {
	entry := q64(s.cfg.Bucket + ":" + Key(s.cfg, key))
	pathValue := "/stat/" + entry
	req, err := http.NewRequest(http.MethodGet, s.managementEndpoint+pathValue, nil)
	if err != nil {
		return Object{}, err
	}
	req.Host = "rs.qiniu.com"
	req.Header.Set("Authorization", s.qiniuManagementToken(req, pathValue))
	resp, err := do(ctx, s.client, req)
	if err != nil {
		return Object{}, err
	}
	defer resp.Body.Close()
	if resp.StatusCode == http.StatusNotFound || resp.StatusCode == 612 {
		return Object{}, ErrNotFound
	}
	if resp.StatusCode < 200 || resp.StatusCode >= 300 {
		return Object{}, fmt.Errorf("qiniu stat failed: %s", resp.Status)
	}
	var result struct {
		FSize int64 `json:"fsize"`
	}
	if err := json.NewDecoder(resp.Body).Decode(&result); err != nil {
		return Object{}, err
	}
	return Object{Size: result.FSize}, nil
}
func (s *qiniuStore) qiniuManagementToken(req *http.Request, pathValue string) string {
	signing := req.Method + " " + pathValue + "\nHost: " + req.Host + "\n\n"
	h := hmac.New(sha1.New, []byte(s.cfg.SecretKey))
	_, _ = h.Write([]byte(signing))
	return "Qiniu " + s.cfg.AccessKey + ":" + strings.TrimRight(base64.URLEncoding.EncodeToString(h.Sum(nil)), "=")
}
func (s *qiniuStore) Delete(ctx context.Context, key string) error {
	entry := q64(s.cfg.Bucket + ":" + Key(s.cfg, key))
	path := "/delete/" + entry
	req, err := http.NewRequest(http.MethodPost, s.managementEndpoint+path, nil)
	if err != nil {
		return err
	}
	req.Host = "rs.qiniu.com"
	req.Header.Set("Authorization", s.qiniuManagementToken(req, path))
	resp, err := do(ctx, s.client, req)
	if err != nil {
		return err
	}
	defer resp.Body.Close()
	if resp.StatusCode == 612 || resp.StatusCode == 404 {
		return nil
	}
	if resp.StatusCode < 200 || resp.StatusCode >= 300 {
		return fmt.Errorf("qiniu delete failed: %s", resp.Status)
	}
	return nil
}
func (s *qiniuStore) Test(ctx context.Context) error {
	key := ".noramusic-test/" + fmt.Sprint(time.Now().UnixNano())
	data := "noramusic"
	sum := sha256.Sum256([]byte(data))
	if err := s.Put(ctx, key, strings.NewReader(data), int64(len(data)), "text/plain", hex.EncodeToString(sum[:])); err != nil {
		return err
	}
	defer s.Delete(context.Background(), key)
	_, err := s.Head(ctx, key)
	return err
}
