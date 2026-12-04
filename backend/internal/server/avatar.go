package server

import (
	"bytes"
	"context"
	"crypto/sha256"
	"database/sql"
	"encoding/hex"
	"io"
	"net/http"
	"os"
	"path/filepath"
	"strings"
	"time"
)

// maxAvatarBytes 单张自定义头像上传的体积上限（4 MiB）。
const maxAvatarBytes = 4 << 20

const avatarUpdatedAtHeader = "X-Nora-Avatar-Updated-At"

// userAvatar 描述用户当前在云端保存的头像元数据。
type userAvatar struct {
	Kind      string
	PresetID  string
	Hash      string
	Mime      string
	UpdatedAt int64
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
	if kind == "custom" && a.Hash != "" {
		out["hash"] = a.Hash
		if a.Mime != "" {
			out["mime"] = a.Mime
		}
	}
	return out
}

// loadUserAvatar 按用户 ID 读取当前头像元数据。
func (s *Server) loadUserAvatar(ctx context.Context, userID string) (userAvatar, error) {
	var a userAvatar
	err := s.DB.QueryRowContext(
		ctx,
		`SELECT avatar_kind,avatar_preset,avatar_hash,avatar_mime,avatar_updated_at FROM users WHERE id=?`,
		userID,
	).Scan(&a.Kind, &a.PresetID, &a.Hash, &a.Mime, &a.UpdatedAt)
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

// detectAvatarImage 通过文件头魔数识别 PNG / JPEG / WebP 图片，不信任客户端扩展名或 Content-Type。
func detectAvatarImage(data []byte) (mime string, ext string, ok bool) {
	if len(data) >= 8 && bytes.Equal(data[:8], []byte{0x89, 'P', 'N', 'G', '\r', '\n', 0x1a, '\n'}) {
		return "image/png", ".png", true
	}
	if len(data) >= 3 && data[0] == 0xff && data[1] == 0xd8 && data[2] == 0xff {
		return "image/jpeg", ".jpg", true
	}
	if len(data) >= 12 && string(data[:4]) == "RIFF" && string(data[8:12]) == "WEBP" {
		return "image/webp", ".webp", true
	}
	return "", "", false
}

func avatarExtForMime(mime string) string {
	switch mime {
	case "image/png":
		return ".png"
	case "image/jpeg":
		return ".jpg"
	case "image/webp":
		return ".webp"
	default:
		return ""
	}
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
		return s.uploadCustomAvatar(w, r, p, updatedAt)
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

func (s *Server) uploadCustomAvatar(w http.ResponseWriter, r *http.Request, p principal, updatedAt int64) error {
	r.Body = http.MaxBytesReader(w, r.Body, maxAvatarBytes+(256<<10))
	reader, err := r.MultipartReader()
	if err != nil {
		return fail(400, "MULTIPART_REQUIRED")
	}
	var raw []byte
	for {
		part, next := reader.NextPart()
		if next == io.EOF {
			break
		}
		if next != nil {
			return fail(400, "INVALID_MULTIPART")
		}
		if part.FormName() != "file" {
			_, _ = io.Copy(io.Discard, io.LimitReader(part, 64<<10))
			part.Close()
			continue
		}
		if len(raw) > 0 {
			part.Close()
			return fail(400, "ONE_AVATAR_FILE_REQUIRED")
		}
		value, readErr := io.ReadAll(io.LimitReader(part, maxAvatarBytes+1))
		part.Close()
		if readErr != nil {
			return readErr
		}
		raw = value
	}
	if len(raw) == 0 {
		return fail(400, "AVATAR_FILE_REQUIRED")
	}
	if int64(len(raw)) > maxAvatarBytes {
		return fail(413, "AVATAR_SIZE_LIMIT")
	}
	mime, ext, ok := detectAvatarImage(raw)
	if !ok {
		return fail(400, "INVALID_AVATAR_FILE")
	}
	sum := sha256.Sum256(raw)
	hash := hex.EncodeToString(sum[:])

	root := filepath.Join(s.Config.DataDir, "avatars")
	if err := os.MkdirAll(root, 0700); err != nil {
		return err
	}
	target := filepath.Join(root, hash+ext)
	if _, statErr := os.Stat(target); os.IsNotExist(statErr) {
		temp, createErr := os.CreateTemp(root, "avatar-*")
		if createErr != nil {
			return createErr
		}
		tempPath := temp.Name()
		if _, writeErr := temp.Write(raw); writeErr != nil {
			temp.Close()
			os.Remove(tempPath)
			return writeErr
		}
		if closeErr := temp.Close(); closeErr != nil {
			os.Remove(tempPath)
			return closeErr
		}
		if renameErr := os.Rename(tempPath, target); renameErr != nil {
			os.Remove(tempPath)
			return renameErr
		}
	}

	return s.saveUserAvatar(w, r, p, userAvatar{
		Kind: "custom", Hash: hash, Mime: mime, UpdatedAt: updatedAt,
	})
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
		     avatar_updated_at=CASE WHEN ?=0 THEN MAX(avatar_updated_at+1, ?) ELSE ? END,
		     updated_at=MAX(updated_at, ?)
		 WHERE id=? AND (?=0 OR avatar_updated_at<?)`,
		next.Kind, next.PresetID, next.Hash, next.Mime,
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
	if avatar.Kind != "custom" || avatar.Hash == "" {
		return fail(404, "AVATAR_NOT_FOUND")
	}
	path := s.avatarFilePath(avatar.Hash, avatar.Mime)
	if path == "" {
		return fail(404, "AVATAR_NOT_FOUND")
	}
	etag := `"` + avatar.Hash + `"`
	if strings.TrimSpace(r.Header.Get("If-None-Match")) == etag {
		w.Header().Set("ETag", etag)
		w.Header().Set("Cache-Control", "private, max-age=3600")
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
	w.Header().Set("Content-Type", avatar.Mime)
	w.Header().Set("ETag", etag)
	w.Header().Set("Cache-Control", "private, max-age=3600")
	w.Header().Set("X-Content-Type-Options", "nosniff")
	w.WriteHeader(http.StatusOK)
	_, err = w.Write(data)
	return err
}
