package server

import (
	"crypto/sha256"
	"database/sql"
	"encoding/base64"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"os"
	"path/filepath"
	"regexp"

	"github.com/mynora/noramusic/backend/internal/maintenance"
)

var updateHashPattern = regexp.MustCompile(`^[0-9a-f]{64}$`)

type updateBundleAsset struct {
	maintenance.BundleRelease
	path string
}

func (s *Server) updateManifestPath() string {
	if s.Config.UpdateManifestPath != "" {
		return s.Config.UpdateManifestPath
	}
	return filepath.Join(s.Config.DataDir, "releases", "manifest.json")
}

func (s *Server) loadUpdateBundle() ([]updateBundleAsset, error) {
	manifestPath := s.updateManifestPath()
	raw, err := os.ReadFile(manifestPath)
	if err != nil {
		return nil, err
	}
	var manifest maintenance.BundleManifest
	if err := json.Unmarshal(raw, &manifest); err != nil {
		return nil, fmt.Errorf("invalid update bundle manifest: %w", err)
	}
	if len(manifest.Releases) == 0 {
		return nil, errors.New("update bundle manifest has no releases")
	}
	base := filepath.Dir(manifestPath)
	assets := make([]updateBundleAsset, 0, len(manifest.Releases))
	for _, item := range manifest.Releases {
		abi, err := maintenance.NormalizeABI(item.ABI)
		if err != nil {
			return nil, err
		}
		item.ABI = abi
		if _, err := compareVersions("0.0.0", item.Version); err != nil {
			return nil, err
		}
		if _, err := compareVersions("0.0.0", item.MinVersion); err != nil {
			return nil, err
		}
		if len([]byte(item.Notes)) > 8192 {
			return nil, errors.New("invalid update release notes")
		}
		signature, err := base64.StdEncoding.DecodeString(item.Signature)
		if err != nil || len(signature) != 64 {
			return nil, errors.New("invalid update signature")
		}
		if item.Asset == "" || filepath.IsAbs(item.Asset) {
			return nil, errors.New("invalid update bundle asset")
		}
		assetPath := filepath.Clean(filepath.Join(base, item.Asset))
		if !withinDirectory(base, assetPath) {
			return nil, errors.New("update bundle asset escapes manifest directory")
		}
		info, err := os.Stat(assetPath)
		if errors.Is(err, os.ErrNotExist) {
			return nil, fmt.Errorf("update bundle asset is missing: %s", item.Asset)
		}
		if err != nil {
			return nil, err
		}
		if !info.Mode().IsRegular() || info.Size() <= 0 || info.Size() > 256<<20 {
			return nil, errors.New("invalid update bundle asset size")
		}
		if item.SizeBytes == 0 {
			item.SizeBytes = info.Size()
		}
		if item.SizeBytes != info.Size() {
			return nil, errors.New("update bundle asset size does not match manifest")
		}
		if item.SHA256 == "" {
			item.SHA256, err = hashFile(assetPath)
			if err != nil {
				return nil, err
			}
		}
		if !updateHashPattern.MatchString(item.SHA256) {
			return nil, errors.New("invalid update bundle asset hash")
		}
		assets = append(assets, updateBundleAsset{BundleRelease: item, path: assetPath})
	}
	return assets, nil
}

func withinDirectory(base, path string) bool {
	base, path = filepath.Clean(base), filepath.Clean(path)
	return path != base && path != "." && len(path) > len(base) &&
		path[:len(base)] == base && path[len(base)] == os.PathSeparator
}

func hashFile(path string) (string, error) {
	file, err := os.Open(path)
	if err != nil {
		return "", err
	}
	defer file.Close()
	hash := sha256.New()
	if _, err := io.Copy(hash, file); err != nil {
		return "", err
	}
	return hex.EncodeToString(hash.Sum(nil)), nil
}

func selectUpdateAsset(assets []updateBundleAsset, abi string) (*updateBundleAsset, error) {
	var selected *updateBundleAsset
	for i := range assets {
		item := &assets[i]
		if item.ABI != abi && item.ABI != maintenance.ABIUniversal {
			continue
		}
		if selected == nil {
			selected = item
			continue
		}
		comparison, err := compareVersions(selected.Version, item.Version)
		if err != nil {
			return nil, err
		}
		if comparison < 0 || (comparison == 0 && item.ABI == abi && selected.ABI != abi) {
			selected = item
		}
	}
	return selected, nil
}

func findUpdateAsset(assets []updateBundleAsset, assetID string) (*updateBundleAsset, error) {
	if !updateHashPattern.MatchString(assetID) {
		return nil, sql.ErrNoRows
	}
	for i := range assets {
		if assets[i].SHA256 == assetID {
			return &assets[i], nil
		}
	}
	return nil, sql.ErrNoRows
}
