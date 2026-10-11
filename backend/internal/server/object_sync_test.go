package server

import (
	"crypto/md5"
	"encoding/hex"
	"os"
	"testing"

	"github.com/mynora/noramusic/backend/internal/objectstorage"
)

// TestLocalObjectMatchesUsesETagMD5WhenSHA256MetadataIsMissing 验证远端缺少 SHA-256 元数据时，本地对象比对会以 ETag（MD5）判定一致。
func TestLocalObjectMatchesUsesETagMD5WhenSHA256MetadataIsMissing(t *testing.T) {
	path := t.TempDir() + "/object"
	content := []byte("same object")
	if err := os.WriteFile(path, content, 0600); err != nil {
		t.Fatal(err)
	}
	digest := md5.Sum(content)
	matched, err := localObjectMatches(objectstorage.Object{Size: int64(len(content)), ETag: `"` + hex.EncodeToString(digest[:]) + `"`}, path, "unused", int64(len(content)))
	if err != nil || !matched {
		t.Fatalf("expected ETag match, matched=%v err=%v", matched, err)
	}
}

// TestLocalObjectMatchesFallsBackToETagWhenMetadataIsStale 验证远端 SHA-256 元数据过期不匹配时，比对会回退到 ETag 判定一致。
func TestLocalObjectMatchesFallsBackToETagWhenMetadataIsStale(t *testing.T) {
	path := t.TempDir() + "/object"
	content := []byte("stale metadata")
	if err := os.WriteFile(path, content, 0600); err != nil {
		t.Fatal(err)
	}
	digest := md5.Sum(content)
	matched, err := localObjectMatches(objectstorage.Object{Size: int64(len(content)), SHA256: "old-sha", ETag: hex.EncodeToString(digest[:])}, path, "new-sha", int64(len(content)))
	if err != nil || !matched {
		t.Fatalf("expected ETag fallback, matched=%v err=%v", matched, err)
	}
}

// TestLocalObjectMatchesDoesNotUseSizeOnly 验证仅大小一致而远端无任何可用校验和（SHA-256 与 ETag 均缺失）时不得判定匹配，
// 防止把不同文件误判为相同而跳过上传。
func TestLocalObjectMatchesDoesNotUseSizeOnly(t *testing.T) {
	path := t.TempDir() + "/object"
	content := []byte("same size")
	if err := os.WriteFile(path, content, 0600); err != nil {
		t.Fatal(err)
	}
	matched, err := localObjectMatches(objectstorage.Object{Size: int64(len(content))}, path, "hash", int64(len(content)))
	if err != nil || matched {
		t.Fatalf("expected missing checksum not to match, matched=%v err=%v", matched, err)
	}
}

// TestLocalObjectMatchesPrefersSHA256Metadata 验证远端携带 SHA-256 元数据时优先按（大小写不敏感的）SHA-256 判定，忽略错误的 ETag。
func TestLocalObjectMatchesPrefersSHA256Metadata(t *testing.T) {
	path := t.TempDir() + "/object"
	content := []byte("sha object")
	if err := os.WriteFile(path, content, 0600); err != nil {
		t.Fatal(err)
	}
	matched, err := localObjectMatches(objectstorage.Object{Size: int64(len(content)), SHA256: "expected-sha", ETag: "wrong-md5"}, path, "EXPECTED-SHA", int64(len(content)))
	if err != nil || !matched {
		t.Fatalf("expected SHA256 match, matched=%v err=%v", matched, err)
	}
}
