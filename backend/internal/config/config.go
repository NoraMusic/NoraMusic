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

type Config struct {
	ListenAddr         string
	DatabasePath       string
	DataDir            string
	UpdateManifestPath string
	PublicBaseURL      *url.URL
	InviteDigest       [32]byte
	RegistrationOn     bool
	AccessTTL          time.Duration
	RefreshTTL         time.Duration
	MaxBackupBytes     int64
	InstanceID         string
	DeployMode         string
	AllowLANHTTP       bool
	AdminCIDRs         []netip.Prefix
	TrustedProxyCIDRs  []netip.Prefix
	OSSEncryptionKey   []byte
}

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

func value(key, fallback string) string {
	if v := os.Getenv(key); v != "" {
		return v
	}
	return fallback
}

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

func PublicURL(base *url.URL, segments ...string) string {
	u := *base
	for _, s := range segments {
		u.Path += url.PathEscape(s) + "/"
	}
	u.Path = strings.TrimSuffix(u.Path, "/")
	u.RawPath = u.Path
	return u.String()
}
