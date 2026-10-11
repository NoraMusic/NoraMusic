package objectstorage

import (
	"context"
	"crypto/sha256"
	"encoding/hex"
	"io"
	"net/http"
	"net/http/httptest"
	"net/url"
	"strings"
	"testing"
	"time"
)

// TestKeyAndPublicURL 验证 Key 正确拼接配置前缀并去掉键的首部斜杠，
// PublicURL 对含空格的对象键逐段转义生成正确的公开 URL。
func TestKeyAndPublicURL(t *testing.T) {
	cfg := Config{Prefix: "nora/music"}
	if got := Key(cfg, "/themes/a b.noratheme"); got != "nora/music/themes/a b.noratheme" {
		t.Fatalf("unexpected key %q", got)
	}
	if got := PublicURL("https://cdn.example.com/assets/", "nora/music/a b.apk"); got != "https://cdn.example.com/assets/nora/music/a%20b.apk" {
		t.Fatalf("unexpected URL %q", got)
	}
}

// TestNewTrimsObjectStorageConfig 验证 New 会裁剪各配置字段的首尾空白，
// 阿里云 Store 拿到的是干净可用的 bucket/region/凭证。
func TestNewTrimsObjectStorageConfig(t *testing.T) {
	store, err := New(Config{Provider: "aliyun", Endpoint: " https://oss-cn-hangzhou.aliyuncs.com ", Region: " cn-hangzhou ", Bucket: " nora-music ", AccessKey: " ak ", SecretKey: " sk "}, http.DefaultClient)
	if err != nil {
		t.Fatal(err)
	}
	got := store.(*aliyunStore)
	if got.cfg.Bucket != "nora-music" || got.cfg.Region != "cn-hangzhou" || got.cfg.AccessKey != "ak" || got.cfg.SecretKey != "sk" {
		t.Fatalf("config was not trimmed: %#v", got.cfg)
	}
}

// TestAliyunTemporaryURL 验证阿里云预签名下载 URL：主机名为 bucket 前置域名、
// 路径保留原始对象键，且携带完整的 OSS4-HMAC-SHA256 签名参数与正确的过期秒数。
func TestAliyunTemporaryURL(t *testing.T) {
	store, err := newAliyun(Config{
		Endpoint:  "https://oss-cn-hangzhou.aliyuncs.com",
		Region:    "cn-hangzhou",
		Bucket:    "nora-music",
		AccessKey: "ak",
		SecretKey: "sk",
	}, http.DefaultClient)
	if err != nil {
		t.Fatal(err)
	}
	got, err := store.(*aliyunStore).TemporaryURL("themes/a b.noratheme", time.Hour)
	if err != nil {
		t.Fatal(err)
	}
	u, err := url.Parse(got)
	if err != nil {
		t.Fatal(err)
	}
	if u.Host != "nora-music.oss-cn-hangzhou.aliyuncs.com" || u.Path != "/themes/a b.noratheme" {
		t.Fatalf("unexpected object URL: %s", got)
	}
	query := u.Query()
	if query.Get("x-oss-signature-version") != "OSS4-HMAC-SHA256" ||
		query.Get("x-oss-additional-headers") != "host" ||
		query.Get("x-oss-expires") != "3600" ||
		query.Get("x-oss-credential") == "" ||
		len(query.Get("x-oss-signature")) != 64 {
		t.Fatalf("missing or invalid signature parameters: %s", got)
	}
}

// TestAliyunCustomEndpointUsesCNAMEWithoutBucketPrefix 验证使用自定义 CNAME endpoint 时
// 不额外拼接 bucket 前缀，对象 URL 与临时下载 URL 都保持 CNAME 主机名。
func TestAliyunCustomEndpointUsesCNAMEWithoutBucketPrefix(t *testing.T) {
	store, err := newAliyun(Config{
		Endpoint:  "https://oss.example.com",
		Region:    "cn-hangzhou",
		Bucket:    "nora-music",
		AccessKey: "ak",
		SecretKey: "sk",
	}, http.DefaultClient)
	if err != nil {
		t.Fatal(err)
	}
	got := store.(*aliyunStore)
	if !got.customDomain || got.objectURL("apk/1.0.0/arm64-v8a.apk") != "https://oss.example.com/apk/1.0.0/arm64-v8a.apk" {
		t.Fatalf("unexpected custom endpoint configuration: %#v URL=%s", got, got.objectURL("apk/1.0.0/arm64-v8a.apk"))
	}
	downloadURL, err := got.TemporaryURL("apk/1.0.0/arm64-v8a.apk", time.Hour)
	if err != nil {
		t.Fatal(err)
	}
	parsed, err := url.Parse(downloadURL)
	if err != nil || parsed.Host != "oss.example.com" {
		t.Fatalf("temporary URL did not keep CNAME host: %s", downloadURL)
	}
}

// TestAliyunStorePutHeadDelete 通过 TLS 假服务器验证阿里云 Store 的 Put/Head/Delete
// 全流程：上传校验哈希、Head 返回大小与 SHA-256、Delete 成功，且恰好发出三次请求。
func TestAliyunStorePutHeadDelete(t *testing.T) {
	var seen []string
	ts := httptest.NewTLSServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		seen = append(seen, r.Method+" "+r.URL.Path)
		switch r.Method {
		case http.MethodHead:
			w.Header().Set("Content-Length", "9")
			w.Header().Set("X-Oss-Meta-Sha256", "hash")
		case http.MethodPut:
			_, _ = io.Copy(io.Discard, r.Body)
			w.WriteHeader(http.StatusOK)
		case http.MethodDelete:
			w.WriteHeader(http.StatusNoContent)
		default:
			w.WriteHeader(http.StatusMethodNotAllowed)
		}
	}))
	defer ts.Close()
	store, err := newAliyun(Config{Endpoint: ts.URL, Region: "local", Bucket: "bucket", AccessKey: "ak", SecretKey: "sk"}, ts.Client())
	if err != nil {
		t.Fatal(err)
	}
	sum := sha256.Sum256([]byte("noramusic"))
	hash := hex.EncodeToString(sum[:])
	if err := store.Put(context.Background(), "a.apk", strings.NewReader("noramusic"), 9, "application/octet-stream", hash); err != nil {
		t.Fatal(err)
	}
	obj, err := store.Head(context.Background(), "a.apk")
	if err != nil || obj.Size != 9 || obj.SHA256 == "" {
		t.Fatalf("head: %#v %v", obj, err)
	}
	if err := store.Delete(context.Background(), "a.apk"); err != nil {
		t.Fatal(err)
	}
	if len(seen) != 3 {
		t.Fatalf("requests=%v", seen)
	}
}
