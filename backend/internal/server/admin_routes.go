package server

import (
	"embed"
	"github.com/go-chi/chi/v5"
	"io/fs"
	"net/http"
)

// adminFiles 以 embed 方式打包管理控制台的静态前端资源。
//
//go:embed admin_web/*
var adminFiles embed.FS

// adminStatic 构造管理控制台静态文件的 HTTP handler：挂载 CSP、nosniff 等安全响应头，并复用管理端网络限制中间件。
func (s *Server) adminStatic() http.Handler {
	files, _ := fs.Sub(adminFiles, "admin_web")
	return s.adminNetwork(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Content-Security-Policy", "default-src 'self'; script-src 'self'; style-src 'self'; img-src 'self' data:; object-src 'none'; frame-ancestors 'none'; base-uri 'self'; form-action 'self'")
		w.Header().Set("X-Content-Type-Options", "nosniff")
		w.Header().Set("Referrer-Policy", "no-referrer")
		w.Header().Set("Cache-Control", "no-store")
		http.StripPrefix("/admin/", http.FileServer(http.FS(files))).ServeHTTP(w, r)
	}))
}

// RegisterAdminRoutes 注册管理端 v1 全部路由：bootstrap、登录、注册与 MFA 验证为公开入口，
// 其余接口统一经 authorizeAdmin 会话鉴权后，再由各 handler 内部按 owner/admin/themes/reader 角色细分权限。
func (s *Server) RegisterAdminRoutes(r chi.Router) {
	r.Route("/admin/v1", func(r chi.Router) {
		r.Use(s.adminNetwork)
		r.Get("/auth/bootstrap", wrap(s.adminBootstrap))
		r.Post("/auth/login", wrap(s.adminLogin))
		r.Post("/auth/register", wrap(s.adminRegister))
		r.Post("/auth/verify-mfa", wrap(s.adminVerifyMFA))
		r.Group(func(r chi.Router) {
			r.Use(s.authorizeAdmin)
			r.Get("/auth/session", wrap(s.adminSession))
			r.Post("/auth/logout", wrap(s.adminLogout))
			r.Post("/auth/mfa/setup", wrap(s.adminMFASetup))
			r.Get("/dashboard", wrap(s.adminDashboard))
			r.Get("/settings", wrap(s.adminGetSettings))
			r.Put("/settings", wrap(s.adminUpdateSettings))
			s.RegisterObjectStorageRoutes(r)
			r.Get("/themes", wrap(s.adminListThemes))
			r.Post("/themes/uploads", wrap(s.uploadTheme))
			r.Post("/themes/{id}/publish", wrap(s.adminPublishTheme))
			r.Post("/themes/{id}/withdraw", wrap(s.adminWithdrawTheme))
			r.Post("/themes/{id}/oss-sync", wrap(func(w http.ResponseWriter, r *http.Request) error { return s.adminSyncResource(w, r, "theme") }))
			r.Delete("/themes/{id}", wrap(s.adminDeleteTheme))
			r.Get("/fonts", wrap(s.adminListFonts))
			r.Post("/fonts/uploads", wrap(s.uploadFont))
			r.Post("/fonts/{id}/oss-sync", wrap(func(w http.ResponseWriter, r *http.Request) error { return s.adminSyncResource(w, r, "font") }))
			r.Delete("/fonts/{id}", wrap(s.adminDeleteFont))
			r.Get("/users", wrap(s.adminListUsers))
			r.Post("/users", wrap(s.adminCreateUser))
			r.Get("/users/{id}/avatar", wrap(s.adminUserAvatar))
			r.Post("/users/{id}/status", wrap(s.adminUserStatus))
			r.Post("/users/{id}/revoke-sessions", wrap(s.adminRevokeSessions))
			r.Get("/rooms", wrap(s.adminListRooms))
			r.Post("/rooms/{id}/close", wrap(s.adminCloseRoom))
			r.Get("/data", wrap(s.adminData))
			r.Get("/updates", wrap(s.adminListUpdates))
			r.Post("/updates/{id}/withdraw", wrap(s.adminWithdrawUpdate))
			r.Post("/updates/{id}/oss-sync", wrap(func(w http.ResponseWriter, r *http.Request) error { return s.adminSyncResource(w, r, "apk") }))
			r.Get("/diagnostics", wrap(s.adminDiagnostics))
			r.Get("/audit-events", wrap(s.adminAudit))
		})
	})
}
