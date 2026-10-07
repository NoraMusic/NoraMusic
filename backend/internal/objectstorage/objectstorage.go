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

var ErrNotFound = errors.New("object not found")

type Config struct {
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

type Object struct {
	Key    string
	Size   int64
	SHA256 string
	ETag   string
}

type Store interface {
	Put(context.Context, string, io.Reader, int64, string, string) error
	Head(context.Context, string) (Object, error)
	Delete(context.Context, string) error
	PublicURL(string) string
	Test(context.Context) error
}

// TemporaryURLer creates a short-lived download URL without exposing the
// server's object-storage credentials. Providers without a compatible
// presigning API continue to use the server download endpoints.
type TemporaryURLer interface {
	TemporaryURL(string, time.Duration) (string, error)
}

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

func Key(cfg Config, key string) string {
	key = strings.TrimLeft(key, "/")
	if cfg.Prefix == "" {
		return key
	}
	return path.Join(cfg.Prefix, key)
}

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
