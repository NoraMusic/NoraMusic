package server

import (
	"bytes"
	"context"
	"crypto/rand"
	"crypto/sha256"
	"database/sql"
	"encoding/hex"
	"encoding/json"
	"errors"
	"io"
	"log"
	"net/http"
	"strconv"
	"strings"
	"sync"
	"sync/atomic"
	"time"

	"github.com/go-chi/chi/v5"
	"github.com/mynora/noramusic/backend/internal/config"
	"github.com/mynora/noramusic/backend/internal/objectstorage"
)

type Server struct {
	DB           *sql.DB
	Config       config.Config
	rooms        *roomHub
	authMu       sync.Mutex
	authAttempts map[string]authWindow
	policyMu     sync.Mutex
	objectMu     sync.RWMutex
	objectStore  objectstorage.Store
	objectConfig objectStorageSettings
	syncCtx      context.Context
	syncCancel   context.CancelFunc
	syncWG       sync.WaitGroup
	syncRunMu    sync.Mutex
	syncQueueMu  sync.Mutex
	failures     atomic.Int64
}

func New(db *sql.DB, cfg config.Config) *Server {
	syncCtx, syncCancel := context.WithCancel(context.Background())
	return &Server{DB: db, Config: cfg, rooms: newRoomHub(), authAttempts: make(map[string]authWindow), syncCtx: syncCtx, syncCancel: syncCancel}
}

type authWindow struct {
	start time.Time
	count int
}

func (s *Server) limitAuth(r *http.Request, action string) error {
	host := s.requestSource(r).String()
	key := action + ":" + host
	s.authMu.Lock()
	defer s.authMu.Unlock()
	if len(s.authAttempts) >= 10000 {
		for key, window := range s.authAttempts {
			if time.Since(window.start) > time.Hour {
				delete(s.authAttempts, key)
			}
		}
		if len(s.authAttempts) >= 10000 {
			if _, exists := s.authAttempts[key]; !exists {
				return fail(429, "RATE_LIMITED")
			}
		}
	}
	window := s.authAttempts[key]
	if time.Since(window.start) > time.Hour {
		window = authWindow{start: time.Now()}
	}
	window.count++
	s.authAttempts[key] = window
	if window.count > 30 {
		return fail(429, "RATE_LIMITED")
	}
	return nil
}
func (s *Server) Handler() http.Handler {
	r := chi.NewRouter()
	r.Use(requestID)
	r.Use(s.observe)
	r.Use(requestDeadline)
	r.Route("/api/v2", func(r chi.Router) {
		r.Use(s.authorize)
		r.Get("/sync/summary", wrap(s.syncV2Summary))
		r.Post("/sync/batch", wrap(s.syncV2Batch))
		r.Get("/sync/snapshot", wrap(s.syncV2Snapshot))
		r.Delete("/sync/habits", wrap(s.clearV2Habits))
	})
	r.Route("/api/v1", func(r chi.Router) {
		r.Get("/health", wrap(s.health))
		r.Get("/capabilities", wrap(s.capabilities))
		r.Get("/themes", wrap(s.publicThemes))
		r.Get("/themes/{id}", wrap(s.publicTheme))
		r.Get("/themes/{id}/versions/{version}/download", wrap(s.themeDownload))
		r.Post("/themes/validate-installed", wrap(s.validateInstalled))
		r.Get("/fonts", wrap(s.publicFonts))
		r.Get("/fonts/{id}/download", wrap(s.publicFontDownload))
		r.Post("/auth/register", wrap(s.register))
		r.Post("/auth/login", wrap(s.login))
		r.Post("/auth/refresh", wrap(s.refresh))
		r.Get("/updates", wrap(s.updates))
		r.Get("/updates/assets/{id}", wrap(s.updateAsset))
		r.Get("/site/release", wrap(s.siteRelease))
		r.Group(func(r chi.Router) {
			r.Use(s.authorize)
			r.Post("/auth/logout", wrap(s.logout))
			r.Get("/account", wrap(s.account))
			r.Get("/playlists", wrap(s.listPlaylists))
			r.Post("/playlists", wrap(s.createPlaylist))
			r.Put("/playlists/{id}", wrap(s.updatePlaylist))
			r.Delete("/playlists/{id}", wrap(s.deletePlaylist))
			r.Post("/sync", wrap(s.sync))
			r.Get("/sync/snapshot", wrap(s.syncSnapshot))
			r.Post("/backup", wrap(featureRemoved))
			r.Get("/backup", wrap(featureRemoved))
			r.Get("/backup/{id}", wrap(featureRemoved))
			r.Delete("/backup/{id}", wrap(featureRemoved))
			r.Post("/rooms", wrap(s.createRoom))
			r.Post("/rooms/join", wrap(s.joinRoom))
			r.Get("/rooms/{id}", wrap(s.getRoom))
			r.Get("/rooms/{id}/ws", wrap(s.roomSocket))
			r.Get("/diagnostics", wrap(s.diagnostics))
		})
	})
	s.RegisterAdminRoutes(r)
	r.Get("/admin", func(w http.ResponseWriter, r *http.Request) { http.Redirect(w, r, "/admin/", http.StatusFound) })
	r.Handle("/admin/*", s.adminStatic())
	r.Get("/", wrap(s.siteIndex))
	r.Get("/download/apk", wrap(s.downloadAPK))
	return r
}

type statusWriter struct {
	http.ResponseWriter
	status int
}

func (w *statusWriter) WriteHeader(status int) {
	if w.status != 0 {
		return
	}
	w.status = status
	w.ResponseWriter.WriteHeader(status)
}

func (w *statusWriter) Write(body []byte) (int, error) {
	if w.status == 0 {
		w.WriteHeader(http.StatusOK)
	}
	return w.ResponseWriter.Write(body)
}

func (s *Server) observe(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if strings.HasSuffix(r.URL.Path, "/ws") {
			next.ServeHTTP(w, r)
			return
		}
		start := time.Now()
		writer := &statusWriter{ResponseWriter: w}
		next.ServeHTTP(writer, r)
		status := writer.status
		if status == 0 {
			status = http.StatusOK
		}
		if status >= 500 {
			s.failures.Add(1)
		}
		route := chi.RouteContext(r.Context()).RoutePattern()
		if route == "" {
			route = "unmatched"
		}
		log.Printf("requestId=%s route=%s method=%s status=%d durationMs=%d",
			requestIDValue(r), route, r.Method, status, time.Since(start).Milliseconds())
	})
}

func requestDeadline(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if strings.HasSuffix(r.URL.Path, "/ws") {
			next.ServeHTTP(w, r)
			return
		}
		duration := 10 * time.Second
		if r.Method != http.MethodGet {
			duration = 15 * time.Second
		}
		if strings.Contains(r.URL.Path, "/updates/assets/") || strings.Contains(r.URL.Path, "/download/") {
			// APKs are served over self-hosted links that may be limited to a few
			// megabits per second. Keep the request alive long enough for the
			// 256 MiB signed update limit even on a slow connection.
			duration = 30 * time.Minute
		} else if strings.Contains(r.URL.Path, "/themes/") || strings.Contains(r.URL.Path, "/backup") {
			duration = 120 * time.Second
		}
		ctx, cancel := context.WithTimeout(r.Context(), duration)
		defer cancel()
		next.ServeHTTP(w, r.WithContext(ctx))
	})
}

type apiError struct {
	Code      string `json:"code"`
	Message   string `json:"message"`
	Retryable bool   `json:"retryable"`
	RequestID string `json:"requestId"`
	Details   any    `json:"details,omitempty"`
}

type failure struct {
	Status int
	Code   string
	Detail any
}

func (e failure) Error() string          { return e.Code }
func fail(status int, code string) error { return failure{Status: status, Code: code} }

func respond(w http.ResponseWriter, r *http.Request, status int, data any) {
	w.Header().Set("Content-Type", "application/json; charset=utf-8")
	w.WriteHeader(status)
	_ = json.NewEncoder(w).Encode(map[string]any{
		"data": data, "requestId": requestIDValue(r), "serverTime": time.Now().UTC().Format(time.RFC3339),
	})
}

func writeError(w http.ResponseWriter, r *http.Request, err error) {
	var f failure
	if errors.Is(err, context.DeadlineExceeded) {
		f = failure{Status: http.StatusGatewayTimeout, Code: "DEADLINE_EXCEEDED"}
	} else if errors.Is(err, context.Canceled) {
		f = failure{Status: http.StatusRequestTimeout, Code: "REQUEST_CANCELLED"}
	} else if !errors.As(err, &f) {
		f = failure{Status: http.StatusInternalServerError, Code: "INTERNAL_ERROR"}
	}
	w.Header().Set("Content-Type", "application/json; charset=utf-8")
	w.WriteHeader(f.Status)
	_ = json.NewEncoder(w).Encode(map[string]any{"error": apiError{
		Code: f.Code, Message: f.Code, Retryable: f.Status == 429 || f.Status >= 500,
		RequestID: requestIDValue(r), Details: f.Detail,
	}})
}

type handler func(http.ResponseWriter, *http.Request) error

func wrap(h handler) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		if err := h(w, r); err != nil {
			writeError(w, r, err)
		}
	}
}

func featureRemoved(http.ResponseWriter, *http.Request) error {
	return fail(http.StatusGone, "FEATURE_REMOVED")
}

func decode(r *http.Request, dst any) error {
	raw, err := io.ReadAll(io.LimitReader(r.Body, (1<<20)+1))
	if err != nil {
		return fail(400, "INVALID_JSON")
	}
	if len(raw) > 1<<20 {
		return fail(413, "REQUEST_TOO_LARGE")
	}
	return strictJSON(raw, dst)
}

func strictJSON(raw []byte, dst any) error {
	dec := json.NewDecoder(bytes.NewReader(raw))
	dec.DisallowUnknownFields()
	if err := dec.Decode(dst); err != nil {
		return fail(400, "INVALID_JSON")
	}
	var extra any
	if err := dec.Decode(&extra); err != io.EOF {
		return fail(400, "INVALID_JSON")
	}
	return nil
}

func (s *Server) health(w http.ResponseWriter, r *http.Request) error {
	ctx, cancel := context.WithTimeout(r.Context(), 2*time.Second)
	defer cancel()
	if err := s.DB.PingContext(ctx); err != nil {
		return fail(503, "SERVICE_UNAVAILABLE")
	}
	respond(w, r, 200, map[string]any{
		"service": "noramusic", "apiVersion": "v1", "serverInstanceId": s.Config.InstanceID,
		"publicCapabilities": []string{"updates", "rooms"},
	})
	return nil
}

func id(prefix string) string {
	buf := make([]byte, 16)
	if _, err := rand.Read(buf); err != nil {
		panic(err)
	}
	return prefix + hex.EncodeToString(buf)
}

func digest(value string) []byte {
	sum := sha256.Sum256([]byte(value))
	return sum[:]
}

func requestHash(v any) string {
	raw, _ := json.Marshal(v)
	return hex.EncodeToString(digest(string(raw)))
}

func now() int64 { return time.Now().UTC().UnixMilli() }

type requestKey struct{}

func requestID(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		rid := r.Header.Get("X-Request-Id")
		if len(rid) < 1 || len(rid) > 128 || !safeIdentifier(rid) {
			rid = id("req_")
		}
		w.Header().Set("X-Request-Id", rid)
		next.ServeHTTP(w, r.WithContext(context.WithValue(r.Context(), requestKey{}, rid)))
	})
}

func safeIdentifier(value string) bool {
	for _, c := range value {
		if !(c >= 'a' && c <= 'z' || c >= 'A' && c <= 'Z' || c >= '0' && c <= '9' || c == '_' || c == '-') {
			return false
		}
	}
	return true
}

func requestIDValue(r *http.Request) string {
	id, _ := r.Context().Value(requestKey{}).(string)
	return id
}

func pathID(r *http.Request, key string) (string, error) {
	v := chi.URLParam(r, key)
	if len(v) < 1 || len(v) > 128 {
		return "", fail(400, "INVALID_ID")
	}
	for _, c := range v {
		if !(c >= 'a' && c <= 'z' || c >= 'A' && c <= 'Z' || c >= '0' && c <= '9' || c == '_' || c == '-') {
			return "", fail(400, "INVALID_ID")
		}
	}
	return v, nil
}

func requiredOperation(v string) error {
	if len(v) < 4 || len(v) > 128 {
		return fail(400, "INVALID_OPERATION_ID")
	}
	for _, c := range v {
		if !(c >= 'a' && c <= 'z' || c >= 'A' && c <= 'Z' || c >= '0' && c <= '9' || c == '_' || c == '-') {
			return fail(400, "INVALID_OPERATION_ID")
		}
	}
	return nil
}

func positiveInt(v string) (int64, error) {
	n, err := strconv.ParseInt(v, 10, 64)
	if err != nil || n < 0 {
		return 0, fail(400, "INVALID_CURSOR")
	}
	return n, nil
}
