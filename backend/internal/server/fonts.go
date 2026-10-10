package server

import (
	"crypto/sha256"
	"database/sql"
	"encoding/hex"
	"io"
	"net/http"
	"os"
	"path/filepath"
	"strings"
	"time"

	"github.com/go-chi/chi/v5"
)

// maxFontBytes 单个字体文件上传的体积上限（32 MiB）。
const maxFontBytes = 32 << 20

// validFontBytes 通过 sfnt 头签名判断字节内容是否为有效字体文件。
// OpenType 可以包含 TrueType 或 CFF 轮廓。文件名扩展名无法可靠标识轮廓格式，
// 因此以文件头的 sfnt 签名为准。
func validFontBytes(data []byte) bool {
	if len(data) < 4 {
		return false
	}
	// OpenType 可同时包含 TrueType 或 CFF 轮廓；扩展名不可靠，改用 sfnt 签名判定。
	switch string(data[:4]) {
	case "\x00\x01\x00\x00", "true", "ttcf":
		return true
	case "OTTO":
		return true
	default:
		return false
	}
}

// uploadFont POST 管理端 multipart：需 owner/admin/themes 管理权限。
// 流式解析表单，校验扩展名与 sfnt 签名后按内容 SHA-256 去重落盘（同内容
// 复用既有字体记录），写入 font_catalog、审计，并排队对象存储同步。
func (s *Server) uploadFont(w http.ResponseWriter, r *http.Request) error {
	if e := requireAdmin(r, "owner", "admin", "themes"); e != nil {
		return e
	}
	r.Body = http.MaxBytesReader(w, r.Body, maxFontBytes+(1<<20))
	reader, e := r.MultipartReader()
	if e != nil {
		return fail(400, "MULTIPART_REQUIRED")
	}
	var raw []byte
	var filename, name, family string
	for {
		part, next := reader.NextPart()
		if next == io.EOF {
			break
		}
		if next != nil {
			return next
		}
		value, readErr := io.ReadAll(io.LimitReader(part, maxFontBytes+1))
		part.Close()
		if readErr != nil {
			return readErr
		}
		switch part.FormName() {
		case "file":
			if len(raw) > 0 {
				return fail(400, "ONE_FONT_FILE_REQUIRED")
			}
			raw, filename = value, part.FileName()
		case "name":
			name = strings.TrimSpace(string(value))
		case "family":
			family = strings.TrimSpace(string(value))
		}
	}
	if len(raw) == 0 || name == "" || family == "" || len(name) > 160 || len(family) > 160 {
		return fail(400, "FONT_METADATA_REQUIRED")
	}
	if int64(len(raw)) > maxFontBytes {
		return fail(413, "FONT_SIZE_LIMIT")
	}
	ext := strings.ToLower(filepath.Ext(filename))
	if ext != ".ttf" && ext != ".otf" {
		return fail(400, "UNSUPPORTED_FONT_FILE")
	}
	format := strings.TrimPrefix(ext, ".")
	if !validFontBytes(raw) {
		return fail(400, "INVALID_FONT_FILE")
	}
	sum := sha256.Sum256(raw)
	hash := hex.EncodeToString(sum[:])
	root := filepath.Join(s.Config.DataDir, "font-blobs")
	if e = os.MkdirAll(root, 0700); e != nil {
		return e
	}
	temp, e := os.CreateTemp(root, "upload-*")
	if e != nil {
		return e
	}
	tempPath := temp.Name()
	defer os.Remove(tempPath)
	if _, e = temp.Write(raw); e == nil {
		e = temp.Sync()
	}
	if closeErr := temp.Close(); e == nil {
		e = closeErr
	}
	if e != nil {
		return e
	}
	final := filepath.Join(root, hash)
	if e = os.Link(tempPath, final); e != nil && !os.IsExist(e) {
		return e
	}
	fontID := id("font_")
	e = txDo(r.Context(), s.DB, func(tx *sql.Tx) error {
		var existing string
		if scanErr := tx.QueryRowContext(r.Context(), `SELECT id FROM font_catalog WHERE sha256=?`, hash).Scan(&existing); scanErr == nil {
			fontID = existing
			return nil
		} else if scanErr != sql.ErrNoRows {
			return scanErr
		}
		_, err := tx.ExecContext(r.Context(), `INSERT INTO font_catalog(id,name,family,format,sha256,size_bytes,storage_key,created_by,created_at) VALUES(?,?,?,?,?,?,?,?,?)`, fontID, name, family, format, hash, len(raw), hash, adminCurrent(r).ID, time.Now().UnixMilli())
		if err != nil {
			return err
		}
		return auditTx(tx, r, "font.upload", fontID)
	})
	if e != nil {
		return e
	}
	respond(w, r, 201, map[string]any{"id": fontID, "name": name, "family": family, "format": format, "sha256": hash, "sizeBytes": len(raw)})
	s.queueResourceSync("font", "fonts/"+hash+"."+format, final, "font/"+format, hash, int64(len(raw)))
	return nil
}

// adminListFonts GET 管理端：列出字体目录及对应的对象存储同步状态，
// 通过 adminRows 施加管理端鉴权。
func (s *Server) adminListFonts(w http.ResponseWriter, r *http.Request) error {
	return s.adminRows(w, r, `SELECT f.id,f.name,f.family,f.format,f.sha256,f.size_bytes,f.created_at,os.status AS oss_status,os.last_error AS oss_error
		FROM font_catalog f LEFT JOIN object_storage_sync os ON os.object_key='fonts/'||f.sha256||'.'||f.format AND os.sha256=f.sha256 AND os.size_bytes=f.size_bytes ORDER BY f.created_at DESC LIMIT 200`)
}

// adminDeleteFont DELETE 管理端：需 owner/admin/themes 管理权限。
// 事务内删除目录记录并审计，随后移除本地字体 blob 及对象存储远端对象，
// 远端删除失败时在同步表记录错误状态供后续重试。
func (s *Server) adminDeleteFont(w http.ResponseWriter, r *http.Request) error {
	if e := requireAdmin(r, "owner", "admin", "themes"); e != nil {
		return e
	}
	idValue := chi.URLParam(r, "id")
	var key, format string
	e := txDo(r.Context(), s.DB, func(tx *sql.Tx) error {
		if scanErr := tx.QueryRowContext(r.Context(), `SELECT storage_key,format FROM font_catalog WHERE id=?`, idValue).Scan(&key, &format); scanErr == sql.ErrNoRows {
			return fail(404, "FONT_NOT_FOUND")
		} else if scanErr != nil {
			return scanErr
		}
		if _, deleteErr := tx.ExecContext(r.Context(), `DELETE FROM font_catalog WHERE id=?`, idValue); deleteErr != nil {
			return deleteErr
		}
		return auditTx(tx, r, "font.delete", idValue)
	})
	if e != nil {
		return e
	}
	s.syncRunMu.Lock()
	defer s.syncRunMu.Unlock()
	_ = os.Remove(filepath.Join(s.Config.DataDir, "font-blobs", key))
	if store, _ := s.currentObjectStorage(); store != nil {
		remoteKey := "fonts/" + key + "." + format
		if deleteErr := store.Delete(r.Context(), remoteKey); deleteErr == nil {
			_, _ = s.DB.ExecContext(r.Context(), `DELETE FROM object_storage_sync WHERE object_key=?`, remoteKey)
		} else {
			_, _ = s.DB.ExecContext(r.Context(), `UPDATE object_storage_sync SET status='error',last_error=?,updated_at=? WHERE object_key=?`, deleteErr.Error(), now(), remoteKey)
		}
	}
	respond(w, r, 200, map[string]bool{"deleted": true})
	return nil
}

// publicFonts GET /api/v1/fonts：按主题访问策略放行（themeAccess 控制匿名
// 或需登录），返回字体目录；客户端声明支持对象存储下载时附带临时链接。
func (s *Server) publicFonts(w http.ResponseWriter, r *http.Request) error {
	return s.themeAccess(func(w http.ResponseWriter, r *http.Request) error {
		rows, e := s.DB.QueryContext(r.Context(), `SELECT id,name,family,format,sha256,size_bytes FROM font_catalog ORDER BY name,id LIMIT 200`)
		if e != nil {
			return e
		}
		defer rows.Close()
		items := make([]map[string]any, 0)
		for rows.Next() {
			var idValue, name, family, format, hash string
			var size int64
			if e = rows.Scan(&idValue, &name, &family, &format, &hash, &size); e != nil {
				return e
			}
			items = append(items, map[string]any{"id": idValue, "name": name, "family": family, "format": format, "sha256": hash, "sizeBytes": size})
			if wantsObjectStorageDownload(r) {
				if remote := s.temporaryObjectURL(r.Context(), "fonts/"+hash+"."+format); remote != "" {
					items[len(items)-1]["downloadUrl"] = remote
				}
			}
		}
		if e = rows.Err(); e != nil {
			return e
		}
		respond(w, r, 200, map[string]any{"items": items, "limit": 200})
		return nil
	})(w, r)
}

// publicFontDownload GET /api/v1/fonts/{id}/download：按主题访问策略放行。
// 客户端声明支持对象存储下载时优先 302 跳转到临时签名链接，
// 否则从本地 font-blobs 目录按记录大小截断回传。
func (s *Server) publicFontDownload(w http.ResponseWriter, r *http.Request) error {
	return s.themeAccess(func(w http.ResponseWriter, r *http.Request) error {
		var key, format string
		var size int64
		if e := s.DB.QueryRowContext(r.Context(), `SELECT storage_key,format,size_bytes FROM font_catalog WHERE id=?`, chi.URLParam(r, "id")).Scan(&key, &format, &size); e == sql.ErrNoRows {
			return fail(404, "FONT_NOT_FOUND")
		} else if e != nil {
			return e
		}
		if wantsObjectStorageDownload(r) {
			remoteKey := "fonts/" + key + "." + format
			if remote := s.temporaryObjectURL(r.Context(), remoteKey); remote != "" {
				http.Redirect(w, r, remote, http.StatusFound)
				return nil
			}
		}
		file, e := os.Open(filepath.Join(s.Config.DataDir, "font-blobs", key))
		if e != nil {
			return fail(404, "FONT_FILE_NOT_FOUND")
		}
		defer file.Close()
		w.Header().Set("Cache-Control", "no-store")
		w.Header().Set("X-Content-Type-Options", "nosniff")
		w.Header().Set("Content-Type", "font/"+format)
		w.Header().Set("Content-Disposition", `attachment; filename="font.`+format+`"`)
		http.ServeContent(w, r, "font."+format, time.Time{}, io.NewSectionReader(file, 0, size))
		return nil
	})(w, r)
}
