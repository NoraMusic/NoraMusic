import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import 'package:noramusic/core/services/service_support.dart';
import 'package:noramusic/data/cloud/cloud_store.dart';
import 'package:noramusic/domain/models/shared_track_snapshot.dart';

final cloudRepositoryProvider = Provider<CloudRepository>((ref) {
  final repository = CloudRepository(CloudStore(), const DeviceSecretStore());
  ref.onDispose(repository.dispose);
  return repository;
});

class CloudRepository extends ChangeNotifier {
  CloudRepository(this.store, this.secrets, {Dio? http})
    : http = http ?? isolatedDio() {
    ready = _load();
    // Consumers still receive initialization failures through ready.
    unawaited(ready.catchError((Object _) {}));
  }
  final CloudStore store;
  final SecretStore secrets;
  final Dio http;
  late final Future<void> ready;
  Uri? base;
  Map<String, dynamic>? session;
  Map<String, dynamic>? account;
  int _generation = 0;
  final _calls = <ServiceCall>{};
  Future<void>? _refreshing;
  bool _disposed = false;
  Future<void> _secureWrites = Future.value();
  bool _syncing = false;
  String? get serverId => base == null ? null : stableId(base.toString());
  String? get partition => account == null || serverId == null
      ? null
      : '$serverId:${account!['id']}';
  bool get loggedIn => session != null && account != null;
  int get generation => _generation;

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  void checkGeneration(int expected) {
    if (_disposed || expected != _generation) {
      throw const ServiceFailure('CANCELLED');
    }
  }

  Future<void> _load() async {
    final raw = await secrets.read('cloud-config');
    if (raw != null) base = serviceBase(raw, allowHttp: true);
    if (serverId != null) {
      final saved = await secrets.read('session:$serverId');
      if (saved != null) {
        final data = object(jsonDecode(saved));
        session = object(data['session']);
        account = object(data['account']);
      }
    }
    if (!_disposed) notifyListeners();
  }

  Future<void> _writeSecret(String key, String? value) {
    final next = _secureWrites.then((_) => secrets.write(key, value));
    _secureWrites = next.catchError((Object _) {});
    return next;
  }

  void _invalidate() {
    _generation++;
    for (final call in _calls.toList()) {
      call.cancel();
    }
    _calls.clear();
    _refreshing = null;
  }

  Future<void> configure(String value) async {
    await ready;
    final next = value.trim().isEmpty
        ? null
        : serviceBase(value, allowHttp: true);
    if (next?.pathSegments
            .where((p) => p.isNotEmpty)
            .toList()
            .join('/')
            .endsWith('api/v1') ==
        true) {
      throw const ServiceFailure('INVALID_SERVER_URL');
    }
    _invalidate();
    final generation = _generation;
    base = next;
    session = null;
    account = null;
    notifyListeners();
    await _writeSecret('cloud-config', base?.toString());
    if (next != null) {
      final saved = await secrets.read('session:${stableId(next.toString())}');
      if (generation != _generation) return;
      if (saved != null) {
        final data = object(jsonDecode(saved));
        session = object(data['session']);
        account = object(data['account']);
      }
    }
    notifyListeners();
  }

  Future<Map<String, dynamic>> probe(String value, ServiceCall call) async {
    final uri = serviceBase(value, allowHttp: true);
    final data = object(
      await request('GET', ['health'], call, authenticated: false, target: uri),
    );
    if (data['service'] != 'noramusic' || data['apiVersion'] != 'v1') {
      throw const ServiceFailure('INCOMPATIBLE_SERVER');
    }
    return data;
  }

  Future<dynamic> request(
    String method,
    List<String> path,
    ServiceCall call, {
    dynamic body,
    bool authenticated = true,
    Uri? target,
    Uri? rawTarget,
    Map<String, String>? query,
    Map<String, String>? headers,
    String apiVersion = 'v1',
    FutureOr<void> Function(List<int> chunk)? onChunk,
    void Function(int received, int total)? onReceiveProgress,
    ResponseType? responseType,
    String? expectedPartition,
    int maxBytes = 2 * 1024 * 1024,
    Duration? receiveTimeout,
    bool followRedirects = false,
  }) async {
    await call.wait(ready);
    call.check();
    final uri = target ?? base;
    if (rawTarget != null && authenticated) {
      throw const ServiceFailure('UNTRUSTED_ORIGIN');
    }
    if (rawTarget != null &&
        (rawTarget.scheme != 'https' ||
            rawTarget.host.isEmpty ||
            rawTarget.userInfo.isNotEmpty)) {
      throw const ServiceFailure('UNTRUSTED_ORIGIN');
    }
    if (uri == null && rawTarget == null) {
      throw const ServiceFailure('CLOUD_NOT_CONFIGURED');
    }
    if (authenticated && target != null && target != base) {
      throw const ServiceFailure('UNTRUSTED_ORIGIN');
    }
    final generation = _generation;
    if (expectedPartition != null && partition != expectedPartition) {
      throw const ServiceFailure('CANCELLED');
    }
    _calls.add(call);
    try {
      if (authenticated) {
        if (!loggedIn) throw const ServiceFailure('NEEDS_LOGIN');
        if (!DateTime.parse(session!['expiresAt'] as String)
            .isAfter(DateTime.now())) {
          await call.wait(_refresh());
        }
      }
      for (var attempt = 0; attempt < 2; attempt++) {
        call.check();
        if (generation != _generation) throw const ServiceFailure('CANCELLED');
        final usedAccess = authenticated ? session!['accessToken'] : null;
        final response = await http.requestUri<dynamic>(
          rawTarget ?? endpoint(uri!, ['api', apiVersion, ...path], query: query),
          data: body is FormData ? body.clone() : body,
          cancelToken: call.token,
          options: Options(
            method: method,
            responseType: ResponseType.stream,
            receiveTimeout: receiveTimeout,
            followRedirects: followRedirects,
            headers: {
              if (rawTarget == null) 'X-Nora-Object-Storage': 'v1',
              if (usedAccess != null) 'Authorization': 'Bearer $usedAccess',
              ...?headers,
            },
          ),
        );
        call.check();
        if (generation != _generation) throw const ServiceFailure('CANCELLED');
        if (response.statusCode == 401 && authenticated && attempt == 0) {
          await (response.data as ResponseBody).stream.listen(null).cancel();
          if (session?['accessToken'] == usedAccess) {
            await call.wait(_refresh());
          }
          continue;
        }
        if (response.statusCode == 204) {
          await (response.data as ResponseBody).stream.listen(null).cancel();
          return null;
        }
        final bytes = <int>[];
        var receivedBytes = 0;
        final totalBytes = int.tryParse(
              response.headers.value(Headers.contentLengthHeader) ?? '',
            ) ?? -1;
        if (response.statusCode! < 300) onReceiveProgress?.call(0, totalBytes);
        await for (final chunk in (response.data as ResponseBody).stream) {
          call.check();
          receivedBytes += chunk.length;
          if (receivedBytes > maxBytes) {
            call.cancel();
            throw const ServiceFailure('RESPONSE_TOO_LARGE');
          }
          if (onChunk != null && response.statusCode! < 300) {
            await onChunk(chunk);
          } else {
            bytes.addAll(chunk);
          }
          if (response.statusCode! < 300) {
            onReceiveProgress?.call(receivedBytes, totalBytes);
          }
        }
        call.check();
        checkGeneration(generation);
        if (onChunk != null && response.statusCode! < 300) return null;
        dynamic data;
        if (responseType != ResponseType.bytes || response.statusCode! >= 300) {
          try {
            data = jsonDecode(utf8.decode(bytes));
          } catch (_) {
            throw const ServiceFailure('INVALID_RESPONSE');
          }
        }
        if (response.statusCode! >= 300) {
          throw ServiceFailure(
            data is Map && data['error'] is Map
                ? (data['error']['code'] as String? ?? 'INVALID_RESPONSE')
                : response.statusCode == 429
                ? 'RATE_LIMITED'
                : 'INVALID_RESPONSE',
          );
        }
        return responseType == ResponseType.bytes
            ? bytes
            : object(data)['data'];
      }
      throw const ServiceFailure('AUTH_EXPIRED');
    } on DioException catch (e) {
      transportFailure(e, call);
    } finally {
      _calls.remove(call);
    }
  }

  Future<void> refreshSession() => _refresh();

  Future<void> _refresh() {
    if (_refreshing != null) return _refreshing!;
    final future = _doRefresh();
    _refreshing = future;
    unawaited(
      future.then(
        (_) {
          if (identical(_refreshing, future)) _refreshing = null;
        },
        onError: (Object _, StackTrace _) {
          if (identical(_refreshing, future)) _refreshing = null;
        },
      ),
    );
    return future;
  }

  Future<void> _doRefresh() async {
    final generation = _generation;
    final key = 'session:$serverId';
    final call = ServiceCall();
    try {
      final data = object(
        await request(
          'POST',
          ['auth', 'refresh'],
          call,
          authenticated: false,
          body: {'refreshToken': session!['refreshToken']},
        ),
      );
      call.check();
      if (generation != _generation) throw const ServiceFailure('CANCELLED');
      session = object(data['session']);
      await _writeSecret(
        key,
        jsonEncode({'account': account, 'session': session}),
      );
    } on ServiceFailure catch (e) {
      if (e.code == 'AUTH_EXPIRED' && generation == _generation) {
        session = null;
        account = null;
        await _writeSecret(key, null);
        notifyListeners();
      }
      rethrow;
    } finally {
      call.finish();
    }
  }

  Future<void> authenticate(
    String email,
    String password,
    ServiceCall call, {
    String? invite,
  }) async {
    await call.wait(ready);
    _invalidate();
    final generation = _generation;
    final key = 'session:$serverId';
    final data = object(
      await request(
        'POST',
        ['auth', invite == null ? 'login' : 'register'],
        call,
        authenticated: false,
        body: {
          'email': email.trim(),
          'password': password,
          'inviteCode': ?invite,
        },
      ),
    );
    call.check();
    checkGeneration(generation);
    final nextAccount = object(data['account']);
    final nextSession = object(data['session']);
    await _writeSecret(key, jsonEncode(data));
    checkGeneration(generation);
    if (call.cancelled) {
      await _writeSecret(key, null);
      call.check();
    }
    account = nextAccount;
    session = nextSession;
    notifyListeners();
  }

  Future<bool> logout() async {
    await ready;
    final uri = base;
    final access = session?['accessToken'];
    final key = 'session:$serverId';
    _invalidate();
    session = null;
    account = null;
    notifyListeners();
    await _writeSecret(key, null);
    if (uri == null || access == null) return true;
    final call = ServiceCall(timeout: const Duration(seconds: 5));
    try {
      final response = await http.postUri<dynamic>(
        endpoint(uri, ['api', 'v1', 'auth', 'logout']),
        cancelToken: call.token,
        options: Options(headers: {'Authorization': 'Bearer $access'}),
      );
      return response.statusCode == 204;
    } catch (_) {
      return false;
    } finally {
      call.finish();
    }
  }

  String requirePartition() {
    final value = partition;
    if (value == null) throw const ServiceFailure('NEEDS_LOGIN');
    return value;
  }

  Future<List<Map<String, dynamic>>> playlists() async {
    await ready;
    return store.list('playlists:${requirePartition()}');
  }

  Future<List<Map<String, dynamic>>> localPlaylists() =>
      store.list('local-playlists');

  Future<void> saveLocalPlaylist(Map<String, dynamic> value) async {
    validatePlaylist(value);
    await store.put('local-playlists', value['id'] as String, value);
    notifyListeners();
  }

  static void validatePlaylist(Map<String, dynamic> value) {
    if (value.keys.any(
          (k) => !{
            'id',
            'title',
            'description',
            'version',
            'entries',
            'ownerId',
            'createdAt',
            'updatedAt',
          }.contains(k),
        ) ||
        value['id'] is! String ||
        (value['id'] as String).isEmpty ||
        (value['id'] as String).length > 128 ||
        (value['version'] != null &&
            (value['version'] is! int || (value['version'] as int) < 0)) ||
        (value['description'] != null &&
            (value['description'] is! String ||
                utf8.encode(value['description'] as String).length > 2048)) ||
        value['title'] is! String ||
        (value['title'] as String).trim().isEmpty ||
        utf8.encode(value['title'] as String).length > 256 ||
        value['entries'] is! List ||
        (value['entries'] as List).length > 500) {
      throw const ServiceFailure('INVALID_PLAYLIST');
    }
    final ids = <String>{};
    final keys = <String>{};
    for (final entry in value['entries'] as List) {
      final e = object(entry);
      if (e.keys.any(
            (k) => !{'id', 'trackKey', 'snapshot', 'position'}.contains(k),
          ) ||
          e['id'] is! String ||
          !ids.add(e['id'] as String)) {
        throw const ServiceFailure('INVALID_PLAYLIST');
      }
      final snap = SharedTrackSnapshot.fromJson(object(e['snapshot']));
      if (snap.key.toString() != e['trackKey'] ||
          !keys.add(snap.key.toString())) {
        throw const ServiceFailure('INVALID_PLAYLIST');
      }
    }
  }

  Future<void> savePlaylist(
    Map<String, dynamic> value, {
    bool delete = false,
  }) async {
    validatePlaylist(value);
    final p = requirePartition();
    final entity = value['id'] as String;
    await store.transaction(() async {
      // Keep one immutable in-flight operation per entity; retry it before editing again.
      final pending = await store.list('outbox:$p');
      if (pending.any((op) => op['entityId'] == entity)) {
        throw const ServiceFailure('PENDING_SYNC');
      }
      final version = value['version'] as int? ?? 0;
      final op = {
        'operationId': const Uuid().v4(),
        'entityId': entity,
        'type': delete
            ? 'playlist.delete'
            : version == 0
            ? 'playlist.create'
            : 'playlist.update',
        'baseVersion': version,
        'payload': delete
            ? <String, dynamic>{}
            : {
                'title': value['title'],
                'description': value['description'] ?? '',
                'entries': value['entries'],
              },
      };
      await store.put('outbox:$p', op['operationId'] as String, op);
      await store.enqueueOperation(
        operationId: op['operationId'] as String,
        entityType: 'playlist',
        entityId: entity,
        operation: delete ? 'delete' : 'upsert',
        payload: delete
            ? <String, dynamic>{}
            : value,
      );
      if (delete) {
        await store.remove('playlists:$p', entity);
      } else {
        await store.put('playlists:$p', entity, value);
      }
    });
    notifyListeners();
  }

  Future<List<Map<String, dynamic>>> conflicts() =>
      store.list('conflicts:${requirePartition()}');

  Future<void> rebuildMirror(ServiceCall call) async {
    if (_syncing) throw const ServiceFailure('SYNC_BUSY');
    final p = requirePartition();
    final generation = _generation;
    _syncing = true;
    try {
      final snapshot = object(
        await request(
          'GET',
          ['sync', 'snapshot'],
          call,
          expectedPartition: p,
          maxBytes: 16 * 1024 * 1024,
        ),
      );
      final remote = (snapshot['playlists'] as List).map(object).toList();
      for (final playlist in remote) {
        validatePlaylist(playlist);
      }
      call.check();
      checkGeneration(generation);
      await store.transaction(() async {
        final pending = await store.list('outbox:$p');
        final pendingIds = pending.map((op) => op['entityId']).toSet();
        final remoteIds = remote.map((playlist) => playlist['id']).toSet();
        for (final op in pending) {
          if (op['type'] != 'playlist.create' &&
              !remoteIds.contains(op['entityId'])) {
            await store.put('conflicts:$p', op['operationId'] as String, {
              'operationId': op['operationId'],
              'entityId': op['entityId'],
              'deleted': true,
              'serverVersion': 0,
            });
          }
        }
        for (final old in await store.list('playlists:$p')) {
          if (!pendingIds.contains(old['id'])) {
            await store.remove('playlists:$p', old['id'] as String);
          }
        }
        for (final old in await store.list('remote:$p')) {
          await store.remove('remote:$p', old['entityId'] as String);
        }
        for (final playlist in remote) {
          final id = playlist['id'] as String;
          await store.put('remote:$p', id, {
            'entityId': id,
            'operation': 'upsert',
            'payload': playlist,
          });
          if (!pendingIds.contains(id)) {
            await store.put('playlists:$p', id, playlist);
          }
        }
        await store.put('cursor', p, {'value': snapshot['cursor']});
        call.check();
        checkGeneration(generation);
      });
    } finally {
      _syncing = false;
      notifyListeners();
    }
  }

  Future<void> synchronize(ServiceCall call) async {
    if (_syncing) throw const ServiceFailure('SYNC_BUSY');
    final p = requirePartition();
    final generation = _generation;
    _syncing = true;
    try {
      var more = true;
      while (more) {
        call.check();
        checkGeneration(generation);
        final cursor = (await store.get('cursor', p))?['value'] ?? 0;
        final conflicts = await store.list('conflicts:$p');
        final blocked = conflicts.map((c) => c['operationId']).toSet();
        final ops = (await store.list('outbox:$p'))
            .where((op) => !blocked.contains(op['operationId']))
            .take(50)
            .toList();
        checkGeneration(generation);
        final result = object(
          await request(
            'POST',
            ['sync'],
            call,
            expectedPartition: p,
            maxBytes: 64 * 1024 * 1024,
            body: {
              'deviceId': 'mobile-${stableId(p).substring(0, 24)}',
              'cursor': cursor,
              'operations': ops,
            },
          ),
        );
        call.check();
        checkGeneration(generation);
        final changes = (result['changes'] as List).map(object).toList();
        await store.transaction(() async {
          for (final id in result['ackedOperationIds'] as List) {
            await store.remove('outbox:$p', id as String);
            await store.remove('conflicts:$p', id);
          }
          for (final link in result['entityLinks'] as List) {
            await store.remove('playlists:$p', link['localId'] as String);
          }
          final pending = await store.list('outbox:$p');
          for (final c in changes) {
            final id = c['entityId'] as String;
            if (c['operation'] != 'delete') {
              validatePlaylist(object(c['payload']));
            }
            await store.put('remote:$p', id, c);
            if (!pending.any((op) => op['entityId'] == id)) {
              if (c['operation'] == 'delete') {
                await store.remove('playlists:$p', id);
              } else {
                await store.put('playlists:$p', id, object(c['payload']));
              }
            }
          }
          for (final conflict in (result['conflicts'] as List).map(object)) {
            await store.put(
              'conflicts:$p',
              conflict['operationId'] as String,
              conflict,
            );
          }
          await store.put('cursor', p, {'value': result['nextCursor']});
          call.check();
          checkGeneration(generation);
        });
        more =
            changes.length == 100 ||
            (ops.length == 50 &&
                (result['ackedOperationIds'] as List).isNotEmpty);
      }
    } finally {
      _syncing = false;
      notifyListeners();
    }
  }

  Future<void> resolveConflict(
    Map<String, dynamic> conflict, {
    required bool keepLocal,
  }) async {
    final p = requirePartition();
    final id = conflict['entityId'] as String;
    final opId = conflict['operationId'] as String;
    await store.transaction(() async {
      final old = await store.get('outbox:$p', opId);
      if (old == null) return;
      final remote = await store.get('remote:$p', id);
      await store.remove('outbox:$p', opId);
      await store.remove('conflicts:$p', opId);
      if (keepLocal) {
        final next = Map<String, dynamic>.from(old);
        next['operationId'] = const Uuid().v4();
        next['baseVersion'] = conflict['serverVersion'];
        if (conflict['deleted'] == true) {
          next['baseVersion'] = 0;
          next['entityId'] = const Uuid().v4();
          next['type'] = 'playlist.create';
          if (old['type'] == 'playlist.delete') return;
          final local = await store.get('playlists:$p', id);
          await store.remove('playlists:$p', id);
          if (local != null) {
            await store.put('playlists:$p', next['entityId'] as String, {
              ...local,
              'id': next['entityId'],
              'version': 0,
            });
          }
        }
        await store.put('outbox:$p', next['operationId'] as String, next);
      } else if (remote == null || remote['operation'] == 'delete') {
        await store.remove('playlists:$p', id);
      } else {
        await store.put('playlists:$p', id, object(remote['payload']));
      }
    });
    notifyListeners();
  }

  Future<Map<String, dynamic>> syncSummary(ServiceCall call) async =>
      object(await request('GET', ['sync', 'summary'], call, apiVersion: 'v2'));

  Future<Map<String, dynamic>> syncBatch(
    ServiceCall call,
    Map<String, dynamic> body,
  ) async => object(await request(
        'POST',
        ['sync', 'batch'],
        call,
        apiVersion: 'v2',
        body: body,
        maxBytes: 16 * 1024 * 1024,
      ));

  Future<Map<String, dynamic>> syncSnapshotV2(ServiceCall call) async =>
      object(await request(
        'GET',
        ['sync', 'snapshot'],
        call,
        apiVersion: 'v2',
        maxBytes: 16 * 1024 * 1024,
      ));

  Future<void> clearRemoteHabits(ServiceCall call) async {
    await request('DELETE', ['sync', 'habits'], call, apiVersion: 'v2');
  }

  @override
  void dispose() {
    _disposed = true;
    _invalidate();
    http.close(force: true);
    unawaited(store.close());
    super.dispose();
  }
}
