package objectstorage

import (
	"context"
	"errors"
	"io"
	"net/http"
	"net/url"
	"path"
	"strings"
	"time"
)

// ErrNotFound 表示对象存储中不存在指定键的对象。
var ErrNotFound = errors.New("object not found")

// Config 是对象存储的连接与寻址配置，各字段由服务端按供应商（七牛/阿里/腾讯 COS）填充。
type Config struct {
	// Provider 供应商标识：aliyun / tencent / qiniu，空或 none 表示不启用。
	Provider   string
	Endpoint   string
	Region     string
	Bucket     string
	AppID      string
	AccessKey  string
	SecretKey  string
	PublicBase string
	Prefix     string
}

// Object 是 Head 操作返回的对象元数据：键、大小、SHA-256（存于供应商自定义元数据）与 ETag。
type Object struct {
	Key    string
	Size   int64
	SHA256 string
	ETag   string
}

// Store 抽象各对象存储供应商的统一读写接口：上传、查询元数据、删除、
// 拼接公开 URL 与连通性自检。
type Store interface {
	Put(context.Context, string, io.Reader, int64, string, string) error
	Head(context.Context, string) (Object, error)
	Delete(context.Context, string) error
	PublicURL(string) string
	Test(context.Context) error
}

// TemporaryURLer 生成短期有效的下载 URL，避免暴露服务端的对象存储凭证；
// 不支持预签名的供应商继续使用服务端下载接口。
type TemporaryURLer interface {
	TemporaryURL(string, time.Duration) (string, error)
}

// New 按供应商创建 Store：先规范化并裁剪配置字段，Provider 为空或 none 时
// 返回 nil（不启用对象存储），随后分发到阿里 / 腾讯 COS / 七牛的构造函数。
func New(cfg Config, client *http.Client) (Store, error) {
	cfg.Provider = strings.TrimSpace(cfg.Provider)
	cfg.Endpoint = strings.TrimSpace(cfg.Endpoint)
	cfg.Region = strings.TrimSpace(cfg.Region)
	cfg.Bucket = strings.TrimSpace(cfg.Bucket)
	cfg.AppID = strings.TrimSpace(cfg.AppID)
	cfg.AccessKey = strings.TrimSpace(cfg.AccessKey)
	cfg.SecretKey = strings.TrimSpace(cfg.SecretKey)
	cfg.PublicBase = strings.TrimSpace(cfg.PublicBase)
	cfg.Prefix = strings.Trim(cfg.Prefix, "/")
	if cfg.Provider == "none" || cfg.Provider == "" {
		return nil, nil
	}
	if cfg.Bucket == "" || cfg.AccessKey == "" || cfg.SecretKey == "" {
		return nil, errors.New("object storage credentials are required")
	}
	if cfg.PublicBase != "" && PublicURL(cfg.PublicBase, "probe") == "" {
		return nil, errors.New("public object storage base must be an HTTPS URL")
	}
	if client == nil {
		client = http.DefaultClient
	}
	switch cfg.Provider {
	case "aliyun":
		return newAliyun(cfg, client)
	case "tencent":
		return newTencent(cfg, client)
	case "qiniu":
		return newQiniu(cfg, client)
	default:
		return nil, errors.New("unsupported object storage provider")
	}
}

// Key 在对象键左侧去掉斜杠后拼接配置前缀，得到存储内的实际键名。
func Key(cfg Config, key string) string {
	key = strings.TrimLeft(key, "/")
	if cfg.Prefix == "" {
		return key
	}
	return path.Join(cfg.Prefix, key)
}

// PublicURL 以公开域名 base 为前缀拼接对象键并逐段转义，生成最终公开访问 URL；
// base 非纯 HTTPS（含凭证/查询/片段）时返回空串。
func PublicURL(base, key string) string {
	base = strings.TrimRight(strings.TrimSpace(base), "/")
	if base == "" {
		return ""
	}
	u, err := url.Parse(base)
	if err != nil || u.Scheme != "https" || u.Host == "" || u.User != nil || u.RawQuery != "" || u.Fragment != "" {
		return ""
	}
	parts := strings.Split(strings.Trim(key, "/"), "/")
	for _, part := range parts {
		if part != "" {
			basePath := strings.TrimRight(u.EscapedPath(), "/")
			basePath += "/" + url.PathEscape(part)
			u.RawPath = basePath
			decoded, _ := url.PathUnescape(basePath)
			u.Path = decoded
		}
	}
	return u.String()
}
