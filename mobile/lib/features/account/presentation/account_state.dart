import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 云服务器连接配置(P0 会话内内存态)。
/// P2 接入真实 CloudApiClient 后改为持久化 + 真实握手。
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

/// 云服务器连接状态(P0 内存态,P2 接入真实 CloudApiClient)。
class CloudServerNotifier extends Notifier<CloudServerConfig> {
  int _opToken = 0;

  @override
  CloudServerConfig build() => const CloudServerConfig();

  /// 连接云服务器(模拟):trim 后非空且以 http:// 或 https:// 开头才接受,
  /// 非法输入返回 false 且不改状态;合法输入置 connecting→connected,
  /// serverName 取 host,模拟延迟 23ms、版本 v0.3.2。
  Future<bool> connect(String url) async {
    final trimmed = url.trim();
    final uri = Uri.tryParse(trimmed);
    final valid =
        trimmed.isNotEmpty &&
        (trimmed.startsWith('http://') || trimmed.startsWith('https://')) &&
        uri != null &&
        uri.host.isNotEmpty;
    if (!valid) return false;

    final token = ++_opToken;
    state = CloudServerConfig(
      serverUrl: trimmed,
      serverName: uri.host,
      connecting: true,
    );
    // 模拟握手延迟;迟到结果(期间 disconnect/clear/重新 connect)直接丢弃。
    await Future<void>.delayed(const Duration(milliseconds: 300));
    if (token != _opToken) return false;
    state = CloudServerConfig(
      serverUrl: trimmed,
      serverName: uri.host,
      connected: true,
      latencyMs: 23,
      version: 'v0.3.2',
    );
    return true;
  }

  /// 断开连接,保留已配置的服务器地址。
  void disconnect() {
    _opToken++;
    final url = state.serverUrl;
    if (url == null) {
      state = const CloudServerConfig();
    } else {
      state = CloudServerConfig(serverUrl: url, serverName: state.serverName);
    }
  }

  /// 删除配置(恢复未配置状态)。
  void clear() {
    _opToken++;
    state = const CloudServerConfig();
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

/// 账号会话(P0 会话内内存态,P2 接入真实账号 API)。
class AccountSession {
  const AccountSession({
    this.loggedIn = false,
    this.nickname,
    this.avatarChar,
  });

  final bool loggedIn;
  final String? nickname;

  /// 头像占位字符(昵称首字)。
  final String? avatarChar;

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
  @override
  AccountSession build() => const AccountSession();

  /// 登录(模拟):账号与密码非空才接受,昵称缺省为「乐小星」。
  bool login(String account, String password, {String? nickname}) {
    if (account.trim().isEmpty || password.isEmpty) return false;
    final name = (nickname == null || nickname.trim().isEmpty)
        ? '乐小星'
        : nickname.trim();
    state = AccountSession(
      loggedIn: true,
      nickname: name,
      avatarChar: name[0],
    );
    return true;
  }

  void logout() => state = const AccountSession();
}

final accountSessionProvider =
    NotifierProvider<AccountSessionNotifier, AccountSession>(
      AccountSessionNotifier.new,
    );
