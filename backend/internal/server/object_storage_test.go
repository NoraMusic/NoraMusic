package server

import "testing"

// TestObjectSecretRoundTrip 验证对象存储凭据加密后可用同一主密钥完整还原，且换用错误密钥必须解密失败。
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

// TestInheritObjectStorageCredentialsOnlyForSameProvider 验证凭据继承策略：同提供方时补齐缺失密钥、显式值优先，切换提供方时禁止凭据跨用。
func TestInheritObjectStorageCredentialsOnlyForSameProvider(t *testing.T) {
	old := objectStorageSettings{Provider: "aliyun", AccessKey: "saved-ak", SecretKey: "saved-sk"}

	got := inheritObjectStorageCredentials(objectStorageSettings{Provider: "aliyun"}, old)
	if got.AccessKey != "saved-ak" || got.SecretKey != "saved-sk" {
		t.Fatalf("same provider should inherit saved credentials: %#v", got)
	}

	got = inheritObjectStorageCredentials(objectStorageSettings{Provider: "aliyun", AccessKey: "new-ak"}, old)
	if got.AccessKey != "new-ak" || got.SecretKey != "saved-sk" {
		t.Fatalf("explicit and saved credentials should be combined: %#v", got)
	}

	got = inheritObjectStorageCredentials(objectStorageSettings{Provider: "tencent"}, old)
	if got.AccessKey != "" || got.SecretKey != "" {
		t.Fatalf("credentials must not cross providers: %#v", got)
	}
}

// TestValidateObjectSettingsAllowsEmptyPrefix 验证可选的 key 前缀为空时，对象存储配置仍然合法。
func TestValidateObjectSettingsAllowsEmptyPrefix(t *testing.T) {
	s := &Server{}
	if err := s.validateObjectSettings(objectStorageSettings{
		Provider:  "aliyun",
		Endpoint:  "https://oss-cn-hangzhou.aliyuncs.com",
		Bucket:    "nora-music",
		AccessKey: "ak",
		SecretKey: "sk",
	}); err != nil {
		t.Fatalf("empty optional prefix should be valid: %v", err)
	}
}
