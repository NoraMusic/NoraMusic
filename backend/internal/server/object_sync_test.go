package server

import (
	"crypto/md5"
	"encoding/hex"
	"os"
	"testing"

	"github.com/mynora/noramusic/backend/internal/objectstorage"
)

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
