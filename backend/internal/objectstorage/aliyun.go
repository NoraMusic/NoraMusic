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

// aliyunStore 是阿里云 OSS 的 Store 实现，按 Signature V4 签发请求。
type aliyunStore struct {
	cfg          Config
	client       *http.Client
	endpoint     string
	pathStyle    bool
	customDomain bool
}

// newAliyun 校验并规范化 OSS endpoint（强制 https、自动补协议），从主机名推断
// region，并区分 path-style、原生 oss-*.aliyuncs.com、bucket 前置域名和自定义
// CNAME 四种寻址方式，返回可用的 aliyunStore。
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
	// 自定义 CNAME 域名已绑定到该 bucket，不能再拼接 bucket 名前缀
	// （否则会生成 bucket.custom-domain 这样的错误主机名导致 DNS 解析失败）。
	if !pathStyle && nativeEndpoint && !bucketEndpoint {
		u.Host = cfg.Bucket + "." + u.Host
		base = strings.TrimRight(u.String(), "/")
	}
	return &aliyunStore{cfg: cfg, client: client, endpoint: base, pathStyle: pathStyle, customDomain: customDomain}, nil
}

// objectURL 按寻址方式拼出对象的原始访问 URL：path-style 时把 bucket 放在路径首段。
func (s *aliyunStore) objectURL(key string) string {
	prefix := ""
	if s.pathStyle {
		prefix = s.cfg.Bucket + "/"
	}
	return s.endpoint + "/" + prefix + strings.TrimLeft(key, "/")
}

// PublicURL 返回对象的公开访问 URL：配置了公开域名（如 CDN）时优先使用它，
// 否则回退到 bucket 原始 endpoint。
func (s *aliyunStore) PublicURL(key string) string {
	if s.cfg.PublicBase != "" {
		return PublicURL(s.cfg.PublicBase, Key(s.cfg, key))
	}
	return s.objectURL(Key(s.cfg, key))
}

// TemporaryURL 生成阿里云 OSS Signature V4 预签名 GET URL。
// 这里刻意对源站 endpoint 而不是 PublicBase 签名，因为自定义 CDN 域名
// 可能无法识别 OSS 的鉴权查询参数。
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

// uriEscapePath 按 OSS 规范逐段转义路径：空格编码为 %20，段间斜杠保留。
func uriEscapePath(value string) string {
	parts := strings.Split(strings.Trim(value, "/"), "/")
	for i, part := range parts {
		parts[i] = url.QueryEscape(part)
		parts[i] = strings.ReplaceAll(parts[i], "+", "%20")
	}
	return strings.Join(parts, "/")
}

// sign 为请求附加 OSS Signature V4 Authorization 头：按当前时间构造 scope、
// 规范化请求与四级派生签名密钥；payload 采用 UNSIGNED-PAYLOAD 策略。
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

// hmac256 计算 value 在密钥 key 下的 HMAC-SHA256 摘要。
func hmac256(key []byte, value string) []byte {
	h := hmac.New(sha256.New, key)
	_, _ = h.Write([]byte(value))
	return h.Sum(nil)
}

// sha256Hex 返回 value 的 SHA-256 十六进制摘要。
func sha256Hex(value string) string {
	sum := sha256.Sum256([]byte(value))
	return hex.EncodeToString(sum[:])
}

// Put 上传对象：先整体读取并校验大小与 SHA-256 一致，再以签名 PUT 请求写入，
// 并把哈希放入 X-Oss-Meta-Sha256 自定义元数据供后续 Head 读取。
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

// Head 查询对象元数据（签名 HEAD 请求），404 时经 readHead 返回 ErrNotFound。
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

// Delete 删除对象；对象不存在（404）视为删除成功。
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

// Test 连通性自检：上传测试对象、Head 校验后立即删除，验证凭证与权限可用。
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
