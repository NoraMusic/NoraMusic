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

// tencentStore 是腾讯云 COS 的 Store 实现，按 q-sign-algorithm=sha1 方案签发请求。
type tencentStore struct {
	cfg      Config
	client   *http.Client
	endpoint string
}

// newTencent 校验并规范化 COS endpoint：未指定时按「bucket-appid.cos.region.myqcloud.com」
// 默认域名规则生成，强制 https；region 为必填项。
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

// objectURL 在 bucket endpoint 后拼接对象键，得到 COS 原始访问 URL。
func (s *tencentStore) objectURL(key string) string {
	return s.endpoint + "/" + strings.TrimLeft(key, "/")
}

// PublicURL 返回对象的公开访问 URL：配置了公开域名（如 CDN）时优先使用它，
// 否则回退到 bucket 原始 endpoint。
func (s *tencentStore) PublicURL(key string) string {
	if s.cfg.PublicBase != "" {
		return PublicURL(s.cfg.PublicBase, Key(s.cfg, key))
	}
	return s.objectURL(Key(s.cfg, key))
}

// hmacHex 计算 value 在密钥 key 下的 HMAC-SHA1 十六进制摘要。
func hmacHex(key, value []byte) string {
	h := hmac.New(sha1.New, key)
	_, _ = h.Write(value)
	return hex.EncodeToString(h.Sum(nil))
}

// sign 为请求附加 COS 兼容签名 Authorization 头：以当前时间前后（-60s/+900s）
// 为有效期，对规范化请求与 stringToSign 两级 HMAC-SHA1 派生签名，仅携带 host 头。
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

// Put 上传对象：先整体读取并校验大小与 SHA-256 一致，再以签名 PUT 请求写入，
// 并把哈希放入 X-Cos-Meta-Sha256 自定义元数据供后续 Head 读取。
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

// Head 查询对象元数据（签名 HEAD 请求），404 时经 readHead 返回 ErrNotFound。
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

// Delete 删除对象；对象不存在（404）视为删除成功。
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

// Test 连通性自检：上传测试对象、Head 校验后立即删除，验证凭证与权限可用。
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
