/// 公开可访问的目录资源 URI 校验：只允许 HTTP(S)，不带凭据，
/// 查询参数不含 Token/Cookie 等敏感键。
Uri validatePublicCatalogUri(Uri value, String field) {
  final scheme = value.scheme.toLowerCase();
  if (!{'http', 'https'}.contains(scheme)) {
    throw FormatException('$field must be an http(s) URI');
  }
  if (value.userInfo.isNotEmpty) {
    throw FormatException('$field must not embed credentials');
  }
  if (value.queryParameters.keys.any(_isCredentialKey)) {
    throw FormatException('$field must not carry credential parameters');
  }
  return value;
}

/// 判断参数名是否属于凭据类敏感键（token、cookie、密码、密钥等）。
bool _isCredentialKey(String key) => RegExp(
  r'token|cookie|password|secret|api[_-]?key|auth',
  caseSensitive: false,
).hasMatch(key);
