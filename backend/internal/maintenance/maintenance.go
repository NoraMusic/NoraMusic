package maintenance

import (
	"context"
	"crypto/ed25519"
	"crypto/rand"
	"crypto/sha256"
	"database/sql"
	"encoding/base64"
	"encoding/hex"
	"errors"
	"fmt"
	"io"
	"net/mail"
	"os"
	"path/filepath"
	"regexp"
	"strings"
	"time"

	"golang.org/x/crypto/argon2"
)

func randomID(prefix string) (string, error) {
	raw := make([]byte, 16)
	if _, err := rand.Read(raw); err != nil {
		return "", err
	}
	return prefix + hex.EncodeToString(raw), nil
}

func hashPassword(password string) (string, error) {
	salt := make([]byte, 16)
	if _, err := rand.Read(salt); err != nil {
		return "", err
	}
	key := argon2.IDKey([]byte(password), salt, 2, 64*1024, 2, 32)
	return base64.RawStdEncoding.EncodeToString(salt) + "." + base64.RawStdEncoding.EncodeToString(key), nil
}

func InitAdmin(ctx context.Context, db *sql.DB, email, password string) error {
	email = strings.ToLower(strings.TrimSpace(email))
	address, err := mail.ParseAddress(email)
	if err != nil || address.Address != email || len(email) > 254 || len(password) < 12 || len(password) > 256 {
		return errors.New("invalid admin email or password")
	}
	hash, err := hashPassword(password)
	if err != nil {
		return err
	}
	id, err := randomID("usr_")
	if err != nil {
		return err
	}
	_, err = db.ExecContext(ctx, `INSERT INTO users(id,email,password_hash,role,status,created_at,updated_at)
		VALUES (?,?,?,'admin','active',?,?)
		ON CONFLICT(email) DO UPDATE SET role='admin',status='active',password_hash=excluded.password_hash,updated_at=excluded.updated_at`,
		id, email, hash, time.Now().UnixMilli(), time.Now().UnixMilli())
	return err
}

type Release struct {
	Platform   string
	Version    string
	MinVersion string
	Notes      string
	SourceFile string
	Signature  string
	PublicKey  string
}

var versionPattern = regexp.MustCompile(`^[0-9]+\.[0-9]+\.[0-9]+$`)

func SignedReleaseMessage(platform, version, minVersion, hash string, size int64) []byte {
	return []byte(fmt.Sprintf("%s\n%s\n%s\n%s\n%d", platform, version, minVersion, hash, size))
}

func PublishUpdate(ctx context.Context, db *sql.DB, root string, release Release) error {
	if release.Platform != "android" || !versionPattern.MatchString(release.Version) || !versionPattern.MatchString(release.MinVersion) ||
		len(release.Notes) > 8192 || len(release.SourceFile) == 0 {
		return errors.New("invalid update metadata")
	}
	key, err := base64.StdEncoding.DecodeString(release.PublicKey)
	if err != nil || len(key) != ed25519.PublicKeySize {
		return errors.New("invalid Ed25519 public key")
	}
	sig, err := base64.StdEncoding.DecodeString(release.Signature)
	if err != nil || len(sig) != ed25519.SignatureSize {
		return errors.New("invalid Ed25519 signature")
	}
	source, err := os.Open(release.SourceFile)
	if err != nil {
		return err
	}
	defer source.Close()
	dir := filepath.Join(root, "updates")
	if err := os.MkdirAll(dir, 0700); err != nil {
		return err
	}
	tmp, err := os.CreateTemp(dir, ".staging-*")
	if err != nil {
		return err
	}
	tmpName := tmp.Name()
	defer os.Remove(tmpName)
	hasher := sha256.New()
	size, copyErr := io.Copy(io.MultiWriter(tmp, hasher), io.LimitReader(source, (256<<20)+1))
	closeErr := tmp.Close()
	if copyErr != nil {
		return copyErr
	}
	if closeErr != nil {
		return closeErr
	}
	if size == 0 || size > 256<<20 {
		return errors.New("update asset exceeds size limit")
	}
	hash := hex.EncodeToString(hasher.Sum(nil))
	if !ed25519.Verify(key, SignedReleaseMessage(release.Platform, release.Version, release.MinVersion, hash, size), sig) {
		return errors.New("update signature verification failed")
	}
	assetID, err := randomID("asset_")
	if err != nil {
		return err
	}
	manifestID, err := randomID("release_")
	if err != nil {
		return err
	}
	final := filepath.Join(dir, assetID)
	if err := os.Rename(tmpName, final); err != nil {
		return err
	}
	defer func() {
		if final != "" {
			_ = os.Remove(final)
		}
	}()
	tx, err := db.BeginTx(ctx, nil)
	if err != nil {
		return err
	}
	defer tx.Rollback()
	if _, err = tx.ExecContext(ctx, `INSERT INTO update_assets(id,storage_path,size_bytes,sha256,created_at) VALUES (?,?,?,?,?)`,
		assetID, final, size, hash, time.Now().UnixMilli()); err != nil {
		return err
	}
	if _, err = tx.ExecContext(ctx, `INSERT INTO update_manifests(id,platform,version,min_supported_version,asset_id,release_notes,signature,published_at)
		VALUES (?,?,?,?,?,?,?,?)`, manifestID, release.Platform, release.Version, release.MinVersion,
		assetID, release.Notes, release.Signature, time.Now().UnixMilli()); err != nil {
		return err
	}
	if err = tx.Commit(); err != nil {
		return err
	}
	final = ""
	return nil
}
