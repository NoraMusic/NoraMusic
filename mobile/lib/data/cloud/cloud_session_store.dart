import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

class CloudAccountInfo {
  const CloudAccountInfo({
    required this.id,
    required this.email,
    required this.role,
  });

  final String id;
  final String email;
  final String role;

  factory CloudAccountInfo.fromJson(Map<String, dynamic> json) =>
      CloudAccountInfo(
        id: json['id'] as String,
        email: json['email'] as String,
        role: json['role'] as String,
      );

  Map<String, dynamic> toJson() => {'id': id, 'email': email, 'role': role};
}

class CloudSessionData {
  const CloudSessionData({
    this.serverUrl,
    this.account,
    this.accessToken,
    this.refreshToken,
    this.expiresAt,
  });

  /// 服务器 base URL（含结尾 `/`），例如 `http://10.0.2.2:8090/`。
  final String? serverUrl;
  final CloudAccountInfo? account;
  final String? accessToken;
  final String? refreshToken;
  final DateTime? expiresAt;

  bool get loggedIn => account != null && accessToken != null;

  CloudSessionData copyWith({
    String? serverUrl,
    CloudAccountInfo? account,
    String? accessToken,
    String? refreshToken,
    DateTime? expiresAt,
    bool clearAuth = false,
  }) => CloudSessionData(
    serverUrl: serverUrl ?? this.serverUrl,
    account: clearAuth ? null : (account ?? this.account),
    accessToken: clearAuth ? null : (accessToken ?? this.accessToken),
    refreshToken: clearAuth ? null : (refreshToken ?? this.refreshToken),
    expiresAt: clearAuth ? null : (expiresAt ?? this.expiresAt),
  );

  factory CloudSessionData.fromJson(Map<String, dynamic> json) {
    final account = json['account'];
    final expiresAt = json['expiresAt'];
    return CloudSessionData(
      serverUrl: json['serverUrl'] as String?,
      account: account is Map<String, dynamic>
          ? CloudAccountInfo.fromJson(account)
          : null,
      accessToken: json['accessToken'] as String?,
      refreshToken: json['refreshToken'] as String?,
      expiresAt: expiresAt is String ? DateTime.tryParse(expiresAt) : null,
    );
  }

  Map<String, dynamic> toJson() => {
    if (serverUrl != null) 'serverUrl': serverUrl,
    if (account != null) 'account': account!.toJson(),
    if (accessToken != null) 'accessToken': accessToken,
    if (refreshToken != null) 'refreshToken': refreshToken,
    if (expiresAt != null) 'expiresAt': expiresAt!.toIso8601String(),
  };
}

/// 会话持久化抽象。真机用文件存储；令牌明文落盘的风险记录在交接文档，
/// P2-06 交付安全存储时迁移。
abstract interface class CloudSessionStore {
  CloudSessionData? load();
  Future<void> save(CloudSessionData data);

  /// 异步预热同步缓存（文件实现在启动路径调用）。
  Future<void> warmUp() async {}
}

class FileCloudSessionStore implements CloudSessionStore {
  FileCloudSessionStore(this.fileName);

  final String fileName;
  CloudSessionData? _cached;
  bool _loaded = false;

  Future<File> _file() async {
    final dir = await getApplicationDocumentsDirectory();
    return File('${dir.path}/$fileName');
  }

  /// 同步读取内存缓存；缓存由 [warmUp] 在应用启动时预热，
  /// 未预热时返回 null（等价于无会话），不会读盘。
  @override
  CloudSessionData? load() => _loaded ? _cached : null;

  /// 应用启动时异步预热缓存，之后 [load] 同步命中。
  @override
  Future<void> warmUp() async {
    try {
      final file = await _file();
      if (file.existsSync()) {
        final decoded = jsonDecode(await file.readAsString());
        if (decoded is Map<String, dynamic>) {
          _cached = CloudSessionData.fromJson(decoded);
        }
      }
    } catch (_) {
      _cached = null;
    }
    _loaded = true;
  }

  @override
  Future<void> save(CloudSessionData data) async {
    _cached = data;
    _loaded = true;
    final file = await _file();
    await file.writeAsString(jsonEncode(data.toJson()), flush: true);
  }
}
