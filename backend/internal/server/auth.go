package server

import (
	"context"
	"crypto/rand"
	"crypto/sha256"
	"crypto/subtle"
	"database/sql"
	"encoding/base64"
	"errors"
	"log"
	"net/http"
	"net/mail"
	"strings"
	"time"

	"golang.org/x/crypto/argon2"
)

// principal 是通过登录态校验后写入请求上下文的当前用户身份：
// 用户 id、会话 id、角色与邮箱，供下游 handler 读取。
type principal struct {
	UserID    string
	SessionID string
	Role      string
	Email     string
}

// principalKey 是把 principal 存入请求上下文的私有键类型。
type principalKey struct{}

// current 从上下文取出当前登录用户；未鉴权路径返回零值 principal。
func current(r *http.Request) principal {
	p, _ := r.Context().Value(principalKey{}).(principal)
	return p
}

// passwordHash 用 Argon2id 加随机盐生成密码摘要，格式为 "盐.摘要" 的
// Base64 串。为什么用 Argon2id：内存硬参数使暴力破解成本远高于普通哈希。
func passwordHash(password string) string {
	salt := make([]byte, 16)
	if _, err := rand.Read(salt); err != nil {
		panic(err)
	}
	key := argon2.IDKey([]byte(password), salt, 2, 64*1024, 2, 32)
	return base64.RawStdEncoding.EncodeToString(salt) + "." + base64.RawStdEncoding.EncodeToString(key)
}

// validPassword 校验明文密码是否匹配存储的摘要；比较使用
// subtle.ConstantTimeCompare 等时对比，避免通过响应时间差侧信道猜测摘要。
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

// sessionToken 生成 256 位随机 token（access/refresh 用），URL 安全编码；
// 服务端只保存其 SHA-256 摘要。
func sessionToken() string {
	buf := make([]byte, 32)
	if _, err := rand.Read(buf); err != nil {
		panic(err)
	}
	return base64.RawURLEncoding.EncodeToString(buf)
}

// issueSession 在事务内创建一条活动会话，写入 access/refresh token 摘要与
// 各自到期时间，返回给客户端的明文 token 不落库。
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

// sessionResponse 组装登录态响应体：明文 token 加两个到期时间（RFC3339）。
func sessionResponse(access, refresh string, at, rt int64) map[string]any {
	return map[string]any{
		"accessToken": access, "refreshToken": refresh,
		"expiresAt":        time.UnixMilli(at).UTC().Format(time.RFC3339),
		"refreshExpiresAt": time.UnixMilli(rt).UTC().Format(time.RFC3339),
	}
}

// register 处理 POST /api/v1/auth/register：公开接口但受限流与注册开关
// 约束，必须携带邀请码。邀请码用等时比较校验摘要，避免时序侧信道泄露
// 正确前缀；邮箱、密码强度均在校验通过后才落库，并同步签发首个登录态。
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
	respond(w, r, 201, map[string]any{"account": accountValue(uid, email, "user", accountProfile{}), "session": session})
	return nil
}

// login 处理 POST /api/v1/auth/login：公开接口，受限流保护。
// 用户不存在、密码错误与账户停用一律返回同一个 AUTH_INVALID，
// 避免枚举已注册邮箱。成功后签发新会话并更新最后登录时间。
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
	var profile accountProfile
	err := s.DB.QueryRowContext(
		ctx,
		`SELECT id,password_hash,role,status,`+accountProfileColumns+` FROM users WHERE email=?`,
		email,
	).Scan(append([]any{&uid, &hash, &role, &status}, profile.scanTargets()...)...)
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
	respond(w, r, 200, map[string]any{"account": accountValue(uid, email, role, profile), "session": session})
	return nil
}

// refresh 处理 POST /api/v1/auth/refresh：公开接口，受限流保护。
// 用 refresh token 摘要换取轮换后的新 token 对。为什么检测 used_refresh_tokens：
// refresh token 是一次性凭证，已消费的再次出现即视为窃取重放，此时撤销
// 原会话并踢掉该会话关联的一起听房间，强制重新登录。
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
		seenAt := now()
		if status != "active" || expiry <= seenAt {
			rejected = true
			return nil
		}
		if _, e = tx.ExecContext(ctx, `INSERT INTO used_refresh_tokens(token_hash,session_id,used_at) VALUES (?,?,?)`, old, sid, seenAt); e != nil {
			return e
		}
		_, e = tx.ExecContext(ctx, `UPDATE sessions SET access_token_hash=?,refresh_token_hash=?,access_expires_at=?,refresh_expires_at=?,
			last_seen_at=MAX(COALESCE(last_seen_at,created_at),?) WHERE id=?`,
			digest(access), digest(refresh), at, rt, seenAt, sid)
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

// authorize 是登录态中间件：要求 Authorization: Bearer <access token>，
// 按摘要查会话并要求账户状态为 active、会话未过期，通过后把 principal
// 注入上下文。例外：logout 遇到已撤销会话时直接返回 204 幂等成功，
// 使客户端重复登出不会被 401 卡死。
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
		var expiry, lastSeen int64
		err := s.DB.QueryRowContext(ctx, `SELECT u.id,s.id,u.role,u.email,s.status,s.access_expires_at,COALESCE(s.last_seen_at,s.created_at)
		FROM sessions s JOIN users u ON u.id=s.user_id WHERE s.access_token_hash=? AND u.status='active'`,
			digest(strings.TrimPrefix(raw, "Bearer "))).Scan(&p.UserID, &p.SessionID, &p.Role, &p.Email, &status, &expiry, &lastSeen)
		seenAt := now()
		if err != nil || expiry <= seenAt || status != "active" {
			if r.URL.Path == "/api/v1/auth/logout" && err == nil && status == "revoked" {
				w.WriteHeader(204)
				return
			}
			writeError(w, r, fail(401, "AUTH_EXPIRED"))
			return
		}
		// Rate-limit activity writes and let the authorized request proceed if a write fails.
		if cutoff := seenAt - time.Minute.Milliseconds(); lastSeen <= cutoff {
			activityCtx, cancel := context.WithTimeout(ctx, 250*time.Millisecond)
			_, err = s.DB.ExecContext(activityCtx, `UPDATE sessions SET last_seen_at=?
				WHERE id=? AND status='active' AND COALESCE(last_seen_at,created_at)<=?`, seenAt, p.SessionID, cutoff)
			cancel()
			if err != nil {
				log.Printf("record session activity: %v", err)
			}
		}
		next.ServeHTTP(w, r.WithContext(context.WithValue(r.Context(), principalKey{}, p)))
	})
}

// logout 处理 POST /api/v1/auth/logout：需登录态。把当前会话置为 revoked，
// 并断开该会话在一起听房间中的连接，成功返回 204。
func (s *Server) logout(w http.ResponseWriter, r *http.Request) error {
	_, err := s.DB.ExecContext(r.Context(), `UPDATE sessions SET status='revoked' WHERE id=?`, current(r).SessionID)
	if err != nil {
		return err
	}
	s.rooms.closeSession(current(r).SessionID)
	w.WriteHeader(204)
	return nil
}

// account 处理 GET /api/v1/account：需登录态。返回当前用户的基本资料与修改时间。
func (s *Server) account(w http.ResponseWriter, r *http.Request) error {
	p := current(r)
	profile, err := s.loadAccountProfile(r.Context(), p.UserID)
	if err != nil && !errors.Is(err, sql.ErrNoRows) {
		return err
	}
	respond(w, r, 200, accountValue(p.UserID, p.Email, p.Role, profile))
	return nil
}

// txDo 在一个事务中执行 fn：出错自动回滚，成功提交；defer 保证任何
// 提前返回路径都不会泄漏未结束的事务。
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
