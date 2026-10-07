package server

import (
	"archive/zip"
	"bytes"
	"crypto/sha256"
	"database/sql"
	"encoding/hex"
	"encoding/json"
	"fmt"
	"github.com/go-chi/chi/v5"
	"io"
	"net/http"
	"os"
	"path"
	"path/filepath"
	"regexp"
	"strconv"
	"strings"
	"time"
)

var themeIDPattern = regexp.MustCompile(`^[a-zA-Z0-9][a-zA-Z0-9_-]{0,63}$`)
var themeVersionPattern = regexp.MustCompile(`^[0-9]{1,5}\.[0-9]{1,5}\.[0-9]{1,5}$`)

type themeManifest struct {
	SchemaVersion int    `json:"schemaVersion"`
	ID            string `json:"id"`
	Name          string `json:"name"`
	Version       string `json:"version"`
	Author        struct {
		Name string `json:"name"`
	} `json:"author"`
	Description       string   `json:"description"`
	Tags              []string `json:"tags"`
	BrightnessSupport string   `json:"brightnessSupport"` // "light", "dark", or "dual"
	Category          string   `json:"category"`          // e.g., "anime", "chinese", "minimal"
}
type checkedTheme struct {
	Manifest                 themeManifest
	ManifestJSON, ConfigJSON string
	Expanded                 int64
	Colors                   []int64
}

func safeThemePath(name string) bool {
	return name != "" && len(name) <= 240 && !strings.ContainsAny(name, "\\\x00:") && !strings.HasPrefix(name, "/") && path.Clean(name) == name && name != ".." && !strings.HasPrefix(name, "../")
}
func checkThemePackage(raw []byte) (checkedTheme, error) {
	var out checkedTheme
	z, e := zip.NewReader(bytes.NewReader(raw), int64(len(raw)))
	if e != nil {
		return out, fail(400, "INVALID_THEME_ARCHIVE")
	}
	if len(z.File) > 512 {
		return out, fail(400, "THEME_TOO_MANY_FILES")
	}
	files := map[string][]byte{}
	seen := map[string]bool{}
	for _, f := range z.File {
		name := strings.TrimSuffix(f.Name, "/")
		fold := strings.ToLower(name)
		if !safeThemePath(name) || seen[fold] || f.Mode()&os.ModeSymlink != 0 || f.Mode()&os.ModeType != 0 && !f.FileInfo().IsDir() {
			return out, fail(400, "UNSAFE_THEME_PATH")
		}
		seen[fold] = true
		if f.FileInfo().IsDir() {
			continue
		}
		ext := strings.ToLower(path.Ext(name))
		switch ext {
		case ".json", ".png", ".jpg", ".jpeg", ".webp", ".ttf", ".otf":
		default:
			return out, fail(400, "UNSUPPORTED_THEME_FILE")
		}
		if f.UncompressedSize64 > 32<<20 || f.UncompressedSize64 > 200*max(f.CompressedSize64, 1) {
			return out, fail(400, "THEME_EXPANSION_LIMIT")
		}
		out.Expanded += int64(f.UncompressedSize64)
		if out.Expanded > 128<<20 {
			return out, fail(400, "THEME_EXPANSION_LIMIT")
		}
		rc, e := f.Open()
		if e != nil {
			return out, e
		}
		data, e := io.ReadAll(io.LimitReader(rc, 32<<20+1))
		rc.Close()
		if e != nil || len(data) > 32<<20 {
			return out, fail(400, "INVALID_THEME_FILE")
		}
		files[name] = data
	}
	manifest, ok := files["manifest.json"]
	if !ok || len(manifest) > 64<<10 {
		return out, fail(400, "THEME_MANIFEST_REQUIRED")
	}
	if e = json.Unmarshal(manifest, &out.Manifest); e != nil {
		return out, fail(400, "INVALID_THEME_MANIFEST")
	}
	m := out.Manifest
	if m.SchemaVersion != 2 || !themeIDPattern.MatchString(m.ID) || !themeVersionPattern.MatchString(m.Version) || strings.TrimSpace(m.Name) == "" || len(m.Name) > 160 || len(m.Description) > 2000 || len(m.Author.Name) > 160 || len(m.Tags) > 12 {
		return out, fail(400, "INVALID_THEME_MANIFEST")
	}
	// Validate brightnessSupport: must be empty, "light", "dark", or "dual"
	if m.BrightnessSupport != "" && m.BrightnessSupport != "light" && m.BrightnessSupport != "dark" && m.BrightnessSupport != "dual" {
		return out, fail(400, "INVALID_BRIGHTNESS_SUPPORT")
	}
	// Validate category: optional, max 64 chars
	if len(m.Category) > 64 {
		return out, fail(400, "INVALID_CATEGORY")
	}
	for _, tag := range m.Tags {
		if len(tag) > 64 {
			return out, fail(400, "INVALID_THEME_MANIFEST")
		}
	}
	cfg, ok := files["theme.json"]
	if !ok || len(cfg) > 1<<20 {
		return out, fail(400, "THEME_CONFIG_REQUIRED")
	}
	var doc map[string]any
	if e = json.Unmarshal(cfg, &doc); e != nil || doc == nil {
		return out, fail(400, "INVALID_THEME_CONFIG")
	}
	colors, ok := doc["colors"].(map[string]any)
	if !ok || len(colors) == 0 {
		return out, fail(400, "THEME_COLORS_REQUIRED")
	}
	colorPattern := regexp.MustCompile(`^#[a-fA-F0-9]{6}([a-fA-F0-9]{2})?$`)
	for _, value := range colors {
		color, ok := value.(string)
		if !ok || !colorPattern.MatchString(color) {
			return out, fail(400, "INVALID_THEME_COLOR")
		}
	}
	var walk func(any, string) error
	walk = func(v any, key string) error {
		switch x := v.(type) {
		case map[string]any:
			for k, item := range x {
				lower := strings.ToLower(k)
				if strings.HasPrefix(lower, "script") || strings.HasSuffix(lower, "script") || strings.HasPrefix(lower, "lua") {
					return fail(400, "THEME_SCRIPTS_DISABLED")
				}
				if e := walk(item, k); e != nil {
					return e
				}
			}
		case []any:
			for _, item := range x {
				if e := walk(item, key); e != nil {
					return e
				}
			}
		case string:
			if strings.Contains(x, "://") || strings.HasPrefix(x, "data:") || strings.HasPrefix(x, "file:") {
				return fail(400, "EXTERNAL_THEME_RESOURCE")
			}
			if key == "path" || key == "background" || key == "backgroundImage" || key == "preview" {
				if !safeThemePath(x) || files[x] == nil {
					return fail(400, "MISSING_THEME_RESOURCE")
				}
			}
		}
		return nil
	}
	if e = walk(doc, ""); e != nil {
		return out, e
	}
	var manifestDoc map[string]any
	json.Unmarshal(manifest, &manifestDoc)
	if e = walk(manifestDoc, ""); e != nil {
		return out, e
	}
	out.ManifestJSON = string(manifest)
	out.ConfigJSON = string(cfg)
	return out, nil
}
func (s *Server) uploadTheme(w http.ResponseWriter, r *http.Request) error {
	if e := requireAdmin(r, "owner", "admin", "themes"); e != nil {
		return e
	}
	p, e := s.securityPolicy()
	if e != nil {
		return e
	}
	r.Body = http.MaxBytesReader(w, r.Body, (p.MaxThemeMiB<<20)+(1<<20))
	reader, e := r.MultipartReader()
	if e != nil {
		return fail(400, "MULTIPART_REQUIRED")
	}
	part, e := reader.NextPart()
	if e != nil || part.FormName() != "file" {
		return fail(400, "THEME_FILE_REQUIRED")
	}
	raw, e := io.ReadAll(io.LimitReader(part, (p.MaxThemeMiB<<20)+1))
	part.Close()
	if e != nil || int64(len(raw)) > p.MaxThemeMiB<<20 {
		return fail(413, "THEME_SIZE_LIMIT")
	}
	if _, e = reader.NextPart(); e != io.EOF {
		return fail(400, "ONE_THEME_FILE_REQUIRED")
	}
	checked, e := checkThemePackage(raw)
	if e != nil {
		return e
	}
	m := checked.Manifest
	sum := sha256.Sum256(raw)
	hash := hex.EncodeToString(sum[:])
	root := filepath.Join(s.Config.DataDir, "theme-blobs")
	if e = os.MkdirAll(root, 0700); e != nil {
		return e
	}
	file, e := os.CreateTemp(root, "upload-*")
	if e != nil {
		return e
	}
	temp := file.Name()
	defer os.Remove(temp)
	_, e = file.Write(raw)
	if e == nil {
		e = file.Sync()
	}
	closeErr := file.Close()
	if e == nil {
		e = closeErr
	}
	if e != nil {
		return e
	}
	final := filepath.Join(root, hash+".noratheme")
	if e = os.Link(temp, final); e != nil && !os.IsExist(e) {
		return e
	}
	tid, vid := id("thm_"), id("thv_")
	tags, _ := json.Marshal(m.Tags)
	e = txDo(r.Context(), s.DB, func(tx *sql.Tx) error {
		err := tx.QueryRowContext(r.Context(), `SELECT id FROM theme_catalog WHERE package_id=?`, m.ID).Scan(&tid)
		if err != nil && err != sql.ErrNoRows {
			return err
		}
		if err == sql.ErrNoRows {
			if _, err = tx.ExecContext(r.Context(), `INSERT INTO theme_catalog(id,package_id,name,author,description,tags,created_by,created_at) VALUES(?,?,?,?,?,?,?,?)`, tid, m.ID, m.Name, m.Author.Name, m.Description, string(tags), adminCurrent(r).ID, now()); err != nil {
				return err
			}
		}
		var n int
		if err = tx.QueryRowContext(r.Context(), `SELECT count(*) FROM theme_versions WHERE theme_id=? AND version=?`, tid, m.Version).Scan(&n); err != nil {
			return err
		}
		if n > 0 {
			return fail(409, "THEME_VERSION_EXISTS")
		}
		if _, err = tx.ExecContext(r.Context(), `INSERT INTO theme_versions VALUES(?,?,?,?,?,?,?,?,?,'draft',?)`, vid, tid, m.Version, hash, len(raw), checked.Expanded, hash+".noratheme", checked.ConfigJSON, checked.ManifestJSON, now()); err != nil {
			return err
		}
		return auditTx(tx, r, "theme.upload", vid)
	})
	if e != nil {
		return e
	}
	respond(w, r, 201, map[string]any{"id": tid, "versionId": vid, "version": m.Version, "sha256": hash, "status": "draft"})
	s.queueResourceSync("theme", "themes/"+hash+".noratheme", final, "application/octet-stream", hash, int64(len(raw)))
	return nil
}
func (s *Server) adminListThemes(w http.ResponseWriter, r *http.Request) error {
	// A catalog is the unit managed by the admin page. Versions are release
	// records belonging to that catalog and must not turn one theme into many
	// rows in the main list.
	return s.adminRows(w, r, `SELECT c.id,c.package_id,c.name,c.author,c.description,c.published_version,
		(SELECT v.version FROM theme_versions v WHERE v.theme_id=c.id ORDER BY v.created_at DESC,v.id DESC LIMIT 1) AS latest_version,
		(SELECT v.status FROM theme_versions v WHERE v.theme_id=c.id ORDER BY v.created_at DESC,v.id DESC LIMIT 1) AS latest_status,
		(SELECT os.status FROM theme_versions sv LEFT JOIN object_storage_sync os ON os.object_key='themes/'||sv.sha256||'.noratheme' AND os.sha256=sv.sha256 AND os.size_bytes=sv.size_bytes WHERE sv.theme_id=c.id ORDER BY sv.created_at DESC,sv.id DESC LIMIT 1) AS oss_status,
		(SELECT os.last_error FROM theme_versions sv LEFT JOIN object_storage_sync os ON os.object_key='themes/'||sv.sha256||'.noratheme' WHERE sv.theme_id=c.id ORDER BY sv.created_at DESC,sv.id DESC LIMIT 1) AS oss_error,
		COUNT(v.id) AS version_count,MAX(v.created_at) AS updated_at
		FROM theme_catalog c LEFT JOIN theme_versions v ON v.theme_id=c.id
		GROUP BY c.id,c.package_id,c.name,c.author,c.description,c.published_version
		ORDER BY updated_at DESC,c.created_at DESC LIMIT 200`)
}
func (s *Server) adminPublishTheme(w http.ResponseWriter, r *http.Request) error {
	if e := requireAdmin(r, "owner", "admin", "themes"); e != nil {
		return e
	}
	var in struct {
		Version string `json:"version"`
	}
	if e := decode(r, &in); e != nil {
		return e
	}
	tid := chi.URLParam(r, "id")
	e := txDo(r.Context(), s.DB, func(tx *sql.Tx) error {
		var status string
		if e := tx.QueryRowContext(r.Context(), `SELECT status FROM theme_versions WHERE theme_id=? AND version=?`, tid, in.Version).Scan(&status); e == sql.ErrNoRows {
			return fail(404, "THEME_VERSION_NOT_FOUND")
		} else if e != nil {
			return e
		}
		if status == "withdrawn" {
			return fail(409, "THEME_VERSION_WITHDRAWN")
		}
		if _, e := tx.ExecContext(r.Context(), `UPDATE theme_versions SET status='published' WHERE theme_id=? AND version=?`, tid, in.Version); e != nil {
			return e
		}
		if _, e := tx.ExecContext(r.Context(), `UPDATE theme_catalog SET published_version=? WHERE id=?`, in.Version, tid); e != nil {
			return e
		}
		return auditTx(tx, r, "theme.publish", tid+"@"+in.Version)
	})
	if e != nil {
		return e
	}
	respond(w, r, 200, map[string]bool{"published": true})
	return nil
}
func (s *Server) adminWithdrawTheme(w http.ResponseWriter, r *http.Request) error {
	if e := requireAdmin(r, "owner", "admin", "themes"); e != nil {
		return e
	}
	var in struct {
		Version string `json:"version"`
	}
	if e := decode(r, &in); e != nil {
		return e
	}
	tid := chi.URLParam(r, "id")
	e := txDo(r.Context(), s.DB, func(tx *sql.Tx) error {
		res, e := tx.ExecContext(r.Context(), `UPDATE theme_versions SET status='withdrawn' WHERE theme_id=? AND version=?`, tid, in.Version)
		if e != nil {
			return e
		}
		n, _ := res.RowsAffected()
		if n == 0 {
			return fail(404, "THEME_VERSION_NOT_FOUND")
		}
		if _, e = tx.ExecContext(r.Context(), `UPDATE theme_catalog SET published_version=NULL WHERE id=? AND published_version=?`, tid, in.Version); e != nil {
			return e
		}
		return auditTx(tx, r, "theme.withdraw", tid+"@"+in.Version)
	})
	if e != nil {
		return e
	}
	respond(w, r, 200, map[string]bool{"withdrawn": true})
	return nil
}

func (s *Server) adminDeleteTheme(w http.ResponseWriter, r *http.Request) error {
	if e := requireAdmin(r, "owner", "admin", "themes"); e != nil {
		return e
	}
	tid := chi.URLParam(r, "id")
	var keys []string
	e := txDo(r.Context(), s.DB, func(tx *sql.Tx) error {
		var exists int
		if e := tx.QueryRowContext(r.Context(), `SELECT count(*) FROM theme_catalog WHERE id=?`, tid).Scan(&exists); e != nil {
			return e
		}
		if exists == 0 {
			return fail(404, "THEME_NOT_FOUND")
		}
		rows, e := tx.QueryContext(r.Context(), `SELECT storage_key FROM theme_versions WHERE theme_id=?`, tid)
		if e != nil {
			return e
		}
		for rows.Next() {
			var key string
			if e = rows.Scan(&key); e != nil {
				rows.Close()
				return e
			}
			keys = append(keys, key)
		}
		if e = rows.Err(); e != nil {
			rows.Close()
			return e
		}
		rows.Close()
		_, e = tx.ExecContext(r.Context(), `DELETE FROM theme_versions WHERE theme_id=?`, tid)
		if e != nil {
			return e
		}
		if _, e = tx.ExecContext(r.Context(), `DELETE FROM theme_catalog WHERE id=?`, tid); e != nil {
			return e
		}
		return auditTx(tx, r, "theme.delete", tid)
	})
	if e != nil {
		return e
	}
	s.syncRunMu.Lock()
	defer s.syncRunMu.Unlock()
	// Blobs are content-addressed and can be shared by duplicate uploads. Only
	// remove a file once no remaining version references it.
	for _, key := range keys {
		if !safeThemePath(key) || filepath.Ext(key) != ".noratheme" {
			continue
		}
		var refs int
		if e := s.DB.QueryRowContext(r.Context(), `SELECT count(*) FROM theme_versions WHERE storage_key=?`, key).Scan(&refs); e != nil || refs != 0 {
			continue
		}
		_ = os.Remove(filepath.Join(s.Config.DataDir, "theme-blobs", key))
		if store, _ := s.currentObjectStorage(); store != nil {
			remoteKey := "themes/" + strings.TrimSuffix(key, ".noratheme") + ".noratheme"
			if deleteErr := store.Delete(r.Context(), remoteKey); deleteErr == nil {
				_, _ = s.DB.ExecContext(r.Context(), `DELETE FROM object_storage_sync WHERE object_key=?`, remoteKey)
			} else {
				_, _ = s.DB.ExecContext(r.Context(), `UPDATE object_storage_sync SET status='error',last_error=?,updated_at=? WHERE object_key=?`, deleteErr.Error(), now(), remoteKey)
			}
		}
	}
	respond(w, r, 200, map[string]bool{"deleted": true})
	return nil
}
func (s *Server) themeItems(r *http.Request, tid string) ([]map[string]any, error) {
	rows, e := s.DB.QueryContext(r.Context(), `SELECT c.id,v.version,v.sha256,v.size_bytes,v.manifest_json,v.config_json FROM theme_catalog c JOIN theme_versions v ON v.theme_id=c.id AND v.version=c.published_version WHERE v.status='published' AND (?='' OR c.id=?) ORDER BY c.created_at DESC LIMIT 200`, tid, tid)
	if e != nil {
		return nil, e
	}
	defer rows.Close()
	items := make([]map[string]any, 0)
	for rows.Next() {
		var id, version, hash, manifest, cfg string
		var size int64
		if e = rows.Scan(&id, &version, &hash, &size, &manifest, &cfg); e != nil {
			return nil, e
		}
		var m themeManifest
		json.Unmarshal([]byte(manifest), &m)
		var config map[string]any
		json.Unmarshal([]byte(cfg), &config)
		colors := []any{}
		if tokens, ok := config["colors"].(map[string]any); ok {
			for _, key := range []string{"canvas", "accent", "textPrimary"} {
				if value, ok := tokens[key]; ok {
					if str, ok := value.(string); ok {
						str = strings.TrimPrefix(str, "#")
						if len(str) == 6 {
							str = "ff" + str
						}
						n, err := strconv.ParseInt(str, 16, 64)
						if err == nil {
							colors = append(colors, n)
						}
					}
				}
			}
		}
		brightnessSupport := m.BrightnessSupport
		if brightnessSupport == "" {
			brightnessSupport = "light"
		}
		category := m.Category
		items = append(items, map[string]any{
			"id":                id,
			"packageId":         m.ID,
			"name":              m.Name,
			"author":            m.Author.Name,
			"description":       m.Description,
			"version":           version,
			"tags":              m.Tags,
			"brightnessSupport": brightnessSupport,
			"category":          category,
			"previewColors":     colors,
			"sha256":            hash,
			"sizeBytes":         size,
			"isPackage":         true,
			"packageSize":       fmtSize(size),
			"downloadUrl":       "api/v1/themes/" + id + "/versions/" + version + "/download",
		})
		if wantsObjectStorageDownload(r) {
			if remote := s.temporaryObjectURL(r.Context(), "themes/"+hash+".noratheme"); remote != "" {
				items[len(items)-1]["downloadUrl"] = remote
			}
		}
	}
	return items, rows.Err()
}
func (s *Server) publicThemes(w http.ResponseWriter, r *http.Request) error {
	return s.themeAccess(func(w http.ResponseWriter, r *http.Request) error {
		items, e := s.themeItems(r, "")
		if e != nil {
			return e
		}
		respond(w, r, 200, map[string]any{"items": items, "limit": 200})
		return nil
	})(w, r)
}
func (s *Server) publicTheme(w http.ResponseWriter, r *http.Request) error {
	return s.themeAccess(func(w http.ResponseWriter, r *http.Request) error {
		items, e := s.themeItems(r, chi.URLParam(r, "id"))
		if e != nil {
			return e
		}
		if len(items) == 0 {
			return fail(404, "THEME_NOT_FOUND")
		}
		respond(w, r, 200, items[0])
		return nil
	})(w, r)
}
func (s *Server) themeDownload(w http.ResponseWriter, r *http.Request) error {
	return s.themeAccess(func(w http.ResponseWriter, r *http.Request) error {
		var key, hash string
		var size int64
		e := s.DB.QueryRowContext(r.Context(), `SELECT storage_key,sha256,size_bytes FROM theme_versions WHERE theme_id=? AND version=? AND status='published'`, chi.URLParam(r, "id"), chi.URLParam(r, "version")).Scan(&key, &hash, &size)
		if e == sql.ErrNoRows {
			return fail(404, "THEME_VERSION_NOT_FOUND")
		}
		if e != nil {
			return e
		}
		if key != hash+".noratheme" || len(hash) != 64 {
			return fail(500, "INVALID_THEME_STORAGE")
		}
		if wantsObjectStorageDownload(r) {
			remoteKey := "themes/" + hash + ".noratheme"
			if remote := s.temporaryObjectURL(r.Context(), remoteKey); remote != "" {
				http.Redirect(w, r, remote, http.StatusFound)
				return nil
			}
		}
		file, e := os.Open(filepath.Join(s.Config.DataDir, "theme-blobs", key))
		if e != nil {
			return fail(404, "THEME_FILE_NOT_FOUND")
		}
		defer file.Close()
		w.Header().Set("Cache-Control", "no-store")
		w.Header().Set("Content-Type", "application/octet-stream")
		w.Header().Set("X-Content-Type-Options", "nosniff")
		w.Header().Set("Content-Disposition", "attachment; filename=theme.noratheme")
		http.ServeContent(w, r, "theme.noratheme", time.Time{}, io.NewSectionReader(file, 0, size))
		return nil
	})(w, r)
}
func (s *Server) validateInstalled(w http.ResponseWriter, r *http.Request) error {
	return s.themeAccess(func(w http.ResponseWriter, r *http.Request) error {
		var in struct {
			ID      string `json:"id"`
			Version string `json:"version"`
			SHA256  string `json:"sha256"`
		}
		if e := decode(r, &in); e != nil {
			return e
		}
		var count int
		if e := s.DB.QueryRowContext(r.Context(), `SELECT count(*) FROM theme_versions WHERE theme_id=? AND version=? AND sha256=? AND status='published'`, in.ID, in.Version, in.SHA256).Scan(&count); e != nil {
			return e
		}
		if count != 1 {
			return fail(410, "THEME_UNAVAILABLE")
		}
		respond(w, r, 200, map[string]any{"valid": true, "leaseSeconds": 300, "serverInstanceId": s.Config.InstanceID})
		return nil
	})(w, r)
}

func fmtSize(n int64) string { return fmt.Sprintf("%.1f MB", float64(n)/(1<<20)) }
