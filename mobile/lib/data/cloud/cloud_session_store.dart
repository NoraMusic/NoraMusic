import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

/// 已登录云账号的基础资料（ID、邮箱、角色、可选昵称）。
class CloudAccountInfo {
  /// 以账号 ID、邮箱、角色与可选昵称构造不可变资料。
  const CloudAccountInfo({
    required this.id,
    required this.email,
    required this.role,
    this.nickname,
  });

  final String id;
  final String email;
  final String role;
  final String? nickname;

  /// 用于展示的昵称：优先服务端 nickname，缺失或空白时回退邮箱前缀。
  String get displayName {
    final trimmed = nickname?.trim() ?? '';
    if (trimmed.isNotEmpty) return trimmed;
    return email.split('@').first;
  }

  /// 从云接口返回的 JSON 构造账号资料。
  factory CloudAccountInfo.fromJson(Map<String, dynamic> json) {
    final rawNickname = json['nickname'];
    final trimmed = rawNickname is String ? rawNickname.trim() : '';
    return CloudAccountInfo(
      id: json['id'] as String,
      email: json['email'] as String,
      role: json['role'] as String,
      nickname: trimmed.isEmpty ? null : trimmed,
    );
  }

  /// 序列化为本地存储用的 JSON。
  Map<String, dynamic> toJson() => {
    'id': id,
    'email': email,
    'role': role,
    if (nickname != null && nickname!.isNotEmpty) 'nickname': nickname,
  };
}

/// 云服务会话：服务器地址、账号与访问/刷新令牌及过期时间。
class CloudSessionData {
  /// 各字段均可空，表示尚未完成对应阶段的登录。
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

  /// 是否已具备「账号 + 访问令牌」的完整登录态。
  bool get loggedIn => account != null && accessToken != null;

  /// 复制并覆盖字段；[clearAuth]=true 时清空账号与全部令牌（登出）。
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

  /// 从本地存储的 JSON 还原会话；缺字段或类型不符按 null 处理。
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

  /// 序列化会话；null 字段直接省略，避免落盘多余键。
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
  /// 同步读取当前会话；无缓存或未登录时返回 null。
  CloudSessionData? load();
  /// 持久化会话数据（含登出时的清空写入）。
  Future<void> save(CloudSessionData data);

  /// 异步预热同步缓存（文件实现在启动路径调用）。
  Future<void> warmUp() async {}
}

/// 把会话以 JSON 明文存放在应用文档目录的独立文件中。
class FileCloudSessionStore implements CloudSessionStore {
  /// 指定会话文件名（账号与一起听各自一份，隔离凭据）。
  FileCloudSessionStore(this.fileName);

  final String fileName;
  CloudSessionData? _cached;
  bool _loaded = false;

  /// 解析会话文件在应用文档目录下的完整路径。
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

  /// 先更新内存缓存再 flush 写盘，保证后续 [load] 立即可见最新会话。
  @override
  Future<void> save(CloudSessionData data) async {
    _cached = data;
    _loaded = true;
    final file = await _file();
    await file.writeAsString(jsonEncode(data.toJson()), flush: true);
  }
}
