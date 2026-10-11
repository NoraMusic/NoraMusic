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

// updateHashPattern 校验 SHA-256 摘要十六进制串，兼作更新资产 id 的格式约束。
var updateHashPattern = regexp.MustCompile(`^[0-9a-f]{64}$`)

// updateBundleAsset 是一条本地更新包资产：清单条目加磁盘绝对路径。
type updateBundleAsset struct {
	maintenance.BundleRelease
	path string
}

// updateManifestPath 返回更新包清单路径：优先显式配置，否则取数据目录下
// 默认的 releases/manifest.json。
func (s *Server) updateManifestPath() string {
	if s.Config.UpdateManifestPath != "" {
		return s.Config.UpdateManifestPath
	}
	return filepath.Join(s.Config.DataDir, "releases", "manifest.json")
}

// loadUpdateBundle 读取并逐条校验本地更新包清单（manifest）：
// ABI 归一化、版本号与说明长度合法、签名必须是可解码的 64 字节 Ed25519
// 摘要长度、资产路径必须位于清单目录内且大小与清单一致。为什么要严格
// 校验：更新包会引导客户端安装新 APK，签名校验与路径校验是防止被替换或
// 目录穿越篡改的最后一道关卡；任何一条不合法都整体拒绝，不做部分加载。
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

// withinDirectory 判断 path 是否严格位于 base 目录之下（Clean 后按路径
// 分隔符对齐），用于阻止更新清单通过 "../" 引用清单目录之外的文件。
func withinDirectory(base, path string) bool {
	base, path = filepath.Clean(base), filepath.Clean(path)
	return path != base && path != "." && len(path) > len(base) &&
		path[:len(base)] == base && path[len(base)] == os.PathSeparator
}

// hashFile 流式计算文件的 SHA-256 十六进制摘要；清单未提供哈希时用于
// 补全，同时作为下载端校验更新的依据。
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

// selectUpdateAsset 从资产列表为目标 ABI 选出应下发的更新包：
// 只考虑 ABI 精确匹配或 universal；版本取最新，同版本时优先精确匹配
// 的 ABI 而非通用包。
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

// findUpdateAsset 按资产 id（即 SHA-256 摘要）查找更新包；id 先过格式
// 校验，非法格式直接视作不存在，避免无谓遍历。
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
