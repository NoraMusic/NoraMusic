package maintenance

import (
	"context"
	"crypto/ed25519"
	"crypto/rand"
	"crypto/sha256"
	"database/sql"
	"encoding/base64"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net/mail"
	"os"
	"path/filepath"
	"regexp"
	"strings"
	"time"

	"github.com/mynora/noramusic/backend/internal/storage"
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
	return storage.WithTx(ctx, db, func(tx *sql.Tx) error {
		_, err := tx.ExecContext(ctx, `INSERT INTO users(id,email,password_hash,role,status,created_at,updated_at)
   VALUES(?,?,?,'admin','active',?,?) ON CONFLICT(email) DO UPDATE SET role='admin',status='active',password_hash=excluded.password_hash,updated_at=excluded.updated_at`, id, email, hash, time.Now().UnixMilli(), time.Now().UnixMilli())
		if err != nil {
			return err
		}
		if _, err = tx.ExecContext(ctx, `INSERT INTO admin_grants(user_id,role) SELECT id,'owner' FROM users WHERE email=? ON CONFLICT(user_id) DO UPDATE SET role='owner'`, email); err != nil {
			return err
		}
		for _, table := range []string{"admin_web_sessions", "admin_challenges"} {
			if _, err = tx.ExecContext(ctx, `DELETE FROM `+table+` WHERE user_id=(SELECT id FROM users WHERE email=?)`, email); err != nil {
				return err
			}
		}
		return nil
	})
}

type Release struct {
	Platform   string
	ABI        string
	Version    string
	MinVersion string
	Notes      string
	SourceFile string
	Signature  string
	PublicKey  string
}

var versionPattern = regexp.MustCompile(`^[0-9]+\.[0-9]+\.[0-9]+$`)

const (
	ABIUniversal   = "universal"
	ABIARMv7       = "armeabi-v7a"
	ABIARM64       = "arm64-v8a"
	maxUpdateBytes = 256 << 20
)

func NormalizeABI(value string) (string, error) {
	if value == "" {
		return ABIUniversal, nil
	}
	switch value {
	case ABIUniversal, ABIARMv7, ABIARM64:
		return value, nil
	default:
		return "", errors.New("invalid update ABI")
	}
}

func SignedReleaseMessage(platform, version, minVersion, hash string, size int64) []byte {
	return []byte(fmt.Sprintf("%s\n%s\n%s\n%s\n%d", platform, version, minVersion, hash, size))
}

func PublishUpdate(ctx context.Context, db *sql.DB, root string, release Release) error {
	abi, err := NormalizeABI(release.ABI)
	if err != nil {
		return err
	}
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
	size, copyErr := io.Copy(io.MultiWriter(tmp, hasher), io.LimitReader(source, maxUpdateBytes+1))
	closeErr := tmp.Close()
	if copyErr != nil {
		return copyErr
	}
	if closeErr != nil {
		return closeErr
	}
	if size == 0 || size > maxUpdateBytes {
		return errors.New("update asset exceeds size limit")
	}
	hash := hex.EncodeToString(hasher.Sum(nil))
	if !ed25519.Verify(key, SignedReleaseMessage(release.Platform, release.Version, release.MinVersion, hash, size), sig) {
		return errors.New("update signature verification failed")
	}

	var existing struct {
		Signature string
		Size      int64
		Hash      string
		Notes     string
		Min       string
	}
	err = db.QueryRowContext(ctx, `SELECT m.signature,a.size_bytes,a.sha256,m.release_notes,m.min_supported_version
		FROM update_manifests m JOIN update_assets a ON a.id=m.asset_id
		WHERE m.platform=? AND m.version=? AND m.abi=?`,
		release.Platform, release.Version, abi,
	).Scan(&existing.Signature, &existing.Size, &existing.Hash, &existing.Notes, &existing.Min)
	switch {
	case err == nil:
		if existing.Signature == release.Signature && existing.Size == size &&
			existing.Hash == hash && existing.Notes == release.Notes && existing.Min == release.MinVersion {
			return nil
		}
		return errors.New("update version and ABI already published with different metadata")
	case !errors.Is(err, sql.ErrNoRows):
		return err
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
	if _, err = tx.ExecContext(ctx, `INSERT INTO update_manifests(id,platform,version,abi,min_supported_version,asset_id,release_notes,signature,published_at)
		VALUES (?,?,?,?,?,?,?,?,?)`, manifestID, release.Platform, release.Version, abi, release.MinVersion,
		assetID, release.Notes, release.Signature, time.Now().UnixMilli()); err != nil {
		return err
	}
	if err = tx.Commit(); err != nil {
		return err
	}
	final = ""
	return nil
}

type BundleManifest struct {
	Releases []BundleRelease `json:"releases"`
}

type BundleRelease struct {
	ABI        string `json:"abi"`
	Version    string `json:"version"`
	MinVersion string `json:"minSupportedVersion"`
	Notes      string `json:"releaseNotes"`
	Asset      string `json:"asset"`
	SHA256     string `json:"sha256"`
	SizeBytes  int64  `json:"sizeBytes"`
	Signature  string `json:"signature"`
}

func PublishBundle(ctx context.Context, db *sql.DB, root, manifestPath, publicKey string) error {
	raw, err := os.ReadFile(manifestPath)
	if err != nil {
		return err
	}
	var bundle BundleManifest
	if err := json.Unmarshal(raw, &bundle); err != nil {
		return fmt.Errorf("invalid update bundle manifest: %w", err)
	}
	if len(bundle.Releases) == 0 {
		return errors.New("update bundle manifest has no releases")
	}
	base := filepath.Dir(manifestPath)
	for _, item := range bundle.Releases {
		asset := filepath.Clean(filepath.Join(base, item.Asset))
		if !strings.HasPrefix(asset, base+string(os.PathSeparator)) {
			return errors.New("update bundle asset escapes manifest directory")
		}
		if err := PublishUpdate(ctx, db, root, Release{
			Platform: "android", ABI: item.ABI, Version: item.Version,
			MinVersion: item.MinVersion, Notes: item.Notes, SourceFile: asset,
			Signature: item.Signature, PublicKey: publicKey,
		}); err != nil {
			return fmt.Errorf("publishing %s update: %w", item.ABI, err)
		}
	}
	return nil
}

type SignedAsset struct {
	SHA256    string `json:"sha256"`
	SizeBytes int64  `json:"sizeBytes"`
	Signature string `json:"signature"`
}

func SignAsset(path, platform, version, minVersion, privateKey string) (SignedAsset, error) {
	if platform == "" {
		platform = "android"
	}
	if platform != "android" || !versionPattern.MatchString(version) || !versionPattern.MatchString(minVersion) {
		return SignedAsset{}, errors.New("invalid signing metadata")
	}
	rawKey, err := base64.StdEncoding.DecodeString(privateKey)
	if err != nil {
		return SignedAsset{}, errors.New("invalid Ed25519 private key")
	}
	var key ed25519.PrivateKey
	switch len(rawKey) {
	case ed25519.PrivateKeySize:
		key = ed25519.PrivateKey(rawKey)
	case ed25519.SeedSize:
		key = ed25519.NewKeyFromSeed(rawKey)
	default:
		return SignedAsset{}, errors.New("invalid Ed25519 private key")
	}
	file, err := os.Open(path)
	if err != nil {
		return SignedAsset{}, err
	}
	defer file.Close()
	hasher := sha256.New()
	size, err := io.Copy(hasher, io.LimitReader(file, maxUpdateBytes+1))
	if err != nil {
		return SignedAsset{}, err
	}
	if size == 0 || size > maxUpdateBytes {
		return SignedAsset{}, errors.New("update asset exceeds size limit")
	}
	hash := hex.EncodeToString(hasher.Sum(nil))
	signature := ed25519.Sign(
		key,
		SignedReleaseMessage(platform, version, minVersion, hash, size),
	)
	return SignedAsset{
		SHA256: hash, SizeBytes: size, Signature: base64.StdEncoding.EncodeToString(signature),
	}, nil
}

// ResetAdminMFA is an offline recovery operation requiring database access.
func ResetAdminMFA(ctx context.Context, db *sql.DB, email string) error {
	email = strings.ToLower(strings.TrimSpace(email))
	return storage.WithTx(ctx, db, func(tx *sql.Tx) error {
		var uid string
		if err := tx.QueryRowContext(ctx, `SELECT u.id FROM users u JOIN admin_grants g ON g.user_id=u.id WHERE u.email=? AND u.status='active'`, email).Scan(&uid); err != nil {
			return err
		}
		for _, table := range []string{"admin_totp", "admin_challenges", "admin_web_sessions"} {
			if _, err := tx.ExecContext(ctx, `DELETE FROM `+table+` WHERE user_id=?`, uid); err != nil {
				return err
			}
		}
		event, err := randomID("evt_")
		if err != nil {
			return err
		}
		_, err = tx.ExecContext(ctx, `INSERT INTO management_audit VALUES(?,?,?,?,?)`, event, "maintenance-cli", "admin.mfa.reset", uid, time.Now().UnixMilli())
		return err
	})
}
