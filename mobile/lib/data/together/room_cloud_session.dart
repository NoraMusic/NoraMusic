import 'package:noramusic/core/services/service_support.dart';
import 'package:noramusic/data/cloud/cloud_http.dart';
import 'package:noramusic/data/cloud/cloud_repository.dart';
import 'package:noramusic/data/cloud/cloud_session_client.dart';
import 'package:noramusic/data/cloud/cloud_session_store.dart';

/// 一起听房间复用账号页的安全会话与单飞刷新，仅借用基类的
/// 端点拼接与错误模型，实际请求全部委托给云仓库。
class RoomCloudSession extends CloudSessionClient {
  /// 绑定云仓库并转发其变更通知；房间使用独立的传输实例。
  RoomCloudSession(this.repository, CloudHttpTransport transport)
    : super(transport: transport, store: _UnusedStore()) {
    repository.addListener(notifyListeners);
  }

  final CloudRepository repository;
  final Set<ServiceCall> _calls = {};
  /// 取消所有在途的房间请求（页面退出时调用）。
  @override
  void cancelRequests() {
    for (final call in _calls.toList()) {
      call.cancel();
    }
  }

  /// 就绪状态以云仓库为准。
  @override
  Future<void> get ready => repository.ready;
  /// 数据分区键取自云仓库（服务器 + 账号）。
  @override
  String? get partition => repository.partition;
  /// 服务器地址即云仓库当前配置的 base URL。
  @override
  String? get baseUrl => repository.base?.toString();
  /// 登录状态跟随云仓库。
  @override
  bool get loggedIn => repository.loggedIn;
  /// 从云仓库会话即时拼装视图数据；房间自身不落盘令牌。
  @override
  CloudSessionData get data => CloudSessionData(
    serverUrl: baseUrl,
    account: repository.account == null
        ? null
        : CloudAccountInfo.fromJson(repository.account!),
    accessToken: repository.session?['accessToken'] as String?,
    expiresAt: DateTime.tryParse(
      repository.session?['expiresAt'] as String? ?? '',
    ),
  );

  /// 鉴权请求直接走云仓库的 request 通道（自带 Bearer 与刷新），
  /// 并把 ServiceFailure 映射回统一的 CloudHttpException 错误码。
  @override
  Future<Map<String, dynamic>> sendAuthed(
    String method,
    List<String> segments, {
    Object? body,
    Duration timeout = const Duration(seconds: 15),
  }) async {
    final call = ServiceCall(timeout: timeout);
    _calls.add(call);
    try {
      return object(
        await repository.request(method, segments.sublist(2), call, body: body),
      );
    } on ServiceFailure catch (error) {
      throw CloudHttpException(
        status: 400,
        code: error.code == 'NEEDS_LOGIN' ? 'NOT_LOGGED_IN' : error.code,
      );
    } finally {
      _calls.remove(call);
      call.finish();
    }
  }

  /// 刷新委托给云仓库的共享会话刷新（与账号页单飞互斥）。
  @override
  Future<void> refresh() => repository.refreshSession();

  /// 释放时先取消在途请求，再解除对云仓库的监听。
  @override
  void dispose() {
    cancelRequests();
    repository.removeListener(notifyListeners);
    super.dispose();
  }
}

/// 占位存储：房间会话完全跟随云仓库，禁止任何本地落盘。
class _UnusedStore implements CloudSessionStore {
  /// 房间不落盘，读取恒为空。
  @override
  CloudSessionData? load() => null;
  /// 无需预热。
  @override
  Future<void> warmUp() async {}
  /// 写入被禁止：令牌由安全云仓库统一管理。
  @override
  Future<void> save(CloudSessionData data) =>
      throw UnsupportedError('Rooms use the secure cloud repository');
}
