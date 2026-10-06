package server

import "testing"

func TestObjectSecretRoundTrip(t *testing.T) {
	key := []byte("01234567890123456789012345678901")
	raw, err := sealObjectSecret(key, objectStorageSecrets{AccessKey: "ak", SecretKey: "sk"})
	if err != nil {
		t.Fatal(err)
	}
	got, err := openObjectSecret(key, raw)
	if err != nil || got.AccessKey != "ak" || got.SecretKey != "sk" {
		t.Fatalf("got=%#v err=%v", got, err)
	}
	if _, err := openObjectSecret([]byte("abcdefghijklmnopqrstuvwxyz123456"), raw); err == nil {
		t.Fatal("expected wrong key to fail")
	}
}
