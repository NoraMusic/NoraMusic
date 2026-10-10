import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:noramusic/data/cloud/cloud_http.dart';
import 'package:noramusic/data/cloud/cloud_session_store.dart';

/// 云会话客户端：登录 / 注册 / 刷新 / 登出，以及自动附加 Bearer
/// 并在 AUTH_EXPIRED 时自动刷新重试一次的鉴权请求通道。
///
/// 契约以 Go 实现为准（backend/internal/server/auth.go）：
/// - POST /api/v1/auth/login {email,password} → data.{account,session}
/// - POST /api/v1/auth/register {email,password,inviteCode} → 同上
/// - POST /api/v1/auth/refresh {refreshToken} → data.session（旧 token 一次性，重放吊销全会话）
/// - accessToken TTL 15 分钟，过期返回 401 AUTH_EXPIRED。
class CloudSessionClient extends ChangeNotifier {
  /// 绑定传输与会话存储；构造时异步预热会话缓存，读取同步可用。
  CloudSessionClient({required this.transport, required this.store}) {
    unawaited(store.warmUp());
    _data = store.load() ?? const CloudSessionData();
  }

  final CloudHttpTransport transport;
  final CloudSessionStore store;
  late CloudSessionData _data;
  Future<void>? _refreshInFlight;

  /// 当前会话数据。
  CloudSessionData get data => _data;

  /// 已配置的云服务器 base URL，未配置时为 null。
  String? get baseUrl => _data.serverUrl;

  /// 是否已登录（有账号和访问令牌）。
  bool get loggedIn => _data.loggedIn;
  /// 会话无需异步初始化，立即就绪。
  Future<void> get ready => Future.value();
  /// 本客户端不持有可取消的请求，空实现以对齐接口。
  void cancelRequests() {}
  /// 数据分区键：服务器 + 账号 ID，未登录时为 null。
  String? get partition => loggedIn ? '$baseUrl:${data.account!.id}' : null;

  /// 拼接 REST/WS 端点：base 结尾 `/` 与相对路径（不以 `/` 开头）。
  Uri endpoint(List<String> segments, {bool websocket = false}) {
    final base = data.serverUrl;
    if (base == null) {
      throw const CloudTransportException('尚未配置云服务器');
    }
    final normalized = base.endsWith('/') ? base : '$base/';
    final uri = Uri.parse('$normalized${segments.join('/')}');
    if (!websocket) return uri;
    return uri.replace(scheme: uri.scheme == 'https' ? 'wss' : 'ws');
  }

  /// 保存并立即持久化云服务器地址。
  Future<void> setServerUrl(String url) async {
    _data = _data.copyWith(serverUrl: url);
    await store.save(_data);
  }

  /// 清空整个会话（含服务器地址），回到未配置状态。
  Future<void> clearServerUrl() async {
    _data = const CloudSessionData();
    await store.save(_data);
  }

  /// 未鉴权请求（health 等）。
  Future<Map<String, dynamic>> send(
    String method,
    List<String> segments, {
    Object? body,
    Duration timeout = const Duration(seconds: 15),
  }) async {
    final response = await transport.send(
      endpoint(segments),
      method: method,
      jsonBody: body,
      timeout: timeout,
    );
    return _unwrap(response);
  }

  /// 鉴权请求：自动附加 Bearer；401 AUTH_EXPIRED 时刷新一次后重试。
  Future<Map<String, dynamic>> sendAuthed(
    String method,
    List<String> segments, {
    Object? body,
    Duration timeout = const Duration(seconds: 15),
  }) async {
    final token = _data.accessToken;
    if (token == null) {
      throw const CloudHttpException(status: 401, code: 'NOT_LOGGED_IN');
    }
    var response = await transport.send(
      endpoint(segments),
      method: method,
      headers: {'Authorization': 'Bearer $token'},
      jsonBody: body,
      timeout: timeout,
    );
    if (response.statusCode == 401 && _isAuthExpired(response.body)) {
      await refresh();
      final refreshed = _data.accessToken;
      if (refreshed == null) {
        throw const CloudHttpException(status: 401, code: 'AUTH_EXPIRED');
      }
      response = await transport.send(
        endpoint(segments),
        method: method,
        headers: {'Authorization': 'Bearer $refreshed'},
        jsonBody: body,
        timeout: timeout,
      );
    }
    return _unwrap(response);
  }

  /// 用邮箱密码登录并持久化新会话。
  Future<CloudAccountInfo> login(String email, String password) =>
      _authenticate('login', {'email': email.trim(), 'password': password});

  /// 使用邀请码注册账号并直接建立会话。
  Future<CloudAccountInfo> register(
    String email,
    String password,
    String inviteCode,
  ) => _authenticate('register', {
    'email': email.trim(),
    'password': password,
    'inviteCode': inviteCode,
  });

  /// 登录/注册共用流程：POST 对应端点，解析 account+session 并落盘。
  Future<CloudAccountInfo> _authenticate(
    String path,
    Map<String, dynamic> body,
  ) async {
    final data = await send('POST', ['api', 'v1', 'auth', path], body: body);
    final accountJson = data['account'];
    final sessionJson = data['session'];
    if (accountJson is! Map<String, dynamic> ||
        sessionJson is! Map<String, dynamic>) {
      throw const CloudHttpException(status: 502, code: 'INVALID_RESPONSE');
    }
    final account = CloudAccountInfo.fromJson(accountJson);
    await _persistSession(sessionJson, account: account);
    return account;
  }

  /// 刷新 accessToken。并发调用共享同一次刷新；refreshToken 一次性轮换，
  /// 刷新失败视为会话吊销，本地登出。
  Future<void> refresh() async {
    final inFlight = _refreshInFlight;
    if (inFlight != null) return inFlight;
    final future = _refreshOnce();
    _refreshInFlight = future;
    try {
      await future;
    } finally {
      if (identical(_refreshInFlight, future)) _refreshInFlight = null;
    }
  }

  /// 单次刷新实现：任何失败（含旧 refreshToken 重放被吊销）都本地登出。
  Future<void> _refreshOnce() async {
    final refreshToken = _data.refreshToken;
    if (refreshToken == null) {
      throw const CloudHttpException(status: 401, code: 'AUTH_EXPIRED');
    }
    final response = await transport.send(
      endpoint(['api', 'v1', 'auth', 'refresh']),
      method: 'POST',
      jsonBody: {'refreshToken': refreshToken},
    );
    if (response.statusCode != 200) {
      await logoutLocally();
      throw cloudHttpException(response.statusCode, response.body);
    }
    final data = _unwrap(response);
    final sessionJson = data['session'];
    if (sessionJson is! Map<String, dynamic>) {
      await logoutLocally();
      throw const CloudHttpException(status: 502, code: 'INVALID_RESPONSE');
    }
    await _persistSession(sessionJson);
  }

  /// 校验并写入新的双令牌与过期时间；缺少任一键视为服务端响应非法。
  Future<void> _persistSession(
    Map<String, dynamic> sessionJson, {
    CloudAccountInfo? account,
  }) async {
    final accessToken = sessionJson['accessToken'] as String?;
    final newRefreshToken = sessionJson['refreshToken'] as String?;
    if (accessToken == null || newRefreshToken == null) {
      throw const CloudHttpException(status: 502, code: 'INVALID_RESPONSE');
    }
    final expiresAtRaw = sessionJson['expiresAt'];
    _data = _data.copyWith(
      accessToken: accessToken,
      refreshToken: newRefreshToken,
      expiresAt: expiresAtRaw is String
          ? DateTime.tryParse(expiresAtRaw)
          : null,
      account: account ?? _data.account,
    );
    await store.save(_data);
  }

  /// 服务端登出（尽力而为）+ 本地清理。
  Future<void> logout() async {
    try {
      if (_data.loggedIn) {
        await sendAuthed('POST', ['api', 'v1', 'auth', 'logout']);
      }
    } on CloudHttpException {
      // 登出失败不阻塞本地清理。
    } on CloudTransportException {
      // 同上。
    }
    await logoutLocally();
  }

  /// 仅清理本地令牌与账号，保留服务器地址以便再次登录。
  Future<void> logoutLocally() async {
    _data = _data.copyWith(clearAuth: true);
    await store.save(_data);
  }

  /// 拆响应信封：2xx 取 data 字段，非 2xx 转成带错误码的异常。
  Map<String, dynamic> _unwrap(CloudHttpResponse response) {
    if (response.statusCode >= 200 && response.statusCode < 300) {
      final map = response.jsonMap();
      final data = map['data'];
      if (data is Map<String, dynamic>) return data;
      throw const CloudHttpException(status: 502, code: 'INVALID_RESPONSE');
    }
    throw cloudHttpException(response.statusCode, response.body);
  }

  /// 粗粒度判断 401 响应是否为令牌过期（值得刷新重试的情形）。
  static bool _isAuthExpired(String body) => body.contains('AUTH_EXPIRED');
}
