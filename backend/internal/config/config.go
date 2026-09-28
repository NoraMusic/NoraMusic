package config

import (
	"crypto/sha256"
	"errors"
	"net/url"
	"os"
	"path/filepath"
	"strconv"
	"strings"
	"time"
)

type Config struct {
	ListenAddr     string
	DatabasePath   string
	DataDir        string
	PublicBaseURL  *url.URL
	InviteDigest   [32]byte
	RegistrationOn bool
	AccessTTL      time.Duration
	RefreshTTL     time.Duration
	MaxBackupBytes int64
	InstanceID     string
}

func Load() (Config, error) {
	base, err := ValidateBaseURL(os.Getenv("PUBLIC_BASE_URL"))
	if err != nil {
		return Config{}, err
	}
	db := value("DATABASE_PATH", "backend.db")
	limit := int64(16 << 20)
	if raw := os.Getenv("MAX_BACKUP_BYTES"); raw != "" {
		n, err := strconv.ParseInt(raw, 10, 64)
		if err != nil || n < 1 || n > 16<<20 {
			return Config{}, errors.New("invalid MAX_BACKUP_BYTES")
		}
		limit = n
	}
	invite := os.Getenv("REGISTRATION_INVITE_CODE")
	return Config{
		ListenAddr:     value("LISTEN_ADDR", "127.0.0.1:8090"),
		DatabasePath:   db,
		DataDir:        value("DATA_DIR", filepath.Dir(db)),
		PublicBaseURL:  base,
		InviteDigest:   sha256.Sum256([]byte(invite)),
		RegistrationOn: invite != "",
		AccessTTL:      15 * time.Minute,
		RefreshTTL:     30 * 24 * time.Hour,
		MaxBackupBytes: limit,
		InstanceID:     value("SERVER_INSTANCE_ID", "noramusic-local"),
	}, nil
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
