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
	"strings"
	"sync"
	"sync/atomic"
	"time"

	"github.com/go-chi/chi/v5"
	"github.com/mynora/noramusic/backend/internal/config"
	"github.com/mynora/noramusic/backend/internal/objectstorage"
)

// Server 聚合后端的全部 HTTP 依赖：数据库、配置、一起听房间中枢、
// 登录态限流状态、对象存储设置以及云同步后台任务的上下文与计数。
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

// New 创建 Server 实例，初始化房间中枢、登录态限流表，并建立可取消的
// 云同步后台上下文。
func New(db *sql.DB, cfg config.Config) *Server {
	syncCtx, syncCancel := context.WithCancel(context.Background())
	return &Server{DB: db, Config: cfg, rooms: newRoomHub(), authAttempts: make(map[string]authWindow), syncCtx: syncCtx, syncCancel: syncCancel}
}

// authWindow 记录单个来源在固定时间窗内的认证类请求次数，用于限流判定。
type authWindow struct {
	start time.Time
	count int
}

// limitAuth 对同一来源 IP 的注册/登录/刷新等敏感操作做小时窗口限流。
// 为什么要限流：这些接口是暴破与撞库的主要目标，频率上限能显著提高
// 攻击成本；Map 超过上限时先清理过期窗口，若仍满且 key 是新来源则直接
// 拒绝，避免攻击者用海量来源撑爆内存。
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

// Handler 组装完整的 chi 路由：/api/v2 云同步接口整体要求登录态；
// /api/v1 下健康检查、能力清单、主题/字体、更新包、站点与注册登录为公开接口，
// 歌单、云同步、一起听、诊断等挂在 authorize 分组内需要登录态；
// 另外挂载管理后台静态资源与官网首页。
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
			r.Put("/account/nickname", wrap(s.putAccountNickname))
			r.Get("/account/avatar", wrap(s.getAccountAvatar))
			r.Put("/account/avatar", wrap(s.putAccountAvatar))
			r.Put(avatarImagesPath, wrap(s.putAccountAvatarImages))
			r.Get(avatarOriginalPath, wrap(s.getAccountAvatarOriginal))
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

// statusWriter 包装 ResponseWriter 以捕获最终响应状态码，供请求日志与
// 5xx 故障计数使用；首次 WriteHeader 之后的重复调用会被忽略。
type statusWriter struct {
	http.ResponseWriter
	status int
}

// WriteHeader 记录首个状态码并透传给底层 ResponseWriter。
func (w *statusWriter) WriteHeader(status int) {
	if w.status != 0 {
		return
	}
	w.status = status
	w.ResponseWriter.WriteHeader(status)
}

// Write 在业务代码直接写体但未显式写头时补记 200 状态。
func (w *statusWriter) Write(body []byte) (int, error) {
	if w.status == 0 {
		w.WriteHeader(http.StatusOK)
	}
	return w.ResponseWriter.Write(body)
}

// observe 是访问日志中间件：记录路由、方法、状态码与耗时，并累计 5xx
// 故障数供诊断接口使用。WebSocket 升级后状态码不可靠，故直接放行不包装。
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

// requestDeadline 为普通请求注入超时上下文：GET 10 秒、写操作 15 秒；
// WebSocket 长连接不设置截止期；更新包与 APK 下载按大文件走慢速链路的需要
// 放宽到 30 分钟，主题与备份类传输放宽到 120 秒。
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
			// APK 通过自建链接分发，带宽可能只有几 Mbps。截止期必须放宽到
			// 足够在慢速连接上完成 256 MiB 上限内的签名更新包传输。
			duration = 30 * time.Minute
		} else if strings.Contains(r.URL.Path, "/themes/") || strings.Contains(r.URL.Path, "/backup") {
			duration = 120 * time.Second
		} else if r.URL.Path == "/api/v1"+avatarImagesPath || r.URL.Path == "/api/v1"+avatarOriginalPath {
			duration = 2 * time.Minute
		}
		ctx, cancel := context.WithTimeout(r.Context(), duration)
		defer cancel()
		next.ServeHTTP(w, r.WithContext(ctx))
	})
}

// apiError 是统一的错误响应体：携带机器可读 code、是否可重试、requestId
// 与可选的 details，供客户端做差异化重试与提示。
type apiError struct {
	Code      string `json:"code"`
	Message   string `json:"message"`
	Retryable bool   `json:"retryable"`
	RequestID string `json:"requestId"`
	Details   any    `json:"details,omitempty"`
}

// failure 是 handler 返回的业务失败，携带 HTTP 状态码、错误码与可选
// 附加信息，由 wrap 统一转成 apiError 响应。
type failure struct {
	Status int
	Code   string
	Detail any
}

// Error 返回错误码字符串，使 failure 满足 error 接口。
func (e failure) Error() string { return e.Code }

// fail 构造带 HTTP 状态码与错误码的 failure，供 handler 直接 return。
func fail(status int, code string) error { return failure{Status: status, Code: code} }

// respond 输出统一的成功响应信封：data + requestId + serverTime。
func respond(w http.ResponseWriter, r *http.Request, status int, data any) {
	w.Header().Set("Content-Type", "application/json; charset=utf-8")
	w.WriteHeader(status)
	_ = json.NewEncoder(w).Encode(map[string]any{
		"data": data, "requestId": requestIDValue(r), "serverTime": time.Now().UTC().Format(time.RFC3339),
	})
}

// writeError 把 handler 返回的 error 映射为统一错误响应：上下文超时/取消
// 转成网关超时/请求取消，业务 failure 原样透传，其余一律按 500 处理，
// 避免内部错误细节泄露给客户端。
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

// handler 是返回 error 的业务处理器签名，配合 wrap 统一处理错误响应。
type handler func(http.ResponseWriter, *http.Request) error

// wrap 把 handler 适配为 http.HandlerFunc；返回非 nil error 时交给
// writeError 输出统一错误体。
func wrap(h handler) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		if err := h(w, r); err != nil {
			writeError(w, r, err)
		}
	}
}

// featureRemoved 是已下线备份功能的占位 handler，统一返回 410。
func featureRemoved(http.ResponseWriter, *http.Request) error {
	return fail(http.StatusGone, "FEATURE_REMOVED")
}

// decode 读取并解析 JSON 请求体；先按 1 MiB 上限截断读取，超限返回 413，
// 防止超大请求体耗尽服务端内存。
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

// strictJSON 严格解析 JSON：拒绝未知字段并要求整个输入恰好是一个完整
// JSON 值，避免客户端拼写错误的字段被静默忽略。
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

// health 处理 GET /api/v1/health：公开接口，无鉴权要求；对数据库做 2 秒
// 内的 Ping，失败返回 503，用于存活/就绪探测。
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

// id 生成带业务前缀的随机十六进制标识（128 位熵），用于用户/会话/歌单等。
func id(prefix string) string {
	buf := make([]byte, 16)
	if _, err := rand.Read(buf); err != nil {
		panic(err)
	}
	return prefix + hex.EncodeToString(buf)
}

// digest 计算 SHA-256；token 与邀请码只存摘要不存原文，即使库被拖库也
// 无法直接还原可用凭据。
func digest(value string) []byte {
	sum := sha256.Sum256([]byte(value))
	return sum[:]
}

// requestHash 计算操作请求体的哈希，配合幂等表检测同一 operationId 是否
// 携带了不同内容（重放冲突）。
func requestHash(v any) string {
	raw, _ := json.Marshal(v)
	return hex.EncodeToString(digest(string(raw)))
}

// now 返回当前 UTC 毫秒时间戳，是全库统一的时间存储格式。
func now() int64 { return time.Now().UTC().UnixMilli() }

// requestKey 是把 requestId 存入请求上下文的私有键类型。
type requestKey struct{}

// requestID 中间件复用客户端传来的合法 X-Request-Id，否则生成新 id，
// 并写回响应头与上下文，用于全链路日志关联。只接受安全字符，防止
// 客户端注入伪造日志内容。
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

// safeIdentifier 判断字符串是否仅由字母、数字、下划线和连字符组成。
func safeIdentifier(value string) bool {
	for _, c := range value {
		if !(c >= 'a' && c <= 'z' || c >= 'A' && c <= 'Z' || c >= '0' && c <= '9' || c == '_' || c == '-') {
			return false
		}
	}
	return true
}

// requestIDValue 从上下文取出当前请求的 requestId。
func requestIDValue(r *http.Request) string {
	id, _ := r.Context().Value(requestKey{}).(string)
	return id
}

// pathID 提取并校验 URL 路径参数：限制长度且只允许安全字符，
// 从入口拒绝畸形或注入式的 id。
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

// requiredOperation 校验幂等操作 id 的长度与字符集，保证 operationId 可安全
// 作为幂等表主键使用。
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
