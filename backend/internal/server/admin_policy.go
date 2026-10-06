package server

import (
	"crypto/subtle"
	"database/sql"
	"encoding/json"
	"github.com/mynora/noramusic/backend/internal/config"
	"net"
	"net/http"
	"net/netip"
	"strings"
)

type SecurityPolicy struct {
	Revision      int    `json:"revision"`
	ThemesEnabled bool   `json:"themesEnabled"`
	ThemeAccess   string `json:"themeAccess"`
	OfflinePolicy string `json:"offlinePolicy"`
	MaxThemeMiB   int64  `json:"maxThemeMiB"`
	RequireMFA    bool   `json:"requireMfa"`
	Registration  string `json:"registration"`
}

func (s *Server) securityPolicy() (SecurityPolicy, error) {
	p := SecurityPolicy{Revision: 1, ThemesEnabled: true, ThemeAccess: "login", OfflinePolicy: "allow", MaxThemeMiB: 32, Registration: "closed"}
	if s.Config.RegistrationOn {
		p.Registration = "invite"
	}
	if s.Config.DeployMode == "lan" {
		p.ThemeAccess = "anonymous"
		p.MaxThemeMiB = 64
	}
	var raw string
	var revision int
	err := s.DB.QueryRow("SELECT revision,document FROM instance_policy WHERE id=1").Scan(&revision, &raw)
	if err == nil {
		if e := json.Unmarshal([]byte(raw), &p); e != nil {
			return p, e
		}
		p.Revision = revision
	} else if err != sql.ErrNoRows {
		return p, err
	}
	if s.Config.DeployMode != "lan" {
		p.RequireMFA = true
	}
	return p, nil
}
func includes(prefixes []netip.Prefix, ip netip.Addr) bool {
	for _, p := range prefixes {
		if p.Contains(ip.Unmap()) {
			return true
		}
	}
	return false
}
func (s *Server) requestSource(r *http.Request) netip.Addr {
	host, _, e := net.SplitHostPort(r.RemoteAddr)
	if e != nil {
		host = r.RemoteAddr
	}
	ip, _ := netip.ParseAddr(host)
	if includes(s.Config.TrustedProxyCIDRs, ip) {
		if forwarded, e := netip.ParseAddr(r.Header.Get("X-Real-IP")); e == nil {
			return forwarded.Unmap()
		}
	}
	return ip.Unmap()
}
func (s *Server) secureRequest(r *http.Request) bool {
	if r.TLS != nil {
		return true
	}
	host, _, _ := net.SplitHostPort(r.RemoteAddr)
	ip, _ := netip.ParseAddr(host)
	return includes(s.Config.TrustedProxyCIDRs, ip) && r.Header.Get("X-Forwarded-Proto") == "https"
}
func (s *Server) adminNetwork(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		prefixes := s.Config.AdminCIDRs
		if len(prefixes) == 0 {
			prefixes, _ = config.ParseCIDRs("127.0.0.0/8,::1/128")
		}
		if !includes(prefixes, s.requestSource(r)) {
			writeError(w, r, fail(403, "ADMIN_NETWORK_DENIED"))
			return
		}
		if !s.secureRequest(r) && !(s.Config.DeployMode == "lan" && s.Config.AllowLANHTTP && (s.requestSource(r).IsPrivate() || s.requestSource(r).IsLoopback())) {
			writeError(w, r, fail(403, "HTTPS_REQUIRED"))
			return
		}
		if r.Method != "GET" && r.Method != "HEAD" {
			origin := r.Header.Get("Origin")
			if origin != "" {
				scheme := "http"
				if s.secureRequest(r) {
					scheme = "https"
				}
				expected := scheme + "://" + r.Host
				configured := s.Config.PublicBaseURL
				if origin != expected && (configured == nil || origin != configured.Scheme+"://"+configured.Host) {
					writeError(w, r, fail(403, "ORIGIN_DENIED"))
					return
				}
			} else {
				writeError(w, r, fail(403, "ORIGIN_REQUIRED"))
				return
			}
		}
		w.Header().Set("Cache-Control", "no-store")
		next.ServeHTTP(w, r)
	})
}
func (s *Server) capabilities(w http.ResponseWriter, r *http.Request) error {
	p, e := s.securityPolicy()
	if e != nil {
		return e
	}
	store, _ := s.currentObjectStorage()
	respond(w, r, 200, map[string]any{"service": "noramusic", "apiVersion": "v1", "serverInstanceId": s.Config.InstanceID, "objectStorage": map[string]any{"enabled": store != nil, "directDownloads": store != nil}, "themes": map[string]any{"enabled": p.ThemesEnabled, "access": p.ThemeAccess, "offlinePolicy": p.OfflinePolicy, "scriptsAllowed": false, "schemaVersions": []int{2}, "maxBytes": p.MaxThemeMiB << 20}, "fonts": map[string]any{"enabled": p.ThemesEnabled, "access": p.ThemeAccess, "maxBytes": maxFontBytes}})
	return nil
}
func (s *Server) themeAccess(next handler) handler {
	return func(w http.ResponseWriter, r *http.Request) error {
		p, e := s.securityPolicy()
		if e != nil {
			return e
		}
		if !p.ThemesEnabled {
			return fail(503, "THEMES_DISABLED")
		}
		if p.ThemeAccess == "login" {
			var result error
			s.authorize(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) { result = next(w, r) })).ServeHTTP(w, r)
			return result
		}
		return next(w, r)
	}
}
func (s *Server) adminGetSettings(w http.ResponseWriter, r *http.Request) error {
	p, e := s.securityPolicy()
	if e != nil {
		return e
	}
	respond(w, r, 200, map[string]any{"policy": p, "deployment": map[string]any{"mode": s.Config.DeployMode, "allowLanHttp": s.Config.AllowLANHTTP, "adminCidrs": s.Config.AdminCIDRs, "trustedProxyCidrs": s.Config.TrustedProxyCIDRs, "source": "deployment environment (restart required)"}})
	return nil
}
func (s *Server) adminUpdateSettings(w http.ResponseWriter, r *http.Request) error {
	if e := requireAdmin(r, "owner"); e != nil {
		return e
	}
	var input struct {
		Policy   SecurityPolicy `json:"policy"`
		Password string         `json:"password"`
	}
	if e := decode(r, &input); e != nil {
		return e
	}
	if e := s.adminReauthenticate(r, input.Password); e != nil {
		return e
	}
	p := input.Policy
	if (p.ThemeAccess != "login" && p.ThemeAccess != "anonymous") || (p.OfflinePolicy != "allow" && p.OfflinePolicy != "strict") || p.MaxThemeMiB < 1 || p.MaxThemeMiB > 128 || (p.Registration != "closed" && p.Registration != "invite") {
		return fail(400, "INVALID_POLICY")
	}
	if p.Registration == "invite" && !s.Config.RegistrationOn {
		return fail(400, "INVITE_NOT_CONFIGURED")
	}
	s.policyMu.Lock()
	defer s.policyMu.Unlock()
	old, e := s.securityPolicy()
	if e != nil {
		return e
	}
	if p.Revision != old.Revision {
		return fail(409, "POLICY_CONFLICT")
	}
	if !p.RequireMFA && s.Config.DeployMode != "lan" {
		return fail(400, "MFA_REQUIRED")
	}
	if p.RequireMFA {
		var missing int
		if e = s.DB.QueryRowContext(r.Context(), `SELECT count(*) FROM admin_grants g JOIN users u ON u.id=g.user_id LEFT JOIN admin_totp m ON m.user_id=g.user_id WHERE u.status='active' AND m.user_id IS NULL`).Scan(&missing); e != nil {
			return e
		}
		if missing > 0 {
			return fail(409, "MFA_ENROLLMENT_REQUIRED")
		}
	}
	p.Revision++
	raw, _ := json.Marshal(p)
	e = txDo(r.Context(), s.DB, func(tx *sql.Tx) error {
		if _, e := tx.ExecContext(r.Context(), `INSERT INTO instance_policy VALUES(1,?,?) ON CONFLICT(id) DO UPDATE SET revision=excluded.revision,document=excluded.document`, p.Revision, string(raw)); e != nil {
			return e
		}
		return auditTx(tx, r, "settings.update", "instance")
	})
	if e != nil {
		return e
	}
	respond(w, r, 200, p)
	return nil
}
func csrfEqual(a, b string) bool {
	return len(a) > 0 && subtle.ConstantTimeCompare([]byte(a), []byte(b)) == 1
}
func normalizedEmail(v string) string { return strings.ToLower(strings.TrimSpace(v)) }
