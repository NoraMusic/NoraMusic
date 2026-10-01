package server

import (
	"context"
	"crypto/aes"
	"crypto/cipher"
	"crypto/hmac"
	"crypto/rand"
	"crypto/sha1"
	"database/sql"
	"encoding/base32"
	"encoding/base64"
	"encoding/binary"
	"fmt"
	"net/http"
	"net/mail"
	"net/url"
	"os"
	"path/filepath"
	"strconv"
	"time"

	"github.com/skip2/go-qrcode"
)

type adminContextKey struct{}
type adminIdentity struct {
	ID, Email, Role, CSRF string
	Token                 []byte
}

func adminCurrent(r *http.Request) adminIdentity {
	a, _ := r.Context().Value(adminContextKey{}).(adminIdentity)
	return a
}
func requireAdmin(r *http.Request, roles ...string) error {
	a := adminCurrent(r)
	for _, v := range roles {
		if a.Role == v {
			return nil
		}
	}
	return fail(403, "ADMIN_PERMISSION_DENIED")
}
func auditTx(tx *sql.Tx, r *http.Request, action, target string) error {
	_, e := tx.ExecContext(r.Context(), `INSERT INTO management_audit VALUES(?,?,?,?,?)`, id("evt_"), adminCurrent(r).ID, action, target, now())
	return e
}
func (s *Server) adminReauthenticate(r *http.Request, password string) error {
	if len(password) < 12 || len(password) > 256 {
		return fail(401, "INVALID_CREDENTIALS")
	}
	if e := s.limitAuth(r, "admin_reauthenticate"); e != nil {
		return e
	}
	var hash string
	e := s.DB.QueryRowContext(r.Context(), `SELECT password_hash FROM users WHERE id=? AND status='active'`, adminCurrent(r).ID).Scan(&hash)
	if e == sql.ErrNoRows || e == nil && !validPassword(hash, password) {
		return fail(401, "INVALID_CREDENTIALS")
	}
	return e
}
func (s *Server) adminLogin(w http.ResponseWriter, r *http.Request) error {
	if e := s.limitAuth(r, "admin_login"); e != nil {
		return e
	}
	var in struct {
		Email    string `json:"email"`
		Password string `json:"password"`
	}
	if e := decode(r, &in); e != nil {
		return e
	}
	if len(in.Password) < 12 || len(in.Password) > 256 {
		return fail(401, "INVALID_CREDENTIALS")
	}
	var uid, email, hash string
	e := s.DB.QueryRowContext(r.Context(), `SELECT u.id,u.email,u.password_hash FROM users u JOIN admin_grants g ON g.user_id=u.id WHERE u.email=? AND u.status='active'`, normalizedEmail(in.Email)).Scan(&uid, &email, &hash)
	if e == sql.ErrNoRows || e == nil && !validPassword(hash, in.Password) {
		return fail(401, "INVALID_CREDENTIALS")
	}
	if e != nil {
		return e
	}
	var count int
	if e = s.DB.QueryRowContext(r.Context(), `SELECT count(*) FROM admin_totp WHERE user_id=?`, uid).Scan(&count); e != nil {
		return e
	}
	p, e := s.securityPolicy()
	if e != nil {
		return e
	}
	if count > 0 || p.RequireMFA {
		return s.adminChallenge(w, r, uid, email, count == 0)
	}
	return s.issueAdmin(w, r, uid, false)
}

// adminCount returns the number of administrators configured for the new
// console. Legacy admins are intentionally excluded: migration 002 deactivates
// them and only admin_grants authorize the new console. Disabled administrators
// still count so the one-time registration endpoint cannot be reopened by
// disabling the last owner.
func (s *Server) adminCount(ctx context.Context) (int, error) {
	var count int
	err := s.DB.QueryRowContext(ctx, `SELECT count(*) FROM admin_grants g JOIN users u ON u.id=g.user_id`).Scan(&count)
	return count, err
}

func (s *Server) adminBootstrap(w http.ResponseWriter, r *http.Request) error {
	count, err := s.adminCount(r.Context())
	if err != nil {
		return err
	}
	respond(w, r, 200, map[string]any{"setupRequired": count == 0})
	return nil
}

// createAdminChallenge creates a one-time MFA enrollment/login challenge and
// returns the otpauth URI plus a self-contained QR image for authenticator apps.
func (s *Server) createAdminChallenge(ctx context.Context, uid, email string, enroll bool) (map[string]any, error) {
	token := sessionToken()
	var sealed []byte
	out := map[string]any{"challenge": token, "enroll": enroll, "expiresIn": 300}
	if enroll {
		raw := make([]byte, 20)
		if _, err := rand.Read(raw); err != nil {
			return nil, err
		}
		var err error
		sealed, err = s.sealSecret(raw)
		if err != nil {
			return nil, err
		}
		secret := base32.StdEncoding.WithPadding(base32.NoPadding).EncodeToString(raw)
		otpauth := "otpauth://totp/" + url.PathEscape("NoraMusic:"+email) + "?issuer=NoraMusic&algorithm=SHA1&digits=6&period=30&secret=" + secret
		png, err := qrcode.Encode(otpauth, qrcode.Medium, 256)
		if err != nil {
			return nil, err
		}
		out["secret"] = secret
		out["otpauthUri"] = otpauth
		out["qrCode"] = "data:image/png;base64," + base64.StdEncoding.EncodeToString(png)
	}
	_, err := s.DB.ExecContext(ctx, `INSERT INTO admin_challenges VALUES(?,?,?,?,0)`, digest(token), uid, sealed, now()+300000)
	if err != nil {
		return nil, err
	}
	return out, nil
}

func (s *Server) adminRegister(w http.ResponseWriter, r *http.Request) error {
	if err := s.limitAuth(r, "admin_register"); err != nil {
		return err
	}
	var in struct {
		Email    string `json:"email"`
		Password string `json:"password"`
		BindMFA  bool   `json:"bindMfa"`
	}
	if err := decode(r, &in); err != nil {
		return err
	}
	in.Email = normalizedEmail(in.Email)
	addr, err := mail.ParseAddress(in.Email)
	if err != nil || addr.Address != in.Email || len(in.Email) > 254 || len(in.Password) < 12 || len(in.Password) > 256 {
		return fail(400, "INVALID_ADMIN_REGISTRATION")
	}
	hash := passwordHash(in.Password)
	uid := id("usr_")
	err = txDo(r.Context(), s.DB, func(tx *sql.Tx) error {
		var admins int
		if err := tx.QueryRowContext(r.Context(), `SELECT count(*) FROM admin_grants g JOIN users u ON u.id=g.user_id`).Scan(&admins); err != nil {
			return err
		}
		if admins > 0 {
			return fail(409, "ADMIN_ALREADY_INITIALIZED")
		}
		var existing int
		if err := tx.QueryRowContext(r.Context(), `SELECT count(*) FROM users WHERE email=?`, in.Email).Scan(&existing); err != nil {
			return err
		}
		if existing > 0 {
			return fail(409, "EMAIL_EXISTS")
		}
		if _, err := tx.ExecContext(r.Context(), `INSERT INTO users(id,email,password_hash,role,status,created_at,updated_at) VALUES(?,?,?,'admin','active',?,?)`, uid, in.Email, hash, now(), now()); err != nil {
			return err
		}
		_, err := tx.ExecContext(r.Context(), `INSERT INTO admin_grants(user_id,role) VALUES(?,'owner')`, uid)
		return err
	})
	if err != nil {
		return err
	}
	if in.BindMFA {
		challenge, err := s.createAdminChallenge(r.Context(), uid, in.Email, true)
		if err != nil {
			return err
		}
		challenge["registered"] = true
		respond(w, r, 201, challenge)
		return nil
	}
	if p, err := s.securityPolicy(); err != nil {
		return err
	} else if p.RequireMFA {
		respond(w, r, 201, map[string]any{"registered": true, "requiresMFA": true})
		return nil
	}
	return s.issueAdmin(w, r, uid, false)
}
func (s *Server) secretCipher() (cipher.AEAD, error) {
	s.policyMu.Lock()
	defer s.policyMu.Unlock()
	if e := os.MkdirAll(s.Config.DataDir, 0700); e != nil {
		return nil, e
	}
	name := filepath.Join(s.Config.DataDir, "admin-mfa.key")
	key, e := os.ReadFile(name)
	if os.IsNotExist(e) {
		key = make([]byte, 32)
		if _, e = rand.Read(key); e != nil {
			return nil, e
		}
		f, err := os.OpenFile(name, os.O_WRONLY|os.O_CREATE|os.O_EXCL, 0600)
		if err != nil {
			key, e = os.ReadFile(name)
		} else {
			_, e = f.Write(key)
			closeErr := f.Close()
			if e == nil {
				e = closeErr
			}
		}
	}
	if e != nil {
		return nil, e
	}
	block, e := aes.NewCipher(key)
	if e != nil {
		return nil, e
	}
	return cipher.NewGCM(block)
}
func (s *Server) sealSecret(raw []byte) ([]byte, error) {
	g, e := s.secretCipher()
	if e != nil {
		return nil, e
	}
	n := make([]byte, g.NonceSize())
	if _, e = rand.Read(n); e != nil {
		return nil, e
	}
	return g.Seal(n, n, raw, []byte("NoraMusic admin TOTP")), nil
}
func (s *Server) openSecret(raw []byte) ([]byte, error) {
	g, e := s.secretCipher()
	if e != nil {
		return nil, e
	}
	if len(raw) < g.NonceSize() {
		return nil, fmt.Errorf("invalid MFA secret")
	}
	return g.Open(nil, raw[:g.NonceSize()], raw[g.NonceSize():], []byte("NoraMusic admin TOTP"))
}
func (s *Server) adminChallenge(w http.ResponseWriter, r *http.Request, uid, email string, enroll bool) error {
	out, e := s.createAdminChallenge(r.Context(), uid, email, enroll)
	if e != nil {
		return e
	}
	respond(w, r, 200, out)
	return nil
}
func totpCounter(secret []byte, code string, at int64, last int64) (int64, bool) {
	if len(code) != 6 {
		return 0, false
	}
	if _, e := strconv.Atoi(code); e != nil {
		return 0, false
	}
	for delta := int64(-1); delta <= 1; delta++ {
		counter := at/30 + delta
		if counter <= last || counter < 0 {
			continue
		}
		b := make([]byte, 8)
		binary.BigEndian.PutUint64(b, uint64(counter))
		h := hmac.New(sha1.New, secret)
		h.Write(b)
		sum := h.Sum(nil)
		o := sum[len(sum)-1] & 15
		n := binary.BigEndian.Uint32(sum[o:o+4]) & 0x7fffffff
		if hmac.Equal([]byte(fmt.Sprintf("%06d", n%1000000)), []byte(code)) {
			return counter, true
		}
	}
	return 0, false
}
func (s *Server) adminVerifyMFA(w http.ResponseWriter, r *http.Request) error {
	if e := s.limitAuth(r, "admin_mfa"); e != nil {
		return e
	}
	var in struct {
		Challenge string `json:"challenge"`
		Code      string `json:"code"`
	}
	if e := decode(r, &in); e != nil {
		return e
	}
	var uid string
	var pending, encrypted []byte
	var expiry, last int64
	var attempts int
	e := s.DB.QueryRowContext(r.Context(), `SELECT c.user_id,c.pending_secret,c.expires_at,c.attempts FROM admin_challenges c JOIN users u ON u.id=c.user_id JOIN admin_grants g ON g.user_id=u.id WHERE c.token_hash=? AND u.status='active'`, digest(in.Challenge)).Scan(&uid, &pending, &expiry, &attempts)
	if e == sql.ErrNoRows || e == nil && (expiry < now() || attempts >= 5) {
		return fail(401, "INVALID_MFA_CHALLENGE")
	}
	if e != nil {
		return e
	}
	_, e = s.DB.ExecContext(r.Context(), `UPDATE admin_challenges SET attempts=attempts+1 WHERE token_hash=?`, digest(in.Challenge))
	if e != nil {
		return e
	}
	last = -1
	encrypted = pending
	if len(pending) == 0 {
		if e = s.DB.QueryRowContext(r.Context(), `SELECT secret,last_counter FROM admin_totp WHERE user_id=?`, uid).Scan(&encrypted, &last); e != nil {
			return e
		}
	}
	raw, e := s.openSecret(encrypted)
	if e != nil {
		return e
	}
	counter, valid := totpCounter(raw, in.Code, time.Now().Unix(), last)
	if !valid {
		return fail(401, "INVALID_MFA_CODE")
	}
	e = txDo(r.Context(), s.DB, func(tx *sql.Tx) error {
		result, e := tx.ExecContext(r.Context(), `DELETE FROM admin_challenges WHERE token_hash=? AND attempts<=5 AND expires_at>=?`, digest(in.Challenge), now())
		if e != nil {
			return e
		}
		n, _ := result.RowsAffected()
		if n != 1 {
			return fail(401, "INVALID_MFA_CHALLENGE")
		}
		if len(pending) > 0 {
			_, e = tx.ExecContext(r.Context(), `INSERT INTO admin_totp VALUES(?,?,?)`, uid, pending, counter)
		} else {
			result, e = tx.ExecContext(r.Context(), `UPDATE admin_totp SET last_counter=? WHERE user_id=? AND last_counter<?`, counter, uid, counter)
			if e == nil {
				n, _ = result.RowsAffected()
				if n != 1 {
					return fail(401, "MFA_REPLAY")
				}
			}
		}
		return e
	})
	if e != nil {
		return e
	}
	return s.issueAdmin(w, r, uid, true)
}
func (s *Server) issueAdmin(w http.ResponseWriter, r *http.Request, uid string, mfa bool) error {
	token, csrf := sessionToken(), sessionToken()
	_, e := s.DB.ExecContext(r.Context(), `INSERT INTO admin_web_sessions VALUES(?,?,?,?,?,?,?)`, digest(token), uid, csrf, now(), now(), now()+8*time.Hour.Milliseconds(), mfa)
	if e != nil {
		return e
	}
	http.SetCookie(w, &http.Cookie{Name: "nora_admin", Value: token, Path: s.adminCookiePath(), HttpOnly: true, Secure: s.secureRequest(r), SameSite: http.SameSiteStrictMode, MaxAge: 28800})
	respond(w, r, 200, map[string]any{"authenticated": true})
	return nil
}
func (s *Server) authorizeAdmin(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		c, e := r.Cookie("nora_admin")
		if e != nil || len(c.Value) > 128 {
			writeError(w, r, fail(401, "ADMIN_LOGIN_REQUIRED"))
			return
		}
		var a adminIdentity
		var expiry, last int64
		var mfa bool
		a.Token = digest(c.Value)
		e = s.DB.QueryRowContext(r.Context(), `SELECT u.id,u.email,g.role,s.csrf,s.expires_at,s.last_seen,s.mfa FROM admin_web_sessions s JOIN users u ON u.id=s.user_id JOIN admin_grants g ON g.user_id=u.id WHERE s.token_hash=? AND u.status='active'`, a.Token).Scan(&a.ID, &a.Email, &a.Role, &a.CSRF, &expiry, &last, &mfa)
		if e == sql.ErrNoRows || e == nil && (expiry < now() || last < now()-30*time.Minute.Milliseconds()) {
			writeError(w, r, fail(401, "ADMIN_LOGIN_REQUIRED"))
			return
		}
		if e != nil {
			writeError(w, r, e)
			return
		}
		p, e := s.securityPolicy()
		if e != nil {
			writeError(w, r, e)
			return
		}
		if p.RequireMFA && !mfa {
			writeError(w, r, fail(401, "MFA_REQUIRED"))
			return
		}
		if r.Method != "GET" && r.Method != "HEAD" && !csrfEqual(a.CSRF, r.Header.Get("X-CSRF-Token")) {
			writeError(w, r, fail(403, "CSRF_REQUIRED"))
			return
		}
		if _, e = s.DB.ExecContext(r.Context(), `UPDATE admin_web_sessions SET last_seen=? WHERE token_hash=?`, now(), a.Token); e != nil {
			writeError(w, r, e)
			return
		}
		next.ServeHTTP(w, r.WithContext(context.WithValue(r.Context(), adminContextKey{}, a)))
	})
}
func (s *Server) adminSession(w http.ResponseWriter, r *http.Request) error {
	a := adminCurrent(r)
	respond(w, r, 200, map[string]string{"email": a.Email, "role": a.Role, "csrfToken": a.CSRF})
	return nil
}
func (s *Server) adminLogout(w http.ResponseWriter, r *http.Request) error {
	_, e := s.DB.ExecContext(r.Context(), `DELETE FROM admin_web_sessions WHERE token_hash=?`, adminCurrent(r).Token)
	if e != nil {
		return e
	}
	http.SetCookie(w, &http.Cookie{Name: "nora_admin", Value: "", Path: s.adminCookiePath(), HttpOnly: true, Secure: s.secureRequest(r), SameSite: http.SameSiteStrictMode, MaxAge: -1})
	respond(w, r, 200, map[string]bool{"loggedOut": true})
	return nil
}
func (s *Server) adminMFASetup(w http.ResponseWriter, r *http.Request) error {
	var in struct {
		Password string `json:"password"`
	}
	if e := decode(r, &in); e != nil {
		return e
	}
	if e := s.adminReauthenticate(r, in.Password); e != nil {
		return e
	}
	a := adminCurrent(r)
	var count int
	if e := s.DB.QueryRowContext(r.Context(), `SELECT count(*) FROM admin_totp WHERE user_id=?`, a.ID).Scan(&count); e != nil {
		return e
	}
	if count > 0 {
		return fail(409, "MFA_ALREADY_ENROLLED")
	}
	return s.adminChallenge(w, r, a.ID, a.Email, true)
}

func (s *Server) adminCookiePath() string {
	if s.Config.PublicBaseURL != nil {
		return s.Config.PublicBaseURL.Path + "admin/"
	}
	return "/admin/"
}
