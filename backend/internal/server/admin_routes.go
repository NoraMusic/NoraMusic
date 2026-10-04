package server

import (
	"embed"
	"github.com/go-chi/chi/v5"
	"io/fs"
	"net/http"
)

//go:embed admin_web/*
var adminFiles embed.FS

func (s *Server) HandlerWithAdmin() http.Handler { return s.Handler() }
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
			r.Get("/themes", wrap(s.adminListThemes))
			r.Post("/themes/uploads", wrap(s.uploadTheme))
			r.Post("/themes/{id}/publish", wrap(s.adminPublishTheme))
			r.Post("/themes/{id}/withdraw", wrap(s.adminWithdrawTheme))
			r.Delete("/themes/{id}", wrap(s.adminDeleteTheme))
			r.Get("/fonts", wrap(s.adminListFonts))
			r.Post("/fonts/uploads", wrap(s.uploadFont))
			r.Delete("/fonts/{id}", wrap(s.adminDeleteFont))
			r.Get("/users", wrap(s.adminListUsers))
			r.Post("/users", wrap(s.adminCreateUser))
			r.Post("/users/{id}/status", wrap(s.adminUserStatus))
			r.Post("/users/{id}/revoke-sessions", wrap(s.adminRevokeSessions))
			r.Get("/rooms", wrap(s.adminListRooms))
			r.Post("/rooms/{id}/close", wrap(s.adminCloseRoom))
			r.Get("/data", wrap(s.adminData))
			r.Post("/shares/{id}/revoke", wrap(s.adminRevokeShare))
			r.Get("/updates", wrap(s.adminListUpdates))
			r.Post("/updates/{id}/withdraw", wrap(s.adminWithdrawUpdate))
			r.Get("/diagnostics", wrap(s.adminDiagnostics))
			r.Get("/audit-events", wrap(s.adminAudit))
		})
	})
}
