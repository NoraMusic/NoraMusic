import 'package:noramusic/core/services/service_support.dart';
import 'package:noramusic/data/cloud/cloud_http.dart';
import 'package:noramusic/data/cloud/cloud_repository.dart';
import 'package:noramusic/data/cloud/cloud_session_client.dart';
import 'package:noramusic/data/cloud/cloud_session_store.dart';

/// Rooms reuse the account page's secure session and single-flight refresh.
class RoomCloudSession extends CloudSessionClient {
  RoomCloudSession(this.repository, CloudHttpTransport transport)
    : super(transport: transport, store: _UnusedStore()) {
    repository.addListener(notifyListeners);
  }

  final CloudRepository repository;
  final Set<ServiceCall> _calls = {};
  @override
  void cancelRequests() {
    for (final call in _calls.toList()) {
      call.cancel();
    }
  }

  @override
  Future<void> get ready => repository.ready;
  @override
  String? get partition => repository.partition;
  @override
  String? get baseUrl => repository.base?.toString();
  @override
  bool get loggedIn => repository.loggedIn;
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

  @override
  Future<void> refresh() => repository.refreshSession();

  @override
  void dispose() {
    cancelRequests();
    repository.removeListener(notifyListeners);
    super.dispose();
  }
}

class _UnusedStore implements CloudSessionStore {
  @override
  CloudSessionData? load() => null;
  @override
  Future<void> warmUp() async {}
  @override
  Future<void> save(CloudSessionData data) =>
      throw UnsupportedError('Rooms use the secure cloud repository');
}
