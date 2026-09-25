package server

import (
	"context"
	"crypto/sha256"
	"database/sql"
	"encoding/base64"
	"encoding/hex"
	"encoding/json"
	"errors"
	"io"
	"net/http"
	"os"
	"path/filepath"
	"strconv"
	"strings"
)

func backupRoot(dir string) string { return filepath.Join(dir, "backups") }

type contextReader struct {
	ctx    context.Context
	reader io.Reader
}

func (r contextReader) Read(p []byte) (int, error) {
	if err := r.ctx.Err(); err != nil {
		return 0, err
	}
	return r.reader.Read(p)
}

func validatePlainBackup(raw []byte, version int) error {
	var document map[string]json.RawMessage
	if err := strictJSON(raw, &document); err != nil {
		return fail(400, "INVALID_BACKUP")
	}
	allowed := map[string]bool{
		"schemaVersion": true, "generatedAt": true, "checksum": true, "encrypted": true,
		"playlists": true, "favorites": true, "playbackHistory": true, "settings": true,
		"sourceSummaries": true, "items": true,
	}
	for key := range document {
		if !allowed[key] {
			return fail(400, "INVALID_BACKUP")
		}
	}
	var manifest struct {
		SchemaVersion int  `json:"schemaVersion"`
		Encrypted     bool `json:"encrypted"`
	}
	if err := json.Unmarshal(raw, &manifest); err != nil || manifest.SchemaVersion != version || manifest.Encrypted {
		return fail(400, "INVALID_BACKUP")
	}
	var decoded any
	if err := json.Unmarshal(raw, &decoded); err != nil || containsPrivateBackupData(decoded) {
		return fail(400, "INVALID_BACKUP")
	}
	return nil
}

func validateEncryptedBackup(raw []byte, version int) error {
	var manifest struct {
		SchemaVersion int    `json:"schemaVersion"`
		Encrypted     bool   `json:"encrypted"`
		Algorithm     string `json:"algorithm"`
		Nonce         string `json:"nonce"`
		Ciphertext    string `json:"ciphertext"`
	}
	if strictJSON(raw, &manifest) != nil {
		return fail(400, "INVALID_BACKUP")
	}
	nonce, nonceErr := base64.StdEncoding.DecodeString(manifest.Nonce)
	ciphertext, cipherErr := base64.StdEncoding.DecodeString(manifest.Ciphertext)
	if manifest.SchemaVersion != version || !manifest.Encrypted ||
		manifest.Algorithm != "AES-256-GCM" || nonceErr != nil || len(nonce) != 12 ||
		cipherErr != nil || len(ciphertext) < 16 {
		return fail(400, "INVALID_BACKUP")
	}
	return nil
}

func containsPrivateBackupData(value any) bool {
	switch node := value.(type) {
	case map[string]any:
		for key, child := range node {
			normalized := strings.ToLower(strings.ReplaceAll(strings.ReplaceAll(key, "_", ""), "-", ""))
			for _, forbidden := range []string{
				"token", "cookie", "password", "apikey", "secret", "providerpayload",
				"playableurl", "musicurl", "mediaheader", "localuri", "fileuri",
				"scriptid", "scriptcode", "scriptsource", "scriptcontent",
			} {
				if strings.Contains(normalized, forbidden) {
					return true
				}
			}
			if containsPrivateBackupData(child) {
				return true
			}
		}
	case []any:
		for _, child := range node {
			if containsPrivateBackupData(child) {
				return true
			}
		}
	}
	return false
}

func (s *Server) uploadBackup(w http.ResponseWriter, r *http.Request) error {
	if r.ContentLength > s.Config.MaxBackupBytes+(1<<20) {
		return fail(413, "BACKUP_TOO_LARGE")
	}
	r.Body = http.MaxBytesReader(w, r.Body, s.Config.MaxBackupBytes+(1<<20))
	if err := r.ParseMultipartForm(1 << 20); err != nil {
		return fail(413, "BACKUP_TOO_LARGE")
	}
	if r.MultipartForm != nil {
		defer r.MultipartForm.RemoveAll()
	}
	op := r.FormValue("operationId")
	if err := requiredOperation(op); err != nil {
		return err
	}
	version, err := strconv.Atoi(r.FormValue("schemaVersion"))
	if err != nil || version < 1 || version > 100 {
		return fail(400, "INVALID_BACKUP")
	}
	checksum := r.FormValue("checksum")
	if !strings.HasPrefix(checksum, "sha256:") || len(checksum) != 71 {
		return fail(400, "INVALID_BACKUP")
	}
	source, _, err := r.FormFile("file")
	if err != nil {
		return fail(400, "INVALID_BACKUP")
	}
	defer source.Close()
	uid := current(r).UserID
	hash := requestHash([]any{version, checksum, r.FormValue("encrypted")})
	// Check before writing a file; the transactional check below handles concurrent retries.
	var oldHash, oldResponse string
	err = s.DB.QueryRowContext(r.Context(), `SELECT request_hash,response_json FROM idempotency_records WHERE scope='backup.create' AND actor_id=? AND operation_id=?`, uid, op).Scan(&oldHash, &oldResponse)
	if err == nil {
		if oldHash != hash {
			return fail(409, "IDEMPOTENCY_KEY_REUSED")
		}
		respond(w, r, 200, json.RawMessage(oldResponse))
		return nil
	}
	if err != sql.ErrNoRows {
		return err
	}
	directory := filepath.Join(backupRoot(s.Config.DataDir), uid)
	if err = os.MkdirAll(directory, 0700); err != nil {
		return err
	}
	file, err := os.CreateTemp(directory, ".staging-*")
	if err != nil {
		return err
	}
	staging := file.Name()
	defer os.Remove(staging)
	h := sha256.New()
	n, err := io.Copy(io.MultiWriter(file, h), io.LimitReader(contextReader{r.Context(), source}, s.Config.MaxBackupBytes+1))
	closeErr := file.Close()
	if err != nil {
		return err
	}
	if closeErr != nil {
		return closeErr
	}
	if n > s.Config.MaxBackupBytes {
		return fail(413, "BACKUP_TOO_LARGE")
	}
	if "sha256:"+hex.EncodeToString(h.Sum(nil)) != checksum {
		return fail(400, "BACKUP_CHECKSUM_MISMATCH")
	}
	// Encrypted payloads expose only the outer manifest; plaintext fields remain client-owned.
	if r.FormValue("encrypted") == "false" {
		raw, err := os.ReadFile(staging)
		if err != nil {
			return err
		}
		if err := validatePlainBackup(raw, version); err != nil {
			return err
		}
	} else if r.FormValue("encrypted") == "true" {
		raw, err := os.ReadFile(staging)
		if err != nil {
			return err
		}
		if err := validateEncryptedBackup(raw, version); err != nil {
			return err
		}
	} else {
		return fail(400, "INVALID_BACKUP")
	}
	bid := id("bkp_")
	final := filepath.Join(directory, bid+".json")
	if err = os.Rename(staging, final); err != nil {
		return err
	}
	defer func() {
		if final != "" {
			_ = os.Remove(final)
		}
	}()
	value := map[string]any{"backupId": bid, "schemaVersion": version, "checksum": checksum, "sizeBytes": n}
	err = txDo(r.Context(), s.DB, func(tx *sql.Tx) error {
		_, ok, e := existingOp(r.Context(), tx, "backup.create", uid, op, hash)
		if e != nil {
			return e
		}
		if ok {
			return fail(409, "BACKUP_ALREADY_COMMITTED")
		}
		_, e = tx.ExecContext(r.Context(), `INSERT INTO backups(id,owner_id,schema_version,checksum,size_bytes,storage_path,status,created_at,updated_at)
			VALUES (?,?,?,?,?,?,'available',?,?)`, bid, uid, version, checksum, n, final, now(), now())
		if e != nil {
			return e
		}
		return storeOp(r.Context(), tx, "backup.create", uid, op, hash, value)
	})
	if err != nil {
		return err
	}
	final = ""
	respond(w, r, 201, value)
	return nil
}

func (s *Server) listBackups(w http.ResponseWriter, r *http.Request) error {
	rows, err := s.DB.QueryContext(r.Context(), `SELECT id,schema_version,checksum,size_bytes,created_at FROM backups WHERE owner_id=? AND status='available' ORDER BY created_at DESC LIMIT 100`, current(r).UserID)
	if err != nil {
		return err
	}
	defer rows.Close()
	result := []any{}
	for rows.Next() {
		var bid, checksum string
		var version int
		var size, created int64
		if err = rows.Scan(&bid, &version, &checksum, &size, &created); err != nil {
			return err
		}
		result = append(result, map[string]any{"backupId": bid, "schemaVersion": version, "checksum": checksum, "sizeBytes": size, "createdAt": created})
	}
	if err = rows.Err(); err != nil {
		return err
	}
	respond(w, r, 200, result)
	return nil
}

func (s *Server) backupPath(r *http.Request) (string, error) {
	bid, err := pathID(r, "id")
	if err != nil {
		return "", err
	}
	var path string
	err = s.DB.QueryRowContext(r.Context(), `SELECT storage_path FROM backups WHERE id=? AND owner_id=? AND status='available'`, bid, current(r).UserID).Scan(&path)
	if errors.Is(err, sql.ErrNoRows) {
		return "", fail(404, "NOT_FOUND")
	}
	return path, err
}

func (s *Server) downloadBackup(w http.ResponseWriter, r *http.Request) error {
	path, err := s.backupPath(r)
	if err != nil {
		return err
	}
	file, err := os.Open(path)
	if errors.Is(err, os.ErrNotExist) {
		return fail(503, "BACKUP_UNAVAILABLE")
	}
	if err != nil {
		return err
	}
	defer file.Close()
	info, err := file.Stat()
	if err != nil {
		return err
	}
	w.Header().Set("Content-Type", "application/octet-stream")
	w.Header().Set("Content-Disposition", `attachment; filename="nova-backup.json"`)
	http.ServeContent(w, r, "nova-backup.json", info.ModTime(), file)
	return nil
}

func (s *Server) deleteBackup(w http.ResponseWriter, r *http.Request) error {
	bid, err := pathID(r, "id")
	if err != nil {
		return err
	}
	var path, status string
	err = s.DB.QueryRowContext(r.Context(), `SELECT storage_path,status FROM backups WHERE id=? AND owner_id=?`,
		bid, current(r).UserID).Scan(&path, &status)
	if errors.Is(err, sql.ErrNoRows) {
		return fail(404, "NOT_FOUND")
	}
	if err != nil {
		return err
	}
	if status == "deleted" {
		w.WriteHeader(204)
		return nil
	}
	_, err = s.DB.ExecContext(r.Context(), `UPDATE backups SET status='deleting',updated_at=? WHERE id=? AND owner_id=?`, now(), bid, current(r).UserID)
	if err != nil {
		return err
	}
	if err = os.Remove(path); err != nil && !errors.Is(err, os.ErrNotExist) {
		return fail(503, "BACKUP_CLEANUP_PENDING")
	}
	_, err = s.DB.ExecContext(r.Context(), `UPDATE backups SET status='deleted',updated_at=? WHERE id=?`, now(), bid)
	if err != nil {
		return err
	}
	w.WriteHeader(204)
	return nil
}

func (s *Server) cleanupFiles() error {
	root := backupRoot(s.Config.DataDir)
	rows, err := s.DB.Query(`SELECT id,storage_path FROM backups WHERE status='deleting'`)
	if err != nil {
		return err
	}
	type pending struct{ id, path string }
	var deleting []pending
	for rows.Next() {
		var item pending
		if err := rows.Scan(&item.id, &item.path); err != nil {
			rows.Close()
			return err
		}
		deleting = append(deleting, item)
	}
	err = rows.Err()
	rows.Close()
	if err != nil {
		return err
	}
	for _, item := range deleting {
		if err := os.Remove(item.path); err != nil && !errors.Is(err, os.ErrNotExist) {
			return err
		}
		if _, err := s.DB.Exec(`UPDATE backups SET status='deleted',updated_at=? WHERE id=?`, now(), item.id); err != nil {
			return err
		}
	}
	users, err := os.ReadDir(root)
	if errors.Is(err, os.ErrNotExist) {
		return nil
	}
	if err != nil {
		return err
	}
	for _, user := range users {
		if !user.IsDir() {
			continue
		}
		files, e := os.ReadDir(filepath.Join(root, user.Name()))
		if e != nil {
			return e
		}
		for _, file := range files {
			path := filepath.Join(root, user.Name(), file.Name())
			if strings.HasPrefix(file.Name(), ".staging-") {
				_ = os.Remove(path)
				continue
			}
			var count int
			e = s.DB.QueryRow(`SELECT COUNT(*) FROM backups WHERE storage_path=? AND status='available'`, path).Scan(&count)
			if e != nil {
				return e
			}
			if count == 0 {
				_ = os.Remove(path)
			}
		}
	}
	return nil
}
