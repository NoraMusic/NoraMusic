import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/data/cloud/cloud_http.dart';
import 'package:noramusic/data/cloud/cloud_session_client.dart';
import 'package:noramusic/features/together/application/room_hub_providers.dart';

/// 云服务器连接配置。地址与会话由 [CloudSessionClient] 持久化，
/// 连接状态来自真实 GET /api/v1/health 握手（P2-08 接入 Go 服务端）。
class CloudServerConfig {
  const CloudServerConfig({
    this.serverUrl,
    this.serverName,
    this.connected = false,
    this.connecting = false,
    this.latencyMs,
    this.version,
  });

  final String? serverUrl;
  final String? serverName;
  final bool connected;

  /// 是否正在连接(connect 流程中)。
  final bool connecting;
  final int? latencyMs;
  final String? version;

  CloudServerConfig copyWith({
    String? serverUrl,
    String? serverName,
    bool? connected,
    bool? connecting,
    int? latencyMs,
    String? version,
  }) => CloudServerConfig(
    serverUrl: serverUrl ?? this.serverUrl,
    serverName: serverName ?? this.serverName,
    connected: connected ?? this.connected,
    connecting: connecting ?? this.connecting,
    latencyMs: latencyMs ?? this.latencyMs,
    version: version ?? this.version,
  );
}

class CloudServerNotifier extends Notifier<CloudServerConfig> {
  int _opToken = 0;

  CloudSessionClient get _client => ref.read(cloudSessionProvider);

  @override
  CloudServerConfig build() {
    final data = _client.data;
    final url = data.serverUrl;
    return CloudServerConfig(
      serverUrl: url,
      serverName: url == null ? null : Uri.parse(url).host,
      connected: url != null,
    );
  }

  /// 连接云服务器：真实握手 GET /api/v1/health，成功才持久化地址。
  /// 返回 null 表示成功，否则返回可展示的错误信息。
  Future<String?> connect(String url) async {
    final trimmed = url.trim();
    final uri = Uri.tryParse(trimmed);
    final valid =
        trimmed.isNotEmpty &&
        (trimmed.startsWith('http://') || trimmed.startsWith('https://')) &&
        uri != null &&
        uri.host.isNotEmpty;
    if (!valid) return '地址格式不正确';

    final token = ++_opToken;
    final normalized = trimmed.endsWith('/') ? trimmed : '$trimmed/';
    state = CloudServerConfig(
      serverUrl: normalized,
      serverName: uri.host,
      connecting: true,
    );
    final started = DateTime.now();
    try {
      final response = await _client.transport.send(
        Uri.parse('${normalized}api/v1/health'),
        method: 'GET',
        timeout: const Duration(seconds: 8),
      );
      if (token != _opToken) return null; // 迟到结果丢弃
      if (response.statusCode != 200) {
        state = CloudServerConfig(serverUrl: normalized, serverName: uri.host);
        return '服务器返回 ${response.statusCode}';
      }
      final data = response.jsonMap();
      final payload = data['data'];
      final service = payload is Map ? payload['service'] : null;
      if (service != 'noramusic') {
        state = CloudServerConfig(serverUrl: normalized, serverName: uri.host);
        return '不是 NoraMusic 云服务';
      }
      final latency = DateTime.now().difference(started).inMilliseconds;
      await _client.setServerUrl(normalized);
      if (token != _opToken) return null;
      state = CloudServerConfig(
        serverUrl: normalized,
        serverName: uri.host,
        connected: true,
        latencyMs: latency,
        version: payload is Map ? payload['apiVersion']?.toString() : null,
      );
      return null;
    } on CloudTransportException catch (error) {
      if (token != _opToken) return null;
      state = CloudServerConfig(serverUrl: normalized, serverName: uri.host);
      return error.message;
    } on FormatException {
      if (token != _opToken) return null;
      state = CloudServerConfig(serverUrl: normalized, serverName: uri.host);
      return '服务器响应格式异常';
    }
  }

  /// 断开连接，保留已配置的服务器地址。
  void disconnect() {
    _opToken++;
    final url = state.serverUrl;
    if (url == null) {
      state = const CloudServerConfig();
    } else {
      state = CloudServerConfig(serverUrl: url, serverName: state.serverName);
    }
  }

  /// 删除配置(恢复未配置状态)，同时清除持久化地址。
  void clear() {
    _opToken++;
    state = const CloudServerConfig();
    _client.clearServerUrl();
  }
}

final cloudServerProvider =
    NotifierProvider<CloudServerNotifier, CloudServerConfig>(
      CloudServerNotifier.new,
    );

/// 云服务是否可用(已配置地址且已连接)。
final cloudAvailableProvider = Provider<bool>(
  (ref) => ref.watch(
    cloudServerProvider.select((c) => c.connected && c.serverUrl != null),
  ),
);

/// 账号会话：真实登录 / 注册 / 登出，令牌由 [CloudSessionClient] 持久化。
class AccountSession {
  const AccountSession({
    this.loggedIn = false,
    this.nickname,
    this.avatarChar,
    this.lastError,
  });

  final bool loggedIn;
  final String? nickname;

  /// 头像占位字符(昵称首字)。
  final String? avatarChar;

  /// 最近一次登录/注册失败的可展示信息。
  final String? lastError;

  AccountSession copyWith({bool? loggedIn, String? nickname}) {
    final name = nickname ?? this.nickname;
    return AccountSession(
      loggedIn: loggedIn ?? this.loggedIn,
      nickname: name,
      avatarChar: (name != null && name.isNotEmpty) ? name[0] : null,
    );
  }
}

class AccountSessionNotifier extends Notifier<AccountSession> {
  CloudSessionClient get _client => ref.read(cloudSessionProvider);

  @override
  AccountSession build() {
    final data = _client.data;
    final account = data.account;
    if (account == null || !data.loggedIn) return const AccountSession();
    final name = account.email.split('@').first;
    return AccountSession(
      loggedIn: true,
      nickname: name,
      avatarChar: name.isEmpty ? null : name[0],
    );
  }

  /// 登录。返回 null 表示成功，否则返回可展示错误。
  Future<String?> login(String email, String password) async {
    if (!_configured) return '请先在「云服务器配置」中连接服务器';
    try {
      final account = await _client.login(email, password);
      state = _sessionFor(account.email);
      return null;
    } on CloudHttpException catch (error) {
      return describeAuthError(error.code);
    } on CloudTransportException catch (error) {
      return error.message;
    }
  }

  /// 注册（需要服务器开放注册并携带邀请码）。返回 null 表示成功。
  Future<String?> register(
    String email,
    String password,
    String inviteCode,
  ) async {
    if (!_configured) return '请先在「云服务器配置」中连接服务器';
    try {
      final account = await _client.register(email, password, inviteCode);
      state = _sessionFor(account.email);
      return null;
    } on CloudHttpException catch (error) {
      return describeAuthError(error.code);
    } on CloudTransportException catch (error) {
      return error.message;
    }
  }

  bool get _configured => _client.data.serverUrl != null;

  AccountSession _sessionFor(String email) {
    final name = email.split('@').first;
    return AccountSession(
      loggedIn: true,
      nickname: name,
      avatarChar: name.isEmpty ? null : name[0],
    );
  }

  static String describeAuthError(String code) => switch (code) {
    'AUTH_INVALID' => '账号或密码错误',
    'AUTH_EXPIRED' => '登录已过期，请重新登录',
    'INVITE_CODE_REQUIRED' => '该服务器注册需要邀请码',
    'INVITE_CODE_INVALID' => '邀请码无效',
    'REGISTRATION_UNAVAILABLE' => '该服务器暂未开放注册',
    'PASSWORD_WEAK' => '密码至少需要 12 位',
    'EMAIL_INVALID' => '邮箱格式不正确',
    'ACCOUNT_EXISTS' => '该邮箱已注册，请直接登录',
    'RATE_LIMITED' => '尝试过于频繁，请稍后再试',
    _ => '操作失败($code)',
  };

  Future<void> logout() async {
    await _client.logout();
    state = const AccountSession();
  }
}

final accountSessionProvider =
    NotifierProvider<AccountSessionNotifier, AccountSession>(
      AccountSessionNotifier.new,
    );
