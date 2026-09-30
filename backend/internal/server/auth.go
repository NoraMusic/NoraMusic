package server

import (
	"context"
	"crypto/rand"
	"crypto/sha256"
	"crypto/subtle"
	"database/sql"
	"encoding/base64"
	"errors"
	"net/http"
	"net/mail"
	"strings"
	"time"

	"golang.org/x/crypto/argon2"
)

type principal struct {
	UserID    string
	SessionID string
	Role      string
	Email     string
}

type principalKey struct{}

func current(r *http.Request) principal {
	p, _ := r.Context().Value(principalKey{}).(principal)
	return p
}

func passwordHash(password string) string {
	salt := make([]byte, 16)
	if _, err := rand.Read(salt); err != nil {
		panic(err)
	}
	key := argon2.IDKey([]byte(password), salt, 2, 64*1024, 2, 32)
	return base64.RawStdEncoding.EncodeToString(salt) + "." + base64.RawStdEncoding.EncodeToString(key)
}

func validPassword(hash, password string) bool {
	parts := strings.Split(hash, ".")
	if len(parts) != 2 {
		return false
	}
	salt, err1 := base64.RawStdEncoding.DecodeString(parts[0])
	expected, err2 := base64.RawStdEncoding.DecodeString(parts[1])
	if err1 != nil || err2 != nil || len(salt) != 16 || len(expected) != 32 {
		return false
	}
	actual := argon2.IDKey([]byte(password), salt, 2, 64*1024, 2, 32)
	return subtle.ConstantTimeCompare(actual, expected) == 1
}

func sessionToken() string {
	buf := make([]byte, 32)
	if _, err := rand.Read(buf); err != nil {
		panic(err)
	}
	return base64.RawURLEncoding.EncodeToString(buf)
}

func (s *Server) issueSession(ctx context.Context, tx *sql.Tx, userID string) (map[string]any, error) {
	access, refresh := sessionToken(), sessionToken()
	at, rt := now()+s.Config.AccessTTL.Milliseconds(), now()+s.Config.RefreshTTL.Milliseconds()
	sid := id("ses_")
	_, err := tx.ExecContext(ctx, `INSERT INTO sessions
	(id,user_id,access_token_hash,refresh_token_hash,refresh_family_id,status,created_at,access_expires_at,refresh_expires_at)
	VALUES (?,?,?,?,?,'active',?,?,?)`, sid, userID, digest(access), digest(refresh), sid, now(), at, rt)
	if err != nil {
		return nil, err
	}
	return sessionResponse(access, refresh, at, rt), nil
}

func sessionResponse(access, refresh string, at, rt int64) map[string]any {
	return map[string]any{
		"accessToken": access, "refreshToken": refresh,
		"expiresAt":        time.UnixMilli(at).UTC().Format(time.RFC3339),
		"refreshExpiresAt": time.UnixMilli(rt).UTC().Format(time.RFC3339),
	}
}

func accountValue(id, email, role string) map[string]any {
	return map[string]any{"id": id, "email": email, "role": role, "status": "active"}
}

func (s *Server) register(w http.ResponseWriter, r *http.Request) error {
	if err := s.limitAuth(r, "register"); err != nil {
		return err
	}
	var input struct {
		Email      string `json:"email"`
		Password   string `json:"password"`
		InviteCode string `json:"inviteCode"`
	}
	if err := decode(r, &input); err != nil {
		return err
	}
	policy, policyErr := s.securityPolicy()
	if policyErr != nil {
		return policyErr
	}
	if !s.Config.RegistrationOn || policy.Registration == "closed" {
		return fail(503, "REGISTRATION_UNAVAILABLE")
	}
	if input.InviteCode == "" {
		return fail(400, "INVITE_CODE_REQUIRED")
	}
	sum := sha256.Sum256([]byte(input.InviteCode))
	if subtle.ConstantTimeCompare(sum[:], s.Config.InviteDigest[:]) != 1 {
		return fail(403, "INVITE_CODE_INVALID")
	}
	email := strings.ToLower(strings.TrimSpace(input.Email))
	addr, err := mail.ParseAddress(email)
	if err != nil || addr.Address != email || len(email) > 254 {
		return fail(400, "EMAIL_INVALID")
	}
	if len(input.Password) < 12 || len(input.Password) > 256 {
		return fail(400, "PASSWORD_WEAK")
	}
	hash := passwordHash(input.Password)
	uid := id("usr_")
	var session map[string]any
	if len(input.Password) < 12 || len(input.Password) > 256 {
		return fail(401, "AUTH_INVALID")
	}
	ctx, cancel := context.WithTimeout(r.Context(), 15*time.Second)
	defer cancel()
	err = txDo(ctx, s.DB, func(tx *sql.Tx) error {
		_, err := tx.ExecContext(ctx, `INSERT INTO users(id,email,password_hash,role,status,created_at,updated_at)
			VALUES (?,?,?,'user','active',?,?)`, uid, email, hash, now(), now())
		if err != nil {
			return err
		}
		session, err = s.issueSession(ctx, tx, uid)
		return err
	})
	if err != nil {
		if strings.Contains(err.Error(), "UNIQUE constraint failed: users.email") {
			return fail(409, "ACCOUNT_EXISTS")
		}
		return err
	}
	respond(w, r, 201, map[string]any{"account": accountValue(uid, email, "user"), "session": session})
	return nil
}

func (s *Server) login(w http.ResponseWriter, r *http.Request) error {
	if err := s.limitAuth(r, "login"); err != nil {
		return err
	}
	var input struct {
		Email    string `json:"email"`
		Password string `json:"password"`
	}
	if err := decode(r, &input); err != nil {
		return err
	}
	ctx, cancel := context.WithTimeout(r.Context(), 15*time.Second)
	defer cancel()
	email := strings.ToLower(strings.TrimSpace(input.Email))
	var uid, hash, role, status string
	err := s.DB.QueryRowContext(ctx, `SELECT id,password_hash,role,status FROM users WHERE email=?`, email).Scan(&uid, &hash, &role, &status)
	if err != nil || !validPassword(hash, input.Password) || status != "active" {
		return fail(401, "AUTH_INVALID")
	}
	var session map[string]any
	err = txDo(ctx, s.DB, func(tx *sql.Tx) error {
		var err error
		session, err = s.issueSession(ctx, tx, uid)
		if err != nil {
			return err
		}
		_, err = tx.ExecContext(ctx, `UPDATE users SET last_login_at=? WHERE id=?`, now(), uid)
		return err
	})
	if err != nil {
		return err
	}
	respond(w, r, 200, map[string]any{"account": accountValue(uid, email, role), "session": session})
	return nil
}

func (s *Server) refresh(w http.ResponseWriter, r *http.Request) error {
	if err := s.limitAuth(r, "refresh"); err != nil {
		return err
	}
	var input struct {
		RefreshToken string `json:"refreshToken"`
	}
	if err := decode(r, &input); err != nil {
		return err
	}
	if input.RefreshToken == "" {
		return fail(401, "AUTH_EXPIRED")
	}
	ctx, cancel := context.WithTimeout(r.Context(), 15*time.Second)
	defer cancel()
	old := digest(input.RefreshToken)
	access, refresh := sessionToken(), sessionToken()
	at, rt := now()+s.Config.AccessTTL.Milliseconds(), now()+s.Config.RefreshTTL.Milliseconds()
	var uid string
	var rejected bool
	var replayedSession string
	err := txDo(ctx, s.DB, func(tx *sql.Tx) error {
		var sid, status string
		var expiry int64
		e := tx.QueryRowContext(ctx, `SELECT id,user_id,status,refresh_expires_at FROM sessions WHERE refresh_token_hash=?`, old).
			Scan(&sid, &uid, &status, &expiry)
		if errors.Is(e, sql.ErrNoRows) {
			var usedSID string
			e = tx.QueryRowContext(ctx, `SELECT session_id FROM used_refresh_tokens WHERE token_hash=?`, old).Scan(&usedSID)
			if e == nil {
				if _, e = tx.ExecContext(ctx, `UPDATE sessions SET status='revoked' WHERE id=?`, usedSID); e != nil {
					return e
				}
				replayedSession = usedSID
			} else if !errors.Is(e, sql.ErrNoRows) {
				return e
			}
			rejected = true
			return nil
		}
		if e != nil {
			return e
		}
		if status != "active" || expiry <= now() {
			rejected = true
			return nil
		}
		if _, e = tx.ExecContext(ctx, `INSERT INTO used_refresh_tokens(token_hash,session_id,used_at) VALUES (?,?,?)`, old, sid, now()); e != nil {
			return e
		}
		_, e = tx.ExecContext(ctx, `UPDATE sessions SET access_token_hash=?,refresh_token_hash=?,access_expires_at=?,refresh_expires_at=? WHERE id=?`,
			digest(access), digest(refresh), at, rt, sid)
		return e
	})
	if err != nil {
		return err
	}
	if rejected {
		if replayedSession != "" {
			s.rooms.closeSession(replayedSession)
		}
		return fail(401, "AUTH_EXPIRED")
	}
	respond(w, r, 200, map[string]any{"session": sessionResponse(access, refresh, at, rt), "accountId": uid})
	return nil
}

func (s *Server) authorize(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		raw := r.Header.Get("Authorization")
		if !strings.HasPrefix(raw, "Bearer ") {
			writeError(w, r, fail(401, "AUTH_EXPIRED"))
			return
		}
		ctx, cancel := context.WithTimeout(r.Context(), 10*time.Second)
		defer cancel()
		var p principal
		var status string
		var expiry int64
		err := s.DB.QueryRowContext(ctx, `SELECT u.id,s.id,u.role,u.email,s.status,s.access_expires_at
		FROM sessions s JOIN users u ON u.id=s.user_id WHERE s.access_token_hash=? AND u.status='active'`,
			digest(strings.TrimPrefix(raw, "Bearer "))).Scan(&p.UserID, &p.SessionID, &p.Role, &p.Email, &status, &expiry)
		if err != nil || expiry <= now() || status != "active" {
			if r.URL.Path == "/api/v1/auth/logout" && err == nil && status == "revoked" {
				w.WriteHeader(204)
				return
			}
			writeError(w, r, fail(401, "AUTH_EXPIRED"))
			return
		}
		next.ServeHTTP(w, r.WithContext(context.WithValue(r.Context(), principalKey{}, p)))
	})
}

func (s *Server) logout(w http.ResponseWriter, r *http.Request) error {
	_, err := s.DB.ExecContext(r.Context(), `UPDATE sessions SET status='revoked' WHERE id=?`, current(r).SessionID)
	if err != nil {
		return err
	}
	s.rooms.closeSession(current(r).SessionID)
	w.WriteHeader(204)
	return nil
}

func (s *Server) account(w http.ResponseWriter, r *http.Request) error {
	p := current(r)
	respond(w, r, 200, accountValue(p.UserID, p.Email, p.Role))
	return nil
}

func txDo(ctx context.Context, db *sql.DB, fn func(*sql.Tx) error) error {
	tx, err := db.BeginTx(ctx, nil)
	if err != nil {
		return err
	}
	defer tx.Rollback()
	if err = fn(tx); err != nil {
		return err
	}
	return tx.Commit()
}
