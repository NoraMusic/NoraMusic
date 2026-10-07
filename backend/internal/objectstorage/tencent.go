package objectstorage

import (
	"context"
	"crypto/hmac"
	"crypto/sha1"
	"crypto/sha256"
	"encoding/hex"
	"errors"
	"fmt"
	"io"
	"net/http"
	"net/url"
	"strings"
	"time"
)

type tencentStore struct {
	cfg      Config
	client   *http.Client
	endpoint string
}

func newTencent(cfg Config, client *http.Client) (Store, error) {
	if cfg.Region == "" {
		return nil, errors.New("tencent region is required")
	}
	endpoint := cfg.Endpoint
	if endpoint == "" {
		bucket := cfg.Bucket
		if cfg.AppID != "" && !strings.HasSuffix(bucket, "-"+cfg.AppID) {
			bucket += "-" + cfg.AppID
		}
		endpoint = "https://" + bucket + ".cos." + cfg.Region + ".myqcloud.com"
	}
	endpoint = strings.TrimRight(endpoint, "/")
	if strings.HasPrefix(endpoint, "http://") {
		return nil, errors.New("tencent endpoint must use https")
	}
	if !strings.HasPrefix(endpoint, "https://") {
		endpoint = "https://" + endpoint
	}
	u, err := url.Parse(endpoint)
	if err != nil || u.Host == "" || u.User != nil || u.RawQuery != "" || u.Fragment != "" {
		return nil, errors.New("invalid tencent endpoint")
	}
	return &tencentStore{cfg: cfg, client: client, endpoint: endpoint}, nil
}
func (s *tencentStore) objectURL(key string) string {
	return s.endpoint + "/" + strings.TrimLeft(key, "/")
}
func (s *tencentStore) PublicURL(key string) string {
	if s.cfg.PublicBase != "" {
		return PublicURL(s.cfg.PublicBase, Key(s.cfg, key))
	}
	return s.objectURL(Key(s.cfg, key))
}

func hmacHex(key, value []byte) string {
	h := hmac.New(sha1.New, key)
	_, _ = h.Write(value)
	return hex.EncodeToString(h.Sum(nil))
}
func (s *tencentStore) sign(req *http.Request, key string, contentType string) {
	now := time.Now().Unix()
	start := now - 60
	end := now + 900
	keyTime := fmt.Sprintf("%d;%d", start, end)
	canonicalURI := req.URL.EscapedPath()
	if canonicalURI == "" {
		canonicalURI = "/"
	}
	canonicalHeaders := "host=" + strings.ToLower(req.Host)
	canonicalRequest := strings.ToLower(req.Method) + "\n" + canonicalURI + "\n\n" + canonicalHeaders + "\n"
	httpHash := sha1.Sum([]byte(canonicalRequest))
	signKey := hmacHex([]byte(s.cfg.SecretKey), []byte(keyTime))
	stringToSign := "sha1\n" + keyTime + "\n" + hex.EncodeToString(httpHash[:]) + "\n"
	signature := hmacHex([]byte(signKey), []byte(stringToSign))
	req.Header.Set("Authorization", "q-sign-algorithm=sha1&q-ak="+url.QueryEscape(s.cfg.AccessKey)+"&q-sign-time="+url.QueryEscape(keyTime)+"&q-key-time="+url.QueryEscape(keyTime)+"&q-header-list=host&q-url-param-list=&q-signature="+signature)
}
func (s *tencentStore) Put(ctx context.Context, key string, r io.Reader, size int64, contentType, hash string) error {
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
	req.Host = req.URL.Host
	req.Header.Set("Content-Type", contentType)
	req.ContentLength = size
	req.Header.Set("X-Cos-Meta-Sha256", hash)
	s.sign(req, Key(s.cfg, key), contentType)
	resp, err := do(ctx, s.client, req)
	if err != nil {
		return err
	}
	defer resp.Body.Close()
	if resp.StatusCode < 200 || resp.StatusCode >= 300 {
		return fmt.Errorf("tencent upload failed: %s", resp.Status)
	}
	return nil
}
func (s *tencentStore) Head(ctx context.Context, key string) (Object, error) {
	req, err := http.NewRequest(http.MethodHead, s.objectURL(Key(s.cfg, key)), nil)
	if err != nil {
		return Object{}, err
	}
	req.Host = req.URL.Host
	s.sign(req, Key(s.cfg, key), "")
	resp, err := do(ctx, s.client, req)
	if err != nil {
		return Object{}, err
	}
	return readHead(resp)
}
func (s *tencentStore) Delete(ctx context.Context, key string) error {
	req, err := http.NewRequest(http.MethodDelete, s.objectURL(Key(s.cfg, key)), nil)
	if err != nil {
		return err
	}
	req.Host = req.URL.Host
	s.sign(req, Key(s.cfg, key), "")
	resp, err := do(ctx, s.client, req)
	if err != nil {
		return err
	}
	defer resp.Body.Close()
	if resp.StatusCode == 404 {
		return nil
	}
	if resp.StatusCode < 200 || resp.StatusCode >= 300 {
		return fmt.Errorf("tencent delete failed: %s", resp.Status)
	}
	return nil
}
func (s *tencentStore) Test(ctx context.Context) error {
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
