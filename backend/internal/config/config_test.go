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

func TestLANDeploymentRequiresExplicitPrivateHTTP(t *testing.T) {
	for _, raw := range []string{"http://192.168.1.10:8090/", "http://127.0.0.1:8090/nora/", "http://[fd00::10]:8090/"} {
		if _, err := ValidateDeploymentURL(raw, false); err == nil {
			t.Fatalf("HTTP allowed without authorization: %s", raw)
		}
		if _, err := ValidateDeploymentURL(raw, true); err != nil {
			t.Fatalf("LAN HTTP rejected: %s %v", raw, err)
		}
	}
	for _, raw := range []string{"http://example.invalid/", "http://8.8.8.8/", "http://u:p@192.168.1.10/", "http://192.168.1.10/a/../b"} {
		if _, err := ValidateDeploymentURL(raw, true); err == nil {
			t.Fatalf("unsafe LAN base accepted: %s", raw)
		}
	}
	if _, err := ParseCIDRs("192.168.1.0/24,::1/128"); err != nil {
		t.Fatal(err)
	}
	if _, err := ParseCIDRs("192.168.1.10"); err == nil {
		t.Fatal("non CIDR accepted")
	}
}
