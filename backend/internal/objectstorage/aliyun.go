package objectstorage

import (
	"context"
	"crypto/hmac"
	"crypto/sha256"
	"encoding/hex"
	"errors"
	"fmt"
	"io"
	"net/http"
	"net/url"
	"sort"
	"strings"
	"time"
)

type aliyunStore struct {
	cfg          Config
	client       *http.Client
	endpoint     string
	pathStyle    bool
	customDomain bool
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
	if cfg.Region == "" {
		host := u.Hostname()
		if strings.HasPrefix(host, "oss-") && strings.HasSuffix(host, ".aliyuncs.com") {
			cfg.Region = strings.TrimSuffix(strings.TrimPrefix(host, "oss-"), ".aliyuncs.com")
		}
	}
	if cfg.Region == "" {
		return nil, errors.New("aliyun region is required for signature v4")
	}
	hostname := strings.ToLower(u.Hostname())
	pathStyle := hostname == "localhost" || strings.Contains(hostname, ".local") || strings.Contains(hostname, ":") || strings.HasPrefix(hostname, "127.")
	nativeEndpoint := strings.HasPrefix(hostname, "oss-") && strings.HasSuffix(hostname, ".aliyuncs.com")
	bucketEndpoint := strings.HasPrefix(hostname, strings.ToLower(cfg.Bucket)+".")
	customDomain := !pathStyle && !nativeEndpoint && !bucketEndpoint
	base := strings.TrimRight(u.String(), "/")
	// A custom CNAME is already bound to the bucket. Do not prepend the
	// bucket name (that would produce bucket.custom-domain and break DNS).
	if !pathStyle && nativeEndpoint && !bucketEndpoint {
		u.Host = cfg.Bucket + "." + u.Host
		base = strings.TrimRight(u.String(), "/")
	}
	return &aliyunStore{cfg: cfg, client: client, endpoint: base, pathStyle: pathStyle, customDomain: customDomain}, nil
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

// TemporaryURL returns an Alibaba Cloud OSS Signature V4 presigned GET URL.
// It deliberately signs the origin endpoint rather than PublicBase, because
// a custom CDN domain may not understand OSS authorization query parameters.
func (s *aliyunStore) TemporaryURL(key string, expires time.Duration) (string, error) {
	if expires <= 0 {
		return "", errors.New("temporary URL expiry must be positive")
	}
	if expires > 7*24*time.Hour {
		expires = 7 * 24 * time.Hour
	}
	key = Key(s.cfg, key)
	u, err := url.Parse(s.objectURL(key))
	if err != nil || u.Host == "" {
		return "", errors.New("invalid aliyun object URL")
	}

	now := time.Now().UTC()
	date := now.Format("20060102")
	dateTime := now.Format("20060102T150405Z")
	expiresSeconds := int64(expires / time.Second)
	if expiresSeconds < 1 {
		expiresSeconds = 1
	}
	scope := date + "/" + s.cfg.Region + "/oss/aliyun_v4_request"
	query := url.Values{}
	query.Set("x-oss-additional-headers", "host")
	query.Set("x-oss-credential", s.cfg.AccessKey+"/"+scope)
	query.Set("x-oss-date", dateTime)
	query.Set("x-oss-expires", fmt.Sprint(expiresSeconds))
	query.Set("x-oss-signature-version", "OSS4-HMAC-SHA256")

	canonicalURI := "/" + uriEscapePath(s.cfg.Bucket) + "/" + uriEscapePath(key)
	canonicalRequest := "GET\n" + canonicalURI + "\n" + query.Encode() + "\n" +
		"host:" + strings.ToLower(u.Host) + "\n\n" + "host\nUNSIGNED-PAYLOAD"
	stringToSign := "OSS4-HMAC-SHA256\n" + dateTime + "\n" + scope + "\n" + sha256Hex(canonicalRequest)
	signingKey := hmac256([]byte("aliyun_v4"+s.cfg.SecretKey), date)
	signingKey = hmac256(signingKey, s.cfg.Region)
	signingKey = hmac256(signingKey, "oss")
	signingKey = hmac256(signingKey, "aliyun_v4_request")
	query.Set("x-oss-signature", hex.EncodeToString(hmac256(signingKey, stringToSign)))
	u.RawQuery = query.Encode()
	return u.String(), nil
}

func uriEscapePath(value string) string {
	parts := strings.Split(strings.Trim(value, "/"), "/")
	for i, part := range parts {
		parts[i] = url.QueryEscape(part)
		parts[i] = strings.ReplaceAll(parts[i], "+", "%20")
	}
	return strings.Join(parts, "/")
}

func (s *aliyunStore) sign(req *http.Request, key string, contentMD5, contentType string) {
	_ = contentMD5
	_ = contentType
	now := time.Now().UTC()
	date := now.Format("20060102")
	dateTime := now.Format("20060102T150405Z")
	req.Header.Set("x-oss-date", dateTime)
	req.Header.Set("x-oss-content-sha256", "UNSIGNED-PAYLOAD")
	canonicalObject := url.QueryEscape(strings.TrimLeft(key, "/"))
	canonicalObject = strings.ReplaceAll(canonicalObject, "+", "%20")
	canonicalObject = strings.ReplaceAll(canonicalObject, "%2F", "/")
	canonicalURI := "/" + s.cfg.Bucket + "/" + canonicalObject
	canonicalHeaders := map[string]string{"x-oss-content-sha256": "UNSIGNED-PAYLOAD", "x-oss-date": dateTime}
	for name, values := range req.Header {
		lower := strings.ToLower(name)
		if lower == "content-type" || lower == "content-md5" || strings.HasPrefix(lower, "x-oss-") {
			canonicalHeaders[lower] = strings.TrimSpace(values[0])
		}
	}
	keys := make([]string, 0, len(canonicalHeaders))
	for name := range canonicalHeaders {
		keys = append(keys, name)
	}
	sort.Strings(keys)
	var headers strings.Builder
	for _, name := range keys {
		headers.WriteString(name + ":" + canonicalHeaders[name] + "\n")
	}
	scope := date + "/" + s.cfg.Region + "/oss/aliyun_v4_request"
	canonicalRequest := req.Method + "\n" + canonicalURI + "\n\n" + headers.String() + "\n\nUNSIGNED-PAYLOAD"
	stringToSign := "OSS4-HMAC-SHA256\n" + dateTime + "\n" + scope + "\n" + sha256Hex(canonicalRequest)
	signatureKey := hmac256([]byte("aliyun_v4"+s.cfg.SecretKey), date)
	signatureKey = hmac256(signatureKey, s.cfg.Region)
	signatureKey = hmac256(signatureKey, "oss")
	signatureKey = hmac256(signatureKey, "aliyun_v4_request")
	signature := hex.EncodeToString(hmac256(signatureKey, stringToSign))
	req.Header.Set("Authorization", "OSS4-HMAC-SHA256 Credential="+s.cfg.AccessKey+"/"+scope+",Signature="+signature)
}

func hmac256(key []byte, value string) []byte {
	h := hmac.New(sha256.New, key)
	_, _ = h.Write([]byte(value))
	return h.Sum(nil)
}

func sha256Hex(value string) string {
	sum := sha256.Sum256([]byte(value))
	return hex.EncodeToString(sum[:])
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
		return responseError("aliyun", "upload", resp)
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
		return responseError("aliyun", "delete", resp)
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
