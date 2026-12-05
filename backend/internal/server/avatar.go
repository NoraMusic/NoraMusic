package server

import (
	"context"
	"crypto/sha256"
	"database/sql"
	"encoding/binary"
	"encoding/hex"
	"errors"
	"io"
	"net/http"
	"os"
	"path/filepath"
	"strings"
	"time"
)

const (
	maxAvatarBytes         = 4 << 20
	maxAvatarOriginalBytes = 16 << 20
	avatarUpdatedAtHeader  = "X-Nora-Avatar-Updated-At"
	userAvatarColumns      = `avatar_kind,avatar_preset,avatar_hash,avatar_mime,avatar_original_hash,avatar_original_mime,avatar_updated_at`
	avatarImagesPath       = "/account/avatar/images"
	avatarOriginalPath     = "/account/avatar/original"
)

type avatarImage struct {
	Hash string
	Mime string
}

// userAvatar 描述用户当前在云端保存的头像元数据。
type userAvatar struct {
	Kind      string
	PresetID  string
	Cropped   avatarImage
	Original  avatarImage
	UpdatedAt int64
}

func (a *userAvatar) scanTargets() []any {
	return []any{&a.Kind, &a.PresetID, &a.Cropped.Hash, &a.Cropped.Mime, &a.Original.Hash, &a.Original.Mime, &a.UpdatedAt}
}

// avatarValue 将数据库头像记录转换为对外 JSON 视图。
func avatarValue(a userAvatar) map[string]any {
	kind := a.Kind
	if kind != "preset" && kind != "custom" {
		kind = "none"
	}
	out := map[string]any{
		"kind":      kind,
		"updatedAt": a.UpdatedAt,
	}
	if kind == "preset" && a.PresetID != "" {
		out["presetId"] = a.PresetID
	}
	if kind == "custom" && a.Cropped.Hash != "" {
		out["hash"] = a.Cropped.Hash
		if a.Cropped.Mime != "" {
			out["mime"] = a.Cropped.Mime
		}
		if a.Original.Hash != "" {
			out["originalHash"] = a.Original.Hash
		}
	}
	return out
}

// loadUserAvatar 按用户 ID 读取当前头像元数据。
func (s *Server) loadUserAvatar(ctx context.Context, userID string) (userAvatar, error) {
	var a userAvatar
	err := s.DB.QueryRowContext(
		ctx,
		`SELECT `+userAvatarColumns+` FROM users WHERE id=?`,
		userID,
	).Scan(a.scanTargets()...)
	return a, err
}

// validAvatarPresetID 校验内置头像 ID（仅允许小写字母、数字、连字符和下划线，1-64 字符）。
func validAvatarPresetID(value string) bool {
	if len(value) == 0 || len(value) > 64 {
		return false
	}
	for _, r := range value {
		if !((r >= 'a' && r <= 'z') || (r >= '0' && r <= '9') || r == '_' || r == '-') {
			return false
		}
	}
	return true
}

func avatarExtForMime(mime string) string {
	switch mime {
	case "image/png":
		return ".png"
	case "image/jpeg":
		return ".jpg"
	case "image/webp":
		return ".webp"
	case "image/gif":
		return ".gif"
	case "image/bmp":
		return ".bmp"
	case "image/avif":
		return ".avif"
	case "image/heif":
		return ".heif"
	default:
		return ""
	}
}

// detectAvatarImage 根据文件头识别图片，不信任客户端提供的 MIME 和文件名。
func detectAvatarImage(data []byte) string {
	mime := http.DetectContentType(data)
	if avatarExtForMime(mime) != "" {
		return mime
	}
	if len(data) < 16 || string(data[4:8]) != "ftyp" {
		return ""
	}
	end := min(int64(binary.BigEndian.Uint32(data)), int64(len(data)), 512)
	for offset := int64(8); offset+4 <= end; offset += 4 {
		if offset == 12 { // minor version
			continue
		}
		switch string(data[offset : offset+4]) {
		case "avif", "avis":
			return "image/avif"
		case "heic", "heix", "hevc", "hevx", "mif1", "msf1":
			mime = "image/heif"
		}
	}
	if mime == "image/heif" {
		return mime
	}
	return ""
}

func (s *Server) avatarFilePath(hash, mime string) string {
	ext := avatarExtForMime(mime)
	if hash == "" || ext == "" {
		return ""
	}
	return filepath.Join(s.Config.DataDir, "avatars", hash+ext)
}

// putAccountAvatar 处理 PUT /api/v1/account/avatar：需登录态。
// - Content-Type 为 multipart/form-data 时接收自定义头像图片上传（校验魔数与体积上限并按 SHA-256 原子落盘）；
// - Content-Type 为 application/json 时切换内置头像预设（kind=preset）或清空（kind=none）。
// - X-Nora-Avatar-Updated-At 传入修改时的 Unix 毫秒时间戳。旧客户端可省略。
func (s *Server) putAccountAvatar(w http.ResponseWriter, r *http.Request) error {
	p := current(r)
	updatedAt, err := accountEditTime(r, avatarUpdatedAtHeader, "INVALID_AVATAR_UPDATED_AT")
	if err != nil {
		return err
	}
	ct := strings.ToLower(r.Header.Get("Content-Type"))
	if strings.HasPrefix(ct, "multipart/form-data") {
		return s.uploadCustomAvatar(w, r, p, updatedAt, false)
	}
	var input struct {
		Kind     string `json:"kind"`
		PresetID string `json:"presetId"`
	}
	if err := decode(r, &input); err != nil {
		return err
	}
	kind := strings.TrimSpace(input.Kind)
	preset := strings.TrimSpace(input.PresetID)
	switch kind {
	case "preset":
		if !validAvatarPresetID(preset) {
			return fail(400, "INVALID_AVATAR_PRESET")
		}
	case "none", "":
		kind = ""
		preset = ""
	default:
		return fail(400, "INVALID_AVATAR_KIND")
	}
	return s.saveUserAvatar(w, r, p, userAvatar{
		Kind: kind, PresetID: preset, UpdatedAt: updatedAt,
	})
}

// 使用独立路由，避免旧服务端忽略原图字段并把裁剪图保存成单图版本。
func (s *Server) putAccountAvatarImages(w http.ResponseWriter, r *http.Request) error {
	updatedAt, err := accountEditTime(r, avatarUpdatedAtHeader, "INVALID_AVATAR_UPDATED_AT")
	if err != nil {
		return err
	}
	return s.uploadCustomAvatar(w, r, current(r), updatedAt, true)
}

func (s *Server) uploadCustomAvatar(w http.ResponseWriter, r *http.Request, p principal, updatedAt int64, withOriginal bool) error {
	bodyLimit := int64(maxAvatarBytes + (256 << 10))
	if withOriginal {
		bodyLimit += maxAvatarOriginalBytes
	}
	r.Body = http.MaxBytesReader(w, r.Body, bodyLimit)
	reader, err := r.MultipartReader()
	if err != nil {
		return fail(400, "MULTIPART_REQUIRED")
	}
	var cropped, original []byte
	for {
		part, err := reader.NextPart()
		if err == io.EOF {
			break
		}
		if err != nil {
			return avatarMultipartError(err)
		}
		var image *[]byte
		var limit int64
		var sizeCode, duplicateCode string
		switch part.FormName() {
		case "file":
			image, limit = &cropped, maxAvatarBytes
			sizeCode, duplicateCode = "AVATAR_SIZE_LIMIT", "ONE_AVATAR_FILE_REQUIRED"
		case "original":
			if !withOriginal {
				continue
			}
			image, limit = &original, maxAvatarOriginalBytes
			sizeCode, duplicateCode = "AVATAR_ORIGINAL_SIZE_LIMIT", "ONE_AVATAR_ORIGINAL_REQUIRED"
		default:
			continue
		}
		if *image != nil {
			return fail(400, duplicateCode)
		}
		*image, err = io.ReadAll(io.LimitReader(part, limit+1))
		if err != nil {
			return avatarMultipartError(err)
		}
		if int64(len(*image)) > limit {
			return fail(413, sizeCode)
		}
	}
	if len(cropped) == 0 {
		return fail(400, "AVATAR_FILE_REQUIRED")
	}
	next := userAvatar{Kind: "custom", Cropped: inspectAvatarImage(cropped), UpdatedAt: updatedAt}
	if next.Cropped.Mime == "" {
		return fail(400, "INVALID_AVATAR_FILE")
	}
	if withOriginal {
		if len(original) == 0 {
			return fail(400, "AVATAR_ORIGINAL_REQUIRED")
		}
		next.Original = inspectAvatarImage(original)
		if next.Original.Mime == "" {
			return fail(400, "INVALID_AVATAR_ORIGINAL")
		}
	}

	root := filepath.Join(s.Config.DataDir, "avatars")
	if err := os.MkdirAll(root, 0700); err != nil {
		return err
	}
	if err := storeAvatarImage(s.avatarFilePath(next.Cropped.Hash, next.Cropped.Mime), cropped); err != nil {
		return err
	}
	if withOriginal {
		if err := storeAvatarImage(s.avatarFilePath(next.Original.Hash, next.Original.Mime), original); err != nil {
			return err
		}
	}
	return s.saveUserAvatar(w, r, p, next)
}

func avatarMultipartError(err error) error {
	var limitErr *http.MaxBytesError
	if errors.As(err, &limitErr) {
		return fail(413, "AVATAR_UPLOAD_SIZE_LIMIT")
	}
	return fail(400, "INVALID_MULTIPART")
}

func inspectAvatarImage(data []byte) avatarImage {
	mime := detectAvatarImage(data)
	if mime == "" {
		return avatarImage{}
	}
	sum := sha256.Sum256(data)
	return avatarImage{Hash: hex.EncodeToString(sum[:]), Mime: mime}
}

func storeAvatarImage(target string, data []byte) error {
	if _, err := os.Stat(target); !os.IsNotExist(err) {
		return err
	}
	temp, err := os.CreateTemp(filepath.Dir(target), "avatar-*")
	if err != nil {
		return err
	}
	defer os.Remove(temp.Name())
	if _, err := temp.Write(data); err != nil {
		temp.Close()
		return err
	}
	if err := temp.Close(); err != nil {
		return err
	}
	return os.Rename(temp.Name(), target)
}

// saveUserAvatar 原子比较修改时间并返回当前云端版本。同一时间保留已写入的头像。
func (s *Server) saveUserAvatar(w http.ResponseWriter, r *http.Request, p principal, next userAvatar) error {
	receivedAt := now()
	ctx, cancel := context.WithTimeout(r.Context(), 10*time.Second)
	defer cancel()
	// 未携带修改时间的旧客户端仍可更新，服务端为其分配递增时间。
	_, err := s.DB.ExecContext(
		ctx,
		`UPDATE users
		 SET avatar_kind=?, avatar_preset=?, avatar_hash=?, avatar_mime=?,
		     avatar_original_hash=?, avatar_original_mime=?,
		     avatar_updated_at=CASE WHEN ?=0 THEN MAX(avatar_updated_at+1, ?) ELSE ? END,
		     updated_at=MAX(updated_at, ?)
		 WHERE id=? AND (?=0 OR avatar_updated_at<?)`,
		next.Kind, next.PresetID, next.Cropped.Hash, next.Cropped.Mime,
		next.Original.Hash, next.Original.Mime,
		next.UpdatedAt, receivedAt, next.UpdatedAt, receivedAt,
		p.UserID, next.UpdatedAt, next.UpdatedAt,
	)
	if err != nil {
		return err
	}
	profile, err := s.loadAccountProfile(ctx, p.UserID)
	if err != nil {
		return err
	}
	respond(w, r, 200, map[string]any{
		"avatar":  avatarValue(profile.Avatar),
		"account": accountValue(p.UserID, p.Email, p.Role, profile),
	})
	return nil
}

// getAccountAvatar 处理 GET /api/v1/account/avatar：需登录态。
// 返回当前用户已上传的自定义头像二进制内容，支持 ETag / If-None-Match 协商缓存。
func (s *Server) getAccountAvatar(w http.ResponseWriter, r *http.Request) error {
	return s.serveAccountAvatarImage(w, r, false)
}

func (s *Server) getAccountAvatarOriginal(w http.ResponseWriter, r *http.Request) error {
	return s.serveAccountAvatarImage(w, r, true)
}

func (s *Server) serveAccountAvatarImage(w http.ResponseWriter, r *http.Request, original bool) error {
	p := current(r)
	ctx, cancel := context.WithTimeout(r.Context(), 10*time.Second)
	defer cancel()
	avatar, err := s.loadUserAvatar(ctx, p.UserID)
	if err != nil {
		if err == sql.ErrNoRows {
			return fail(404, "AVATAR_NOT_FOUND")
		}
		return err
	}
	if avatar.Kind != "custom" {
		return fail(404, "AVATAR_NOT_FOUND")
	}
	image := avatar.Cropped
	if original {
		image = avatar.Original
	}
	return s.serveAvatarImage(w, r, image, "private, max-age=3600")
}

func (s *Server) serveAvatarImage(w http.ResponseWriter, r *http.Request, image avatarImage, cacheControl string) error {
	path := s.avatarFilePath(image.Hash, image.Mime)
	if path == "" {
		return fail(404, "AVATAR_NOT_FOUND")
	}
	etag := `"` + image.Hash + `"`
	if strings.TrimSpace(r.Header.Get("If-None-Match")) == etag {
		w.Header().Set("ETag", etag)
		w.Header().Set("Cache-Control", cacheControl)
		w.WriteHeader(http.StatusNotModified)
		return nil
	}
	data, err := os.ReadFile(path)
	if err != nil {
		if os.IsNotExist(err) {
			return fail(404, "AVATAR_NOT_FOUND")
		}
		return err
	}
	w.Header().Set("Content-Type", image.Mime)
	w.Header().Set("ETag", etag)
	w.Header().Set("Cache-Control", cacheControl)
	w.Header().Set("X-Content-Type-Options", "nosniff")
	w.WriteHeader(http.StatusOK)
	_, err = w.Write(data)
	return err
}
