package server

import (
	"database/sql"
	"errors"
	"fmt"
	"net/http"
	"net/mail"
	"runtime"
	"strconv"
	"strings"

	"github.com/go-chi/chi/v5"
)

// adminRows 是管理端通用分页查询辅助：支持 cursor 游标翻页与关键字全量搜索，统一以 items/limit/nextCursor 结构响应。
func (s *Server) adminRows(w http.ResponseWriter, r *http.Request, query string, args ...any) error {
	cursor := 0
	if raw := r.URL.Query().Get("cursor"); raw != "" {
		var err error
		cursor, err = strconv.Atoi(raw)
		if err != nil || cursor < 0 || cursor > 10000000 {
			return fail(400, "INVALID_CURSOR")
		}
	}
	search := strings.ToLower(strings.TrimSpace(r.URL.Query().Get("q")))
	if len(search) > 120 {
		return fail(400, "INVALID_SEARCH")
	}
	searching := search != ""
	if searching {
		// 搜索在分页之前作用于完整的元数据结果集，保证命中项即使在后面的页码也能被检索到。
		// 上限用于保护管理端接口免于无界的内存结果，同时该上限仍远高于常规页大小。
		query = strings.TrimSuffix(query, "LIMIT 200") + "LIMIT 10000"
	} else {
		query = strings.TrimSuffix(query, "LIMIT 200") + "LIMIT 201 OFFSET ?"
		args = append(args, cursor)
	}
	rows, e := s.DB.QueryContext(r.Context(), query, args...)
	if e != nil {
		return e
	}
	defer rows.Close()
	columns, e := rows.Columns()
	if e != nil {
		return e
	}
	items := make([]map[string]any, 0)
	for rows.Next() {
		vals := make([]any, len(columns))
		ptr := make([]any, len(vals))
		for i := range vals {
			ptr[i] = &vals[i]
		}
		if e = rows.Scan(ptr...); e != nil {
			return e
		}
		item := map[string]any{}
		for i, c := range columns {
			if b, ok := vals[i].([]byte); ok {
				item[c] = string(b)
			} else {
				item[c] = vals[i]
			}
		}
		items = append(items, item)
	}
	if e = rows.Err(); e != nil {
		return e
	}
	if searching {
		filtered := items[:0]
		for _, item := range items {
			matched := false
			for _, value := range item {
				if strings.Contains(strings.ToLower(fmt.Sprint(value)), search) {
					matched = true
					break
				}
			}
			if matched {
				filtered = append(filtered, item)
			}
		}
		items = filtered
		if cursor < len(items) {
			end := cursor + 200
			if end > len(items) {
				end = len(items)
			}
			pageItems := items[cursor:end]
			items = pageItems
			if end < len(filtered) {
				next := strconv.Itoa(end)
				respond(w, r, 200, map[string]any{"items": items, "limit": 200, "nextCursor": next, "cursor": cursor, "query": search})
				return nil
			}
		} else {
			items = []map[string]any{}
		}
		respond(w, r, 200, map[string]any{"items": items, "limit": 200, "nextCursor": "", "cursor": cursor, "query": search})
		return nil
	}
	next := ""
	if len(items) > 200 {
		items = items[:200]
		next = strconv.Itoa(cursor + 200)
	}
	respond(w, r, 200, map[string]any{"items": items, "limit": 200, "nextCursor": next, "cursor": cursor})
	return nil
}

// adminDashboard 汇总用户、活跃会话、主题、房间、备份等核心计数以及当前管理策略与实例 ID（需管理员会话）。
func (s *Server) adminDashboard(w http.ResponseWriter, r *http.Request) error {
	out := map[string]any{}
	for _, q := range []struct{ key, sql string }{{"users", "SELECT count(*) FROM users"}, {"activeSessions", "SELECT count(*) FROM sessions WHERE status='active' AND refresh_expires_at>" + fmtNow()}, {"themes", "SELECT count(*) FROM theme_catalog"}, {"publishedThemes", "SELECT count(*) FROM theme_catalog WHERE published_version IS NOT NULL"}, {"activeRooms", "SELECT count(*) FROM rooms WHERE status='active'"}, {"backups", "SELECT count(*) FROM backups WHERE status='available'"}} {
		var n int
		if e := s.DB.QueryRowContext(r.Context(), q.sql).Scan(&n); e != nil {
			return e
		}
		out[q.key] = n
	}
	p, e := s.securityPolicy()
	if e != nil {
		return e
	}
	out["policy"] = p
	out["instanceId"] = s.Config.InstanceID
	respond(w, r, 200, out)
	return nil
}

// adminListUsers 分页列出用户资料、最近客户端活跃时间及活跃会话数。
func (s *Server) adminListUsers(w http.ResponseWriter, r *http.Request) error {
	if e := requireAdmin(r, "owner", "admin"); e != nil {
		return e
	}
	return s.adminRows(w, r, `
		SELECT u.id,u.email,u.nickname,u.avatar_kind,u.avatar_preset,u.status,u.created_at,u.last_login_at,g.role AS admin_role,
			(SELECT count(*) FROM sessions s WHERE s.user_id=u.id AND s.status='active' AND s.refresh_expires_at>?) AS sessions,
			NULLIF(MAX(
				COALESCE(u.last_login_at,0),
				COALESCE((SELECT MAX(sd.last_seen_at) FROM sync_devices sd WHERE sd.user_id=u.id),0),
				COALESCE((SELECT MAX(COALESCE(s.last_seen_at,s.created_at)) FROM sessions s WHERE s.user_id=u.id),0)
			),0) AS last_active_at
		FROM users u
		LEFT JOIN admin_grants g ON g.user_id=u.id
		ORDER BY u.created_at DESC LIMIT 200`, now())
}

// adminUserAvatar 返回用户当前的自定义头像显示图。
func (s *Server) adminUserAvatar(w http.ResponseWriter, r *http.Request) error {
	if err := requireAdmin(r, "owner", "admin"); err != nil {
		return err
	}
	var image avatarImage
	err := s.DB.QueryRowContext(r.Context(),
		`SELECT avatar_hash,avatar_mime FROM users WHERE id=? AND avatar_kind='custom'`,
		chi.URLParam(r, "id"),
	).Scan(&image.Hash, &image.Mime)
	if errors.Is(err, sql.ErrNoRows) {
		return fail(http.StatusNotFound, "AVATAR_NOT_FOUND")
	}
	if err != nil {
		return err
	}
	return s.serveAvatarImage(w, r, image, "private, no-cache")
}

// adminCreateUser 创建普通用户或附带管理授权的用户（仅 owner，需当前密码二次校验）：校验邮箱与密码强度、
// 拒绝重复邮箱，可选写入 admin_grants 角色并记录审核日志。
func (s *Server) adminCreateUser(w http.ResponseWriter, r *http.Request) error {
	if e := requireAdmin(r, "owner"); e != nil {
		return e
	}
	var in struct {
		Email           string `json:"email"`
		Password        string `json:"password"`
		AdminRole       string `json:"adminRole"`
		CurrentPassword string `json:"currentPassword"`
	}
	if e := decode(r, &in); e != nil {
		return e
	}
	if e := s.adminReauthenticate(r, in.CurrentPassword); e != nil {
		return e
	}
	in.Email = normalizedEmail(in.Email)
	a, e := mail.ParseAddress(in.Email)
	if e != nil || a.Address != in.Email || len(in.Email) > 254 || len(in.Password) < 12 || len(in.Password) > 256 {
		return fail(400, "INVALID_USER")
	}
	switch in.AdminRole {
	case "", "owner", "admin", "themes", "reader":
	default:
		return fail(400, "INVALID_ROLE")
	}
	uid := id("usr_")
	hash := passwordHash(in.Password)
	e = txDo(r.Context(), s.DB, func(tx *sql.Tx) error {
		var count int
		if e := tx.QueryRowContext(r.Context(), `SELECT count(*) FROM users WHERE email=?`, in.Email).Scan(&count); e != nil {
			return e
		}
		if count > 0 {
			return fail(409, "EMAIL_EXISTS")
		}
		role := "user"
		if in.AdminRole != "" {
			role = "admin"
		}
		if _, e := tx.ExecContext(r.Context(), `INSERT INTO users(id,email,password_hash,role,status,created_at,updated_at) VALUES(?,?,?,?,'active',?,?)`, uid, in.Email, hash, role, now(), now()); e != nil {
			return e
		}
		if in.AdminRole != "" {
			if _, e := tx.ExecContext(r.Context(), `INSERT INTO admin_grants VALUES(?,?)`, uid, in.AdminRole); e != nil {
				return e
			}
		}
		return auditTx(tx, r, "user.create", uid)
	})
	if e != nil {
		return e
	}
	respond(w, r, 201, map[string]string{"id": uid})
	return nil
}

// adminUserStatus 启用或停用指定用户（仅 owner，需密码二次校验）：不允许停用自身，停用 owner 前须确认还有其他在职 owner，
// 停用时在同一事务内撤销该用户全部会话并断开一起听连接。
func (s *Server) adminUserStatus(w http.ResponseWriter, r *http.Request) error {
	if e := requireAdmin(r, "owner"); e != nil {
		return e
	}
	uid := chi.URLParam(r, "id")
	var in struct {
		Status   string `json:"status"`
		Password string `json:"password"`
	}
	if e := decode(r, &in); e != nil {
		return e
	}
	if e := s.adminReauthenticate(r, in.Password); e != nil {
		return e
	}
	if in.Status != "active" && in.Status != "disabled" {
		return fail(400, "INVALID_STATUS")
	}
	if uid == adminCurrent(r).ID && in.Status == "disabled" {
		return fail(409, "CANNOT_DISABLE_SELF")
	}
	var sessions []string
	e := txDo(r.Context(), s.DB, func(tx *sql.Tx) error {
		if in.Status == "disabled" {
			var role string
			e := tx.QueryRowContext(r.Context(), `SELECT role FROM admin_grants WHERE user_id=?`, uid).Scan(&role)
			if e != nil && e != sql.ErrNoRows {
				return e
			}
			if role == "owner" {
				var n int
				if e = tx.QueryRowContext(r.Context(), `SELECT count(*) FROM admin_grants g JOIN users u ON u.id=g.user_id WHERE g.role='owner' AND u.status='active'`).Scan(&n); e != nil {
					return e
				}
				if n <= 1 {
					return fail(409, "LAST_OWNER")
				}
			}
			sessions, e = revokeUserSessions(tx, r, uid)
			if e != nil {
				return e
			}
		}
		res, e := tx.ExecContext(r.Context(), `UPDATE users SET status=?,updated_at=? WHERE id=?`, in.Status, now(), uid)
		if e != nil {
			return e
		}
		n, _ := res.RowsAffected()
		if n == 0 {
			return fail(404, "USER_NOT_FOUND")
		}
		return auditTx(tx, r, "user.status", uid)
	})
	if e != nil {
		return e
	}
	for _, sid := range sessions {
		s.rooms.closeSession(sid)
	}
	respond(w, r, 200, map[string]string{"status": in.Status})
	return nil
}

// revokeUserSessions 在事务内收集并撤销指定用户的全部活跃会话、删除其管理员 Web 会话，返回被撤销的会话 ID 供后续断连。
func revokeUserSessions(tx *sql.Tx, r *http.Request, uid string) ([]string, error) {
	rows, e := tx.QueryContext(r.Context(), `SELECT id FROM sessions WHERE user_id=? AND status='active'`, uid)
	if e != nil {
		return nil, e
	}
	var ids []string
	for rows.Next() {
		var sid string
		if e = rows.Scan(&sid); e != nil {
			rows.Close()
			return nil, e
		}
		ids = append(ids, sid)
	}
	e = rows.Err()
	rows.Close()
	if e != nil {
		return nil, e
	}
	if _, e = tx.ExecContext(r.Context(), `UPDATE sessions SET status='revoked' WHERE user_id=?`, uid); e != nil {
		return nil, e
	}
	_, e = tx.ExecContext(r.Context(), `DELETE FROM admin_web_sessions WHERE user_id=?`, uid)
	return ids, e
}

// adminRevokeSessions 手动撤销指定用户的全部会话（需 owner 或 admin）：事务提交后逐个关闭相关一起听连接并记录审核日志。
func (s *Server) adminRevokeSessions(w http.ResponseWriter, r *http.Request) error {
	if e := requireAdmin(r, "owner", "admin"); e != nil {
		return e
	}
	uid := chi.URLParam(r, "id")
	var ids []string
	e := txDo(r.Context(), s.DB, func(tx *sql.Tx) error {
		var e error
		ids, e = revokeUserSessions(tx, r, uid)
		if e != nil {
			return e
		}
		return auditTx(tx, r, "sessions.revoke", uid)
	})
	if e != nil {
		return e
	}
	for _, sid := range ids {
		s.rooms.closeSession(sid)
	}
	respond(w, r, 200, map[string]int{"revoked": len(ids)})
	return nil
}

// adminListRooms 分页列出全部一起听房间及其在线成员数（需 owner 或 admin）。
func (s *Server) adminListRooms(w http.ResponseWriter, r *http.Request) error {
	if e := requireAdmin(r, "owner", "admin"); e != nil {
		return e
	}
	return s.adminRows(w, r, `SELECT id,name,owner_id,status,created_at,expires_at,(SELECT count(*) FROM room_members m WHERE m.room_id=rooms.id AND m.left_at IS NULL) AS members FROM rooms ORDER BY created_at DESC LIMIT 200`)
}

// adminCloseRoom 强制关闭指定房间（需 owner 或 admin）：置为 closed、为全部成员登记离开时间，并断开实时连接。
func (s *Server) adminCloseRoom(w http.ResponseWriter, r *http.Request) error {
	if e := requireAdmin(r, "owner", "admin"); e != nil {
		return e
	}
	rid := chi.URLParam(r, "id")
	e := txDo(r.Context(), s.DB, func(tx *sql.Tx) error {
		res, e := tx.ExecContext(r.Context(), `UPDATE rooms SET status='closed',updated_at=?,version=version+1 WHERE id=? AND status='active'`, now(), rid)
		if e != nil {
			return e
		}
		n, _ := res.RowsAffected()
		if n == 0 {
			return fail(409, "ROOM_NOT_ACTIVE")
		}
		if _, e = tx.ExecContext(r.Context(), `UPDATE room_members SET left_at=? WHERE room_id=? AND left_at IS NULL`, now(), rid); e != nil {
			return e
		}
		return auditTx(tx, r, "room.close", rid)
	})
	if e != nil {
		return e
	}
	s.rooms.closeRoom(rid)
	respond(w, r, 200, map[string]bool{"closed": true})
	return nil
}

// adminData 分页列出用户云备份记录（需 owner 或 admin）。
func (s *Server) adminData(w http.ResponseWriter, r *http.Request) error {
	if e := requireAdmin(r, "owner", "admin"); e != nil {
		return e
	}
	return s.adminRows(w, r, `SELECT id,'backup' AS type,owner_id,status,size_bytes,created_at FROM backups ORDER BY created_at DESC LIMIT 200`)
}

// adminWithdrawUpdate 撤回指定版本的远程更新（仅 owner，需密码二次校验）：撤回后客户端不再收到该版本的升级提示。
func (s *Server) adminWithdrawUpdate(w http.ResponseWriter, r *http.Request) error {
	if e := requireAdmin(r, "owner"); e != nil {
		return e
	}
	var in struct {
		Password string `json:"password"`
	}
	if e := decode(r, &in); e != nil {
		return e
	}
	if e := s.adminReauthenticate(r, in.Password); e != nil {
		return e
	}
	return s.adminMutation(w, r, "update.withdraw", `INSERT INTO withdrawn_updates(manifest_id,created_at) SELECT id,`+fmtNow()+` FROM update_manifests WHERE id=? ON CONFLICT(manifest_id) DO NOTHING`)
}

// adminMutation 是管理端通用写操作辅助：在事务内执行以路径参数 id 为目标的 SQL，未命中返回 404，成功则写入审核日志。
func (s *Server) adminMutation(w http.ResponseWriter, r *http.Request, action, query string) error {
	target := chi.URLParam(r, "id")
	e := txDo(r.Context(), s.DB, func(tx *sql.Tx) error {
		res, e := tx.ExecContext(r.Context(), query, target)
		if e != nil {
			return e
		}
		n, _ := res.RowsAffected()
		if n == 0 {
			return fail(404, "TARGET_NOT_FOUND")
		}
		return auditTx(tx, r, action, target)
	})
	if e != nil {
		return e
	}
	respond(w, r, 200, map[string]bool{"done": true})
	return nil
}

// adminDiagnostics 返回数据库连通性、Go 运行时指标、请求失败计数与对象存储状态（需管理员会话），用于服务端远程诊断。
func (s *Server) adminDiagnostics(w http.ResponseWriter, r *http.Request) error {
	if e := s.DB.PingContext(r.Context()); e != nil {
		return e
	}
	_, cfg := s.currentObjectStorage()
	respond(w, r, 200, map[string]any{"database": "ok", "goVersion": runtime.Version(), "goroutines": runtime.NumGoroutine(), "requestFailures": s.failures.Load(), "instanceId": s.Config.InstanceID, "objectStorage": map[string]any{"enabled": cfg.Provider != "none", "provider": cfg.Provider, "status": cfg.LastStatus, "fullSyncAt": cfg.FullSyncAt, "lastError": cfg.LastError, "lastSyncAt": cfg.LastSyncAt}})
	return nil
}

// adminAudit 分页读取管理端审核日志（需 owner、admin 或 reader）。
func (s *Server) adminAudit(w http.ResponseWriter, r *http.Request) error {
	if e := requireAdmin(r, "owner", "admin", "reader"); e != nil {
		return e
	}
	return s.adminRows(w, r, `SELECT id,actor,action,target,created_at FROM management_audit ORDER BY created_at DESC LIMIT 200`)
}

// fmtNow 将当前毫秒时间戳格式化为字符串，供直接拼接进 SQL 的场景使用。
func fmtNow() string { return strconv.FormatInt(now(), 10) }
