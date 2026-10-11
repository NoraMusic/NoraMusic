package server

import (
	"context"
	"crypto/aes"
	"crypto/cipher"
	"crypto/rand"
	"database/sql"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net/http"
	"path"
	"strings"
	"time"

	"github.com/go-chi/chi/v5"
	"github.com/mynora/noramusic/backend/internal/objectstorage"
)

// objectStorageSettings 是对象存储的配置快照：包含提供方与连接参数、访问凭据（仅在内存中解密使用），
// 以及同步状态、时间戳等运行期字段（后者以 json:"-" 隐藏，不回传前端）。
type objectStorageSettings struct {
	Provider   string `json:"provider"`
	Endpoint   string `json:"endpoint"`
	Region     string `json:"region"`
	Bucket     string `json:"bucket"`
	AppID      string `json:"appId"`
	AccessKey  string `json:"accessKey"`
	SecretKey  string `json:"secretKey"`
	PublicBase string `json:"publicBase"`
	Prefix     string `json:"prefix"`
	Revision   int    `json:"revision"`
	UpdatedAt  int64  `json:"-"`
	FullSyncAt *int64 `json:"-"`
	LastSyncAt *int64 `json:"-"`
	LastStatus string `json:"-"`
	LastError  string `json:"-"`
}

// objectStorageDownloadHeader 是客户端声明"希望走对象存储直连下载"的请求头名称。
const objectStorageDownloadHeader = "X-Nora-Object-Storage"

// wantsObjectStorageDownload 判断请求头是否声明使用对象存储 v1 直连下载。
func wantsObjectStorageDownload(r *http.Request) bool {
	return strings.EqualFold(strings.TrimSpace(r.Header.Get(objectStorageDownloadHeader)), "v1")
}

// objectStorageSecrets 是需要加密落库的对象存储访问密钥对。
type objectStorageSecrets struct {
	AccessKey string `json:"accessKey"`
	SecretKey string `json:"secretKey"`
}

// objectStorageKey 返回用于加密对象存储凭据的 32 字节主密钥；未正确配置时拒绝启用对象存储。
func (s *Server) objectStorageKey() ([]byte, error) {
	if len(s.Config.OSSEncryptionKey) != 32 {
		return nil, errors.New("NORA_OSS_ENCRYPTION_KEY is required to enable object storage")
	}
	return s.Config.OSSEncryptionKey, nil
}

// sealObjectSecret 用主密钥以 AES-GCM 加密凭据 JSON，输出 nonce 前置的密文，供数据库存储。
func sealObjectSecret(key []byte, value objectStorageSecrets) ([]byte, error) {
	block, err := aes.NewCipher(key)
	if err != nil {
		return nil, err
	}
	gcm, err := cipher.NewGCM(block)
	if err != nil {
		return nil, err
	}
	raw, err := json.Marshal(value)
	if err != nil {
		return nil, err
	}
	nonce := make([]byte, gcm.NonceSize())
	if _, err = io.ReadFull(rand.Reader, nonce); err != nil {
		return nil, err
	}
	return gcm.Seal(nonce, nonce, raw, nil), nil
}

// openObjectSecret 解密 sealObjectSecret 生成的凭据密文；空密文视为未配置，返回零值。
func openObjectSecret(key, raw []byte) (objectStorageSecrets, error) {
	var out objectStorageSecrets
	if len(raw) == 0 {
		return out, nil
	}
	block, err := aes.NewCipher(key)
	if err != nil {
		return out, err
	}
	gcm, err := cipher.NewGCM(block)
	if err != nil {
		return out, err
	}
	if len(raw) < gcm.NonceSize() {
		return out, errors.New("invalid object storage secret")
	}
	plain, err := gcm.Open(nil, raw[:gcm.NonceSize()], raw[gcm.NonceSize():], nil)
	if err != nil {
		return out, errors.New("invalid object storage secret")
	}
	err = json.Unmarshal(plain, &out)
	return out, err
}

// readObjectStorage 从数据库读取对象存储配置，并在提供方非 none 时解密恢复访问凭据到内存配置。
func (s *Server) readObjectStorage(ctx context.Context) (objectStorageSettings, error) {
	var out objectStorageSettings
	var cipherText []byte
	err := s.DB.QueryRowContext(ctx, `SELECT provider,endpoint,region,bucket,app_id,secret_ciphertext,public_base,prefix,revision,updated_at,full_sync_at,last_sync_at,last_sync_status,last_sync_error FROM object_storage_config WHERE id=1`).Scan(&out.Provider, &out.Endpoint, &out.Region, &out.Bucket, &out.AppID, &cipherText, &out.PublicBase, &out.Prefix, &out.Revision, &out.UpdatedAt, &out.FullSyncAt, &out.LastSyncAt, &out.LastStatus, &out.LastError)
	if err != nil {
		return out, err
	}
	if out.Provider != "none" {
		key, err := s.objectStorageKey()
		if err != nil {
			return out, err
		}
		secrets, e := openObjectSecret(key, cipherText)
		if e != nil {
			return out, e
		}
		out.AccessKey = secrets.AccessKey
		out.SecretKey = secrets.SecretKey
	}
	return out, nil
}

// buildObjectStorage 依据配置构造对象存储客户端并执行 30 秒超时的连通性测试；提供方为 none 时返回 nil 存储。
func (s *Server) buildObjectStorage(ctx context.Context, value objectStorageSettings) (objectstorage.Store, error) {
	var store objectstorage.Store
	var err error
	if value.Provider != "none" {
		if _, err = s.objectStorageKey(); err != nil {
			return nil, err
		}
		store, err = objectstorage.New(objectstorage.Config{Provider: value.Provider, Endpoint: value.Endpoint, Region: value.Region, Bucket: value.Bucket, AppID: value.AppID, AccessKey: value.AccessKey, SecretKey: value.SecretKey, PublicBase: value.PublicBase, Prefix: value.Prefix}, http.DefaultClient)
		if err != nil {
			return nil, err
		}
		testCtx, cancel := context.WithTimeout(ctx, 30*time.Second)
		defer cancel()
		if err = store.Test(testCtx); err != nil {
			return nil, fmt.Errorf("object storage connection test failed: %w", err)
		}
	}
	return store, nil
}

// applyObjectStorage 构造新的存储实例并在写锁保护下热切换 Server 当前持有的对象存储与配置。
func (s *Server) applyObjectStorage(ctx context.Context, value objectStorageSettings) error {
	store, err := s.buildObjectStorage(ctx, value)
	if err != nil {
		return err
	}
	s.objectMu.Lock()
	s.objectStore = store
	s.objectConfig = value
	s.objectMu.Unlock()
	return nil
}

// InitializeObjectStorage 在服务启动时加载对象存储配置并初始化内存中的存储实例；
// 构造失败时把错误状态写回配置，交由后续同步任务如实反映。
func (s *Server) InitializeObjectStorage(ctx context.Context) error {
	cfg, err := s.readObjectStorage(ctx)
	if err == sql.ErrNoRows {
		return nil
	}
	if err != nil {
		return err
	}
	if cfg.Provider == "none" {
		s.objectMu.Lock()
		s.objectConfig = cfg
		s.objectStore = nil
		s.objectMu.Unlock()
		return nil
	}
	// 启动时的对账不再依赖单独的临时对象连通性测试：过去一次瞬时测试失败
	// 会让 store 保持 nil 并静默跳过所有启动上传；现在由同步任务如实记录
	// 实际的 HEAD/PUT 失败。
	store, err := objectstorage.New(objectstorage.Config{Provider: cfg.Provider, Endpoint: cfg.Endpoint, Region: cfg.Region, Bucket: cfg.Bucket, AppID: cfg.AppID, AccessKey: cfg.AccessKey, SecretKey: cfg.SecretKey, PublicBase: cfg.PublicBase, Prefix: cfg.Prefix}, http.DefaultClient)
	if err != nil {
		cfg.LastStatus, cfg.LastError = "error", err.Error()
		s.objectMu.Lock()
		s.objectConfig = cfg
		s.objectMu.Unlock()
		_, _ = s.DB.ExecContext(context.Background(), `UPDATE object_storage_config SET last_sync_status='error',last_sync_error=? WHERE id=1`, err.Error())
		return err
	}
	s.objectMu.Lock()
	s.objectStore, s.objectConfig = store, cfg
	s.objectMu.Unlock()
	return nil
}

// currentObjectStorage 在读锁保护下返回当前的对象存储实例与配置快照。
func (s *Server) currentObjectStorage() (objectstorage.Store, objectStorageSettings) {
	s.objectMu.RLock()
	defer s.objectMu.RUnlock()
	return s.objectStore, s.objectConfig
}

// objectKey 按配置前缀换算出对象在存储中的完整 key。
func (s *Server) objectKey(key string) string {
	_, cfg := s.currentObjectStorage()
	return objectstorage.Key(objectstorage.Config{Prefix: cfg.Prefix}, key)
}

// objectURL 返回对象的公开访问 URL；对象存储未启用时返回空串。
func (s *Server) objectURL(key string) string {
	store, _ := s.currentObjectStorage()
	if store == nil {
		return ""
	}
	return store.PublicURL(key)
}

// availableObjectURL 仅当该对象在同步表中状态为 ok 时返回公开 URL，避免下发尚未同步完成的地址。
func (s *Server) availableObjectURL(ctx context.Context, key string) string {
	store, _ := s.currentObjectStorage()
	if store == nil {
		return ""
	}
	var status string
	if err := s.DB.QueryRowContext(ctx, `SELECT status FROM object_storage_sync WHERE object_key=?`, key).Scan(&status); err != nil || status != "ok" {
		return ""
	}
	return store.PublicURL(key)
}

// temporaryObjectURL 为同步状态为 ok 的对象生成一小时有效期的预签名临时下载 URL；
// 存储不支持预签名或生成失败时返回空串，由调用方回退本地下载。
func (s *Server) temporaryObjectURL(ctx context.Context, key string) string {
	store, _ := s.currentObjectStorage()
	if store == nil {
		return ""
	}
	var status string
	if err := s.DB.QueryRowContext(ctx, `SELECT status FROM object_storage_sync WHERE object_key=?`, key).Scan(&status); err != nil || status != "ok" {
		return ""
	}
	presigner, ok := store.(objectstorage.TemporaryURLer)
	if !ok {
		return ""
	}
	url, err := presigner.TemporaryURL(key, time.Hour)
	if err != nil {
		return ""
	}
	return url
}

// adminObjectStorage 返回对象存储配置（不含密钥明文）以及最新同步任务快照（需管理员会话，路由已鉴权）。
func (s *Server) adminObjectStorage(w http.ResponseWriter, r *http.Request) error {
	cfg, e := s.readObjectStorage(r.Context())
	if e != nil {
		return e
	}
	response := s.objectStorageResponse(cfg)
	task, e := s.latestObjectTask(r.Context())
	if e != nil {
		return e
	}
	response["syncTask"] = task
	respond(w, r, 200, response)
	return nil
}

// objectStorageResponse 将配置转换为可安全返回管理前端的视图：凭据只暴露"是否已配置"的布尔标记。
func (s *Server) objectStorageResponse(cfg objectStorageSettings) map[string]any {
	return map[string]any{"provider": cfg.Provider, "endpoint": cfg.Endpoint, "region": cfg.Region, "bucket": cfg.Bucket, "appId": cfg.AppID, "accessKeyConfigured": cfg.AccessKey != "", "secretKeyConfigured": cfg.SecretKey != "", "publicBase": cfg.PublicBase, "prefix": cfg.Prefix, "revision": cfg.Revision, "updatedAt": cfg.UpdatedAt, "fullSyncAt": cfg.FullSyncAt, "lastSyncAt": cfg.LastSyncAt, "lastSyncStatus": cfg.LastStatus, "lastSyncError": cfg.LastError, "enabled": cfg.Provider != "none"}
}

// inheritObjectStorageCredentials 让调用方在不把已保存凭据回传浏览器的前提下复用它们：
// 仅当提供方不变时继承缺失的密钥对；切换提供方必须提交全新的密钥对。
func inheritObjectStorageCredentials(in, old objectStorageSettings) objectStorageSettings {
	if in.Provider == old.Provider {
		if in.AccessKey == "" {
			in.AccessKey = old.AccessKey
		}
		if in.SecretKey == "" {
			in.SecretKey = old.SecretKey
		}
	}
	return in
}

// adminTestObjectStorage 对候选配置执行连通性测试（需 owner 或 admin）：继承已保存凭据后仅探测，不落库。
func (s *Server) adminTestObjectStorage(w http.ResponseWriter, r *http.Request) error {
	if e := requireAdmin(r, "owner", "admin"); e != nil {
		return e
	}
	var in objectStorageSettings
	if e := decode(r, &in); e != nil {
		return e
	}
	old, e := s.readObjectStorage(r.Context())
	if e != nil && e != sql.ErrNoRows {
		return e
	}
	in = inheritObjectStorageCredentials(in, old)
	if in.Provider == "none" {
		respond(w, r, 200, map[string]bool{"ok": true})
		return nil
	}
	if e := s.validateObjectSettings(in); e != nil {
		return e
	}
	store, e := objectstorage.New(objectstorage.Config{Provider: in.Provider, Endpoint: in.Endpoint, Region: in.Region, Bucket: in.Bucket, AppID: in.AppID, AccessKey: in.AccessKey, SecretKey: in.SecretKey, PublicBase: in.PublicBase, Prefix: in.Prefix}, http.DefaultClient)
	if e != nil {
		return e
	}
	ctx, cancel := context.WithTimeout(r.Context(), 30*time.Second)
	defer cancel()
	if e = store.Test(ctx); e != nil {
		return failure{Status: http.StatusBadGateway, Code: "OBJECT_STORAGE_CONNECTION_FAILED", Detail: map[string]string{"reason": e.Error()}}
	}
	respond(w, r, 200, map[string]bool{"ok": true})
	return nil
}

// validateObjectSettings 校验对象存储配置的完备性与合法性：提供方白名单、各提供方必需的
// endpoint/region/appId/公共域名，以及 key 前缀的长度与路径安全。
func (s *Server) validateObjectSettings(in objectStorageSettings) error {
	if in.Provider != "none" && in.Provider != "aliyun" && in.Provider != "tencent" && in.Provider != "qiniu" {
		return fail(400, "INVALID_OBJECT_STORAGE_PROVIDER")
	}
	if in.Provider == "none" {
		return nil
	}
	if in.Bucket == "" || in.AccessKey == "" || in.SecretKey == "" {
		return fail(400, "OBJECT_STORAGE_CREDENTIALS_REQUIRED")
	}
	if in.Provider == "qiniu" && in.PublicBase == "" {
		return fail(400, "QINIU_PUBLIC_DOMAIN_REQUIRED")
	}
	if in.PublicBase != "" && objectstorage.PublicURL(in.PublicBase, "probe") == "" {
		return fail(400, "INVALID_OBJECT_STORAGE_PUBLIC_BASE")
	}
	if in.Provider == "aliyun" && in.Endpoint == "" {
		return fail(400, "ALIYUN_ENDPOINT_REQUIRED")
	}
	if in.Provider == "tencent" && in.Region == "" {
		return fail(400, "TENCENT_REGION_REQUIRED")
	}
	if in.Provider == "tencent" && in.AppID == "" {
		return fail(400, "TENCENT_APP_ID_REQUIRED")
	}
	if in.Provider == "qiniu" && in.Region == "" {
		return fail(400, "QINIU_REGION_REQUIRED")
	}
	trimmedPrefix := strings.Trim(in.Prefix, "/")
	if trimmedPrefix != "" {
		cleanPrefix := path.Clean(trimmedPrefix)
		if len(in.Prefix) > 128 || strings.ContainsAny(in.Prefix, "\\\x00") || cleanPrefix == "." || cleanPrefix == ".." || strings.HasPrefix(cleanPrefix, "../") {
			return fail(400, "INVALID_OBJECT_STORAGE_PREFIX")
		}
	} else if len(in.Prefix) > 128 || strings.ContainsAny(in.Prefix, "\\\x00") {
		return fail(400, "INVALID_OBJECT_STORAGE_PREFIX")
	}
	return nil
}

// adminUpdateObjectStorage 更新对象存储配置（仅 owner，需密码二次校验）：revision 乐观并发、凭据加密落库，
// 全部同步记录重置为 pending，并在同步执行锁空闲时排队一次全量同步任务。
func (s *Server) adminUpdateObjectStorage(w http.ResponseWriter, r *http.Request) error {
	if e := requireAdmin(r, "owner"); e != nil {
		return e
	}
	var in struct {
		Config   objectStorageSettings `json:"config"`
		Password string                `json:"password"`
	}
	if e := decode(r, &in); e != nil {
		return e
	}
	if e := s.adminReauthenticate(r, in.Password); e != nil {
		return e
	}
	old, e := s.readObjectStorage(r.Context())
	if e != nil {
		return e
	}
	if in.Config.Revision != 0 && in.Config.Revision != old.Revision {
		return fail(409, "OBJECT_STORAGE_CONFLICT")
	}
	in.Config = inheritObjectStorageCredentials(in.Config, old)
	if in.Config.Provider == "none" {
		in.Config.AccessKey = ""
		in.Config.SecretKey = ""
	}
	if e = s.validateObjectSettings(in.Config); e != nil {
		return e
	}
	store, e := s.buildObjectStorage(r.Context(), in.Config)
	if e != nil {
		return e
	}
	key, e := s.objectStorageKey()
	if in.Config.Provider == "none" {
		key = nil
	}
	var cipherText []byte
	if key != nil {
		cipherText, e = sealObjectSecret(key, objectStorageSecrets{AccessKey: in.Config.AccessKey, SecretKey: in.Config.SecretKey})
		if e != nil {
			return e
		}
	}
	in.Config.Revision = old.Revision + 1
	in.Config.UpdatedAt = now()
	syncStatus := "pending"
	if in.Config.Provider == "none" {
		syncStatus = "disabled"
	}
	if !s.syncRunMu.TryLock() {
		return fail(409, "OBJECT_STORAGE_SYNC_BUSY")
	}
	defer s.syncRunMu.Unlock()
	e = txDo(r.Context(), s.DB, func(tx *sql.Tx) error {
		_, err := tx.ExecContext(r.Context(), `UPDATE object_storage_config SET provider=?,endpoint=?,region=?,bucket=?,app_id=?,secret_ciphertext=?,public_base=?,prefix=?,revision=?,updated_at=?,full_sync_at=NULL,last_sync_status=?,last_sync_error='' WHERE id=1`, in.Config.Provider, in.Config.Endpoint, in.Config.Region, in.Config.Bucket, in.Config.AppID, cipherText, in.Config.PublicBase, in.Config.Prefix, in.Config.Revision, in.Config.UpdatedAt, syncStatus)
		if err != nil {
			return err
		}
		if _, err = tx.ExecContext(r.Context(), `UPDATE object_storage_sync SET status='pending',last_error='',updated_at=?`, in.Config.UpdatedAt); err != nil {
			return err
		}
		return auditTx(tx, r, "object-storage.update", "instance")
	})
	if e != nil {
		return e
	}
	s.objectMu.Lock()
	s.objectStore = store
	in.Config.FullSyncAt = nil
	in.Config.LastStatus, in.Config.LastError = syncStatus, ""
	s.objectConfig = in.Config
	s.objectMu.Unlock()
	response := s.objectStorageResponse(in.Config)
	if store != nil {
		task, err := s.enqueueObjectSync(r.Context(), "all", "", "config", nil)
		if err != nil {
			return err
		}
		response["syncTask"] = task
	}
	respond(w, r, 200, response)
	return nil
}

// adminSyncObjectStorage 手动触发一次全量对象存储同步（仅 owner）：记录审核日志后排队任务并立即返回 202。
func (s *Server) adminSyncObjectStorage(w http.ResponseWriter, r *http.Request) error {
	if e := requireAdmin(r, "owner"); e != nil {
		return e
	}
	if e := txDo(r.Context(), s.DB, func(tx *sql.Tx) error {
		return auditTx(tx, r, "object-storage.sync", "instance")
	}); e != nil {
		return e
	}
	task, err := s.enqueueObjectSync(r.Context(), "all", "", "manual", nil)
	if err != nil {
		return err
	}
	respond(w, r, 202, task)
	return nil
}

// RegisterObjectStorageRoutes 在管理端路由组下注册对象存储配置查询/更新、连通性测试、全量同步与任务查询接口
// （外层已通过管理员会话鉴权，各 handler 内部再校验角色权限）。
func (s *Server) RegisterObjectStorageRoutes(r chi.Router) {
	r.Get("/object-storage", wrap(s.adminObjectStorage))
	r.Put("/object-storage", wrap(s.adminUpdateObjectStorage))
	r.Post("/object-storage/test", wrap(s.adminTestObjectStorage))
	r.Post("/object-storage/sync", wrap(s.adminSyncObjectStorage))
	r.Get("/object-storage/sync/{task}", wrap(s.adminObjectSyncTask))
}
