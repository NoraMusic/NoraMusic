package objectstorage

import (
	"context"
	"crypto/hmac"
	"crypto/sha1"
	"crypto/sha256"
	"encoding/base64"
	"encoding/hex"
	"errors"
	"fmt"
	"io"
	"net/http"
	"net/url"
	"strings"
	"time"
)

type aliyunStore struct {
	cfg       Config
	client    *http.Client
	endpoint  string
	pathStyle bool
}

func newAliyun(cfg Config, client *http.Client) (Store, error) {
	if cfg.Endpoint == "" {
		return nil, errors.New("aliyun endpoint is required")
	}
	endpoint := strings.TrimRight(cfg.Endpoint, "/")
	if strings.HasPrefix(endpoint, "http://") {
		return nil, errors.New("aliyun endpoint must use https")
	}
	if !strings.HasPrefix(endpoint, "https://") {
		endpoint = "https://" + endpoint
	}
	u, err := url.Parse(endpoint)
	if err != nil || u.Host == "" || u.User != nil || u.RawQuery != "" || u.Fragment != "" {
		return nil, errors.New("invalid aliyun endpoint")
	}
	pathStyle := u.Hostname() == "localhost" || strings.Contains(u.Hostname(), ".local") || strings.Contains(u.Hostname(), ":") || strings.HasPrefix(u.Hostname(), "127.")
	base := strings.TrimRight(u.String(), "/")
	if !pathStyle {
		u.Host = cfg.Bucket + "." + u.Host
		base = strings.TrimRight(u.String(), "/")
	}
	return &aliyunStore{cfg: cfg, client: client, endpoint: base, pathStyle: pathStyle}, nil
}

func (s *aliyunStore) objectURL(key string) string {
	prefix := ""
	if s.pathStyle {
		prefix = s.cfg.Bucket + "/"
	}
	return s.endpoint + "/" + prefix + strings.TrimLeft(key, "/")
}
func (s *aliyunStore) PublicURL(key string) string {
	if s.cfg.PublicBase != "" {
		return PublicURL(s.cfg.PublicBase, Key(s.cfg, key))
	}
	return s.objectURL(Key(s.cfg, key))
}

func (s *aliyunStore) sign(req *http.Request, key string, contentMD5, contentType string) {
	date := req.Header.Get("Date")
	meta := ""
	if value := req.Header.Get("X-Oss-Meta-Sha256"); value != "" {
		meta = "x-oss-meta-sha256:" + value + "\n"
	}
	canonical := req.Method + "\n" + contentMD5 + "\n" + contentType + "\n" + date + "\n" + meta + "/" + s.cfg.Bucket + "/" + strings.TrimLeft(key, "/")
	h := hmac.New(sha1.New, []byte(s.cfg.SecretKey))
	_, _ = h.Write([]byte(canonical))
	req.Header.Set("Authorization", "OSS "+s.cfg.AccessKey+":"+base64.StdEncoding.EncodeToString(h.Sum(nil)))
}

func (s *aliyunStore) Put(ctx context.Context, key string, r io.Reader, size int64, contentType, hash string) error {
	body, actual, actualHash, err := bodyHash(r)
	if err != nil {
		return err
	}
	if size != actual || hash != actualHash {
		return errors.New("object checksum mismatch")
	}
	req, err := http.NewRequest(http.MethodPut, s.objectURL(Key(s.cfg, key)), body)
	if err != nil {
		return err
	}
	req.Header.Set("Date", time.Now().UTC().Format(http.TimeFormat))
	req.Header.Set("Content-Type", contentType)
	req.ContentLength = size
	req.Header.Set("X-Oss-Meta-Sha256", hash)
	s.sign(req, Key(s.cfg, key), "", contentType)
	resp, err := do(ctx, s.client, req)
	if err != nil {
		return err
	}
	defer resp.Body.Close()
	if resp.StatusCode < 200 || resp.StatusCode >= 300 {
		return fmt.Errorf("aliyun upload failed: %s", resp.Status)
	}
	return nil
}

func (s *aliyunStore) Head(ctx context.Context, key string) (Object, error) {
	req, err := http.NewRequest(http.MethodHead, s.objectURL(Key(s.cfg, key)), nil)
	if err != nil {
		return Object{}, err
	}
	req.Header.Set("Date", time.Now().UTC().Format(http.TimeFormat))
	s.sign(req, Key(s.cfg, key), "", "")
	resp, err := do(ctx, s.client, req)
	if err != nil {
		return Object{}, err
	}
	return readHead(resp)
}
func (s *aliyunStore) Delete(ctx context.Context, key string) error {
	req, err := http.NewRequest(http.MethodDelete, s.objectURL(Key(s.cfg, key)), nil)
	if err != nil {
		return err
	}
	req.Header.Set("Date", time.Now().UTC().Format(http.TimeFormat))
	s.sign(req, Key(s.cfg, key), "", "")
	resp, err := do(ctx, s.client, req)
	if err != nil {
		return err
	}
	defer resp.Body.Close()
	if resp.StatusCode == http.StatusNotFound {
		return nil
	}
	if resp.StatusCode < 200 || resp.StatusCode >= 300 {
		return fmt.Errorf("aliyun delete failed: %s", resp.Status)
	}
	return nil
}
func (s *aliyunStore) Test(ctx context.Context) error {
	key := ".noramusic-test/" + fmt.Sprint(time.Now().UnixNano())
	sum := sha256.Sum256([]byte("noramusic"))
	if err := s.Put(ctx, key, strings.NewReader("noramusic"), 9, "text/plain", hex.EncodeToString(sum[:])); err != nil {
		return err
	}
	defer s.Delete(context.Background(), key)
	_, err := s.Head(ctx, key)
	return err
}
