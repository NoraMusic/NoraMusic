package server

import (
	"database/sql"
	"fmt"
	"github.com/go-chi/chi/v5"
	"net/http"
	"net/mail"
	"runtime"
	"strconv"
	"strings"
)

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
		// Search is applied to the complete metadata result before pagination so
		// a match on a later page is still discoverable. The cap protects the
		// admin endpoint from an unbounded in-memory result while keeping it well
		// above the normal page size.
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
func (s *Server) adminListUsers(w http.ResponseWriter, r *http.Request) error {
	if e := requireAdmin(r, "owner", "admin"); e != nil {
		return e
	}
	return s.adminRows(w, r, `SELECT u.id,u.email,u.status,u.created_at,u.last_login_at,g.role AS admin_role,(SELECT count(*) FROM sessions s WHERE s.user_id=u.id AND s.status='active' AND s.refresh_expires_at>?) AS sessions FROM users u LEFT JOIN admin_grants g ON g.user_id=u.id ORDER BY u.created_at DESC LIMIT 200`, now())
}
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
func (s *Server) adminListRooms(w http.ResponseWriter, r *http.Request) error {
	if e := requireAdmin(r, "owner", "admin"); e != nil {
		return e
	}
	return s.adminRows(w, r, `SELECT id,name,owner_id,status,created_at,expires_at,(SELECT count(*) FROM room_members m WHERE m.room_id=rooms.id AND m.left_at IS NULL) AS members FROM rooms ORDER BY created_at DESC LIMIT 200`)
}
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
func (s *Server) adminData(w http.ResponseWriter, r *http.Request) error {
	if e := requireAdmin(r, "owner", "admin"); e != nil {
		return e
	}
	return s.adminRows(w, r, `SELECT id,'backup' AS type,owner_id,status,size_bytes,created_at FROM backups ORDER BY created_at DESC LIMIT 200`)
}
func (s *Server) adminListUpdates(w http.ResponseWriter, r *http.Request) error {
	return s.adminRows(w, r, `SELECT m.id,m.platform,m.version,m.abi,m.published_at,a.sha256,a.size_bytes,CASE WHEN w.manifest_id IS NULL THEN 'published' ELSE 'withdrawn' END AS status,
		(SELECT os.status FROM object_storage_sync os WHERE os.object_key='apk/'||m.version||'/'||m.abi||'.apk' AND os.sha256=a.sha256 AND os.size_bytes=a.size_bytes LIMIT 1) AS oss_status,
		(SELECT os.last_error FROM object_storage_sync os WHERE os.object_key='apk/'||m.version||'/'||m.abi||'.apk' AND os.sha256=a.sha256 AND os.size_bytes=a.size_bytes LIMIT 1) AS oss_error
		FROM update_manifests m JOIN update_assets a ON a.id=m.asset_id LEFT JOIN withdrawn_updates w ON w.manifest_id=m.id ORDER BY m.published_at DESC LIMIT 200`)
}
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
func (s *Server) adminDiagnostics(w http.ResponseWriter, r *http.Request) error {
	if e := s.DB.PingContext(r.Context()); e != nil {
		return e
	}
	_, cfg := s.currentObjectStorage()
	respond(w, r, 200, map[string]any{"database": "ok", "goVersion": runtime.Version(), "goroutines": runtime.NumGoroutine(), "requestFailures": s.failures.Load(), "instanceId": s.Config.InstanceID, "objectStorage": map[string]any{"enabled": cfg.Provider != "none", "provider": cfg.Provider, "status": cfg.LastStatus, "fullSyncAt": cfg.FullSyncAt, "lastError": cfg.LastError, "lastSyncAt": cfg.LastSyncAt}})
	return nil
}
func (s *Server) adminAudit(w http.ResponseWriter, r *http.Request) error {
	if e := requireAdmin(r, "owner", "admin", "reader"); e != nil {
		return e
	}
	return s.adminRows(w, r, `SELECT id,actor,action,target,created_at FROM management_audit ORDER BY created_at DESC LIMIT 200`)
}

func fmtNow() string { return strconv.FormatInt(now(), 10) }
