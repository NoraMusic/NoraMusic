package config

import (
	"crypto/sha256"
	"errors"
	"net/netip"
	"net/url"
	"os"
	"path/filepath"
	"strconv"
	"strings"
	"time"
)

// Config 保存后端进程的全部运行时配置，由 Load 从环境变量解析并校验而来。
type Config struct {
	// ListenAddr: HTTP 监听地址，来自 LISTEN_ADDR。
	ListenAddr string
	// DatabasePath: SQLite 数据库文件路径，来自 DATABASE_PATH。
	DatabasePath string
	// DataDir: 服务端数据根目录（更新包等），来自 DATA_DIR，默认为数据库文件所在目录。
	DataDir string
	// UpdateManifestPath: 更新清单 JSON 路径，来自 NORA_UPDATE_MANIFEST。
	UpdateManifestPath string
	// PublicBaseURL: 对外访问的基础 HTTPS（或经 LAN 授权的 HTTP）URL，来自 PUBLIC_BASE_URL。
	PublicBaseURL *url.URL
	// InviteDigest: 注册邀请码 REGISTRATION_INVITE_CODE 的 SHA-256 摘要，不保存明文。
	InviteDigest [32]byte
	// RegistrationOn: 是否开放注册（配置了邀请码即为 true）。
	RegistrationOn bool
	// AccessTTL / RefreshTTL: 访问令牌与刷新令牌的有效期。
	AccessTTL  time.Duration
	RefreshTTL time.Duration
	// MaxBackupBytes: 单次云备份允许的最大字节数，来自 MAX_BACKUP_BYTES，上限 16 MiB。
	MaxBackupBytes int64
	// InstanceID: 服务器实例标识，来自 SERVER_INSTANCE_ID，用于多实例场景区分。
	InstanceID string
	// DeployMode: 部署模式，仅允许 public（公网）或 lan（局域网），来自 NORA_DEPLOY_MODE。
	DeployMode string
	// AllowLANHTTP: 是否允许在 LAN 模式下使用明文 HTTP，来自 ALLOW_LAN_HTTP。
	AllowLANHTTP bool
	// AdminCIDRs: 允许访问管理后台的网段白名单，来自 ADMIN_ALLOWED_CIDRS。
	AdminCIDRs []netip.Prefix
	// TrustedProxyCIDRs: 可信反向代理网段，仅这些来源的转发头会被采信，来自 TRUSTED_PROXY_CIDRS。
	TrustedProxyCIDRs []netip.Prefix
	// OSSEncryptionKey: 对象存储凭证落库前的加密密钥，必须恰好 32 字节，来自 NORA_OSS_ENCRYPTION_KEY。
	OSSEncryptionKey []byte
}

// Load 从环境变量读取全部配置项并逐项校验（部署模式、LAN HTTP、基础 URL、
// 备份大小、CIDR 白名单、OSS 加密密钥长度），返回可用的 Config 或首个校验错误。
func Load() (Config, error) {
	mode := value("NORA_DEPLOY_MODE", "public")
	if mode != "public" && mode != "lan" {
		return Config{}, errors.New("NORA_DEPLOY_MODE must be public or lan")
	}
	allowHTTP := os.Getenv("ALLOW_LAN_HTTP") == "true"
	if allowHTTP && mode != "lan" {
		return Config{}, errors.New("ALLOW_LAN_HTTP requires lan deployment")
	}
	base, err := ValidateDeploymentURL(os.Getenv("PUBLIC_BASE_URL"), allowHTTP)
	if err != nil {
		return Config{}, err
	}
	db := value("DATABASE_PATH", "backend.db")
	dataDir := value("DATA_DIR", filepath.Dir(db))
	manifestPath := os.Getenv("NORA_UPDATE_MANIFEST")
	if manifestPath == "" {
		manifestPath = filepath.Join(dataDir, "releases", "manifest.json")
	}
	limit := int64(16 << 20)
	if raw := os.Getenv("MAX_BACKUP_BYTES"); raw != "" {
		n, err := strconv.ParseInt(raw, 10, 64)
		if err != nil || n < 1 || n > 16<<20 {
			return Config{}, errors.New("invalid MAX_BACKUP_BYTES")
		}
		limit = n
	}
	invite := os.Getenv("REGISTRATION_INVITE_CODE")
	adminCIDRs, err := ParseCIDRs(value("ADMIN_ALLOWED_CIDRS", "127.0.0.0/8,::1/128"))
	if err != nil {
		return Config{}, err
	}
	proxies, err := ParseCIDRs(os.Getenv("TRUSTED_PROXY_CIDRS"))
	if err != nil {
		return Config{}, err
	}
	var ossKey []byte
	if raw := os.Getenv("NORA_OSS_ENCRYPTION_KEY"); raw != "" {
		ossKey = []byte(raw)
		if len(ossKey) != 32 {
			return Config{}, errors.New("NORA_OSS_ENCRYPTION_KEY must be exactly 32 bytes")
		}
	}
	return Config{
		DeployMode: mode, AllowLANHTTP: allowHTTP, AdminCIDRs: adminCIDRs, TrustedProxyCIDRs: proxies,
		ListenAddr:         value("LISTEN_ADDR", "127.0.0.1:8090"),
		DatabasePath:       db,
		DataDir:            dataDir,
		UpdateManifestPath: manifestPath,
		PublicBaseURL:      base,
		InviteDigest:       sha256.Sum256([]byte(invite)),
		RegistrationOn:     invite != "",
		AccessTTL:          15 * time.Minute,
		RefreshTTL:         30 * 24 * time.Hour,
		MaxBackupBytes:     limit,
		InstanceID:         value("SERVER_INSTANCE_ID", "noramusic-local"),
		OSSEncryptionKey:   ossKey,
	}, nil
}

// ParseCIDRs 将逗号分隔的 CIDR 字符串解析为网段前缀列表，跳过空项并统一掩码；
// 任一项非法时返回错误。
func ParseCIDRs(raw string) ([]netip.Prefix, error) {
	var out []netip.Prefix
	for _, item := range strings.Split(raw, ",") {
		if strings.TrimSpace(item) == "" {
			continue
		}
		p, err := netip.ParsePrefix(strings.TrimSpace(item))
		if err != nil {
			return nil, errors.New("invalid CIDR configuration")
		}
		out = append(out, p.Masked())
	}
	return out, nil
}

// ValidateDeploymentURL 校验部署级基础 URL：HTTPS 直接走 ValidateBaseURL；
// 明文 HTTP 仅允许在显式开启 LAN 授权（allowHTTP）且主机为私网或回环 IP 字面量时通过，
// 校验通过后恢复为 http 方案返回。
func ValidateDeploymentURL(raw string, allowHTTP bool) (*url.URL, error) {
	if !strings.HasPrefix(raw, "http://") {
		return ValidateBaseURL(raw)
	}
	if !allowHTTP {
		return nil, errors.New("HTTP requires explicit LAN authorization")
	}
	u, err := url.Parse(raw)
	if err != nil {
		return nil, err
	}
	addr, e := netip.ParseAddr(u.Hostname())
	if e != nil || !(addr.IsPrivate() || addr.IsLoopback()) {
		return nil, errors.New("LAN HTTP base URL requires a private or loopback IP literal")
	}
	u.Scheme = "https"
	checked, err := ValidateBaseURL(u.String())
	if err != nil {
		return nil, err
	}
	checked.Scheme = "http"
	return checked, nil
}

// value 读取环境变量 key，为空时回退到 fallback 默认值。
func value(key, fallback string) string {
	if v := os.Getenv(key); v != "" {
		return v
	}
	return fallback
}

// ValidateBaseURL 要求 PUBLIC_BASE_URL 为不含凭证、查询串和片段的绝对 HTTPS URL，
// 并拒绝路径中出现空段、反斜杠、点/点点目录段及其转义形式，防止路径穿越；
// 通过后规范化为以单个斜杠结尾的路径。
func ValidateBaseURL(raw string) (*url.URL, error) {
	if raw == "" {
		return nil, errors.New("PUBLIC_BASE_URL is required")
	}
	u, err := url.Parse(raw)
	if err != nil || u.Scheme != "https" || u.Hostname() == "" || u.User != nil || u.RawQuery != "" || u.Fragment != "" {
		return nil, errors.New("PUBLIC_BASE_URL must be an absolute HTTPS URL without credentials, query or fragment")
	}
	escaped := u.EscapedPath()
	if strings.Contains(escaped, "//") || strings.ContainsAny(escaped, "\\") || strings.Contains(strings.ToLower(escaped), "%2f") || strings.Contains(strings.ToLower(escaped), "%5c") {
		return nil, errors.New("invalid PUBLIC_BASE_URL path")
	}
	for _, segment := range strings.Split(escaped, "/") {
		if segment == "." || segment == ".." || strings.Contains(strings.ToLower(segment), "%2e") {
			return nil, errors.New("invalid PUBLIC_BASE_URL path")
		}
	}
	u.Path = strings.TrimRight(u.Path, "/") + "/"
	u.RawPath = ""
	return u, nil
}

// PublicURL 在基础 URL 后逐段追加并转义路径片段，拼出对外的公开资源 URL。
func PublicURL(base *url.URL, segments ...string) string {
	u := *base
	for _, s := range segments {
		u.Path += url.PathEscape(s) + "/"
	}
	u.Path = strings.TrimSuffix(u.Path, "/")
	u.RawPath = u.Path
	return u.String()
}
