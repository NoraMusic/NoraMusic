package config

import (
	"strings"
	"testing"
)

func TestBaseURL(t *testing.T) {
	for _, raw := range []string{
		"http://example.invalid/", "https://user:pass@example.invalid/",
		"https://example.invalid/noramusic?x=1", "https://example.invalid/noramusic#top",
		"https://example.invalid/foo/../bar", "https://example.invalid/foo%2fbar",
	} {
		if _, err := ValidateBaseURL(raw); err == nil {
			t.Errorf("accepted %s", raw)
		}
	}
	u, err := ValidateBaseURL("https://example.invalid/one/two")
	if err != nil {
		t.Fatal(err)
	}
	link := PublicURL(u, "share", "shr_abc")
	if !strings.HasSuffix(link, "/one/two/share/shr_abc") {
		t.Fatal(link)
	}
}
