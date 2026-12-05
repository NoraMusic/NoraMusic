import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import 'package:noramusic/core/services/service_support.dart';
import 'package:noramusic/data/cloud/cloud_store.dart';
import 'package:noramusic/core/platform/app_platform.dart';
import 'package:noramusic/domain/models/shared_track_snapshot.dart';

/// 云仓库全局单例；账号、云歌单、云同步与备份共用同一实例。
final cloudRepositoryProvider = Provider<CloudRepository>((ref) {
  final repository = CloudRepository(CloudStore(), const DeviceSecretStore());
  ref.onDispose(repository.dispose);
  return repository;
});

typedef _NicknameEdit = ({String partition, String nickname, int updatedAt});

/// 云服务核心仓库：安全存储会话凭据、统一请求通道（防跨源、
/// 限体积、401 自动刷新重试一次）以及云歌单 outbox 同步编排。
class CloudRepository extends ChangeNotifier {
  /// 绑定本地云存储 [store] 与密钥存储 [secrets]，可注入独立 [http]。
  CloudRepository(this.store, this.secrets, {Dio? http, bool? requireHttps})
    : _requireHttps = requireHttps ?? isIOS,
      http = http ?? isolatedDio() {
    ready = _load();
    // 初始化失败仍会通过 ready future 抛给消费者，这里只是防未处理异常。
    unawaited(
      ready.then((_) => _retryPendingNickname()).catchError((Object _) {}),
    );
  }
  final CloudStore store;
  final SecretStore secrets;
  final Dio http;
  final bool _requireHttps;
  late final Future<void> ready;
  Uri? base;
  Map<String, dynamic>? session;
  Map<String, dynamic>? account;
  int _generation = 0;
  final _calls = <ServiceCall>{};
  Future<void>? _refreshing;
  bool _disposed = false;
  Future<void> _secureWrites = Future.value();
  static const _nicknameBucket = 'account-nickname';
  Future<void> _nicknameWork = Future.value();
  _NicknameEdit? _pendingNickname;
  bool _syncing = false;

  /// 服务器实例的稳定 ID（由 base URL 派生），未配置时为 null。
  String? get serverId => base == null ? null : stableId(base.toString());

  /// 数据分区键：服务器 ID + 账号 ID，切换任一者即隔离全部云数据。
  String? get partition => account == null || serverId == null
      ? null
      : '$serverId:${account!['id']}';

  /// 是否已登录（会话与账号齐备）。
  bool get loggedIn => session != null && account != null;

  /// 当前配置代数；重新配置/登出会递增以作废在途操作。
  int get generation => _generation;

  /// 销毁后静默忽略通知，避免已卸载页面收到回调。
  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  /// 代数不符或已销毁时抛 CANCELLED，作废旧配置下的在途写入。
  void checkGeneration(int expected) {
    if (_disposed || expected != _generation) {
      throw const ServiceFailure('CANCELLED');
    }
  }

  /// 启动时从安全存储恢复服务器配置与按服务器分区的会话。
  Future<void> _load() async {
    final raw = await secrets.read('cloud-config');
    if (raw != null) base = _serverUri(raw);
    if (serverId != null) {
      final saved = await secrets.read('session:$serverId');
      if (saved != null) {
        final data = object(jsonDecode(saved));
        session = object(data['session']);
        account = object(data['account']);
      }
    }
    await _restorePendingNickname();
    if (!_disposed) notifyListeners();
  }

  /// 串行化全部密钥写入，防止并发写交叉导致安全存储状态错乱。
  Future<void> _writeSecret(String key, String? value) {
    final next = _secureWrites.then((_) => secrets.write(key, value));
    _secureWrites = next.catchError((Object _) {});
    return next;
  }

  /// 作废当前配置：递增代数、取消在途请求并丢弃排队中的刷新。
  void _invalidate() {
    _generation++;
    for (final call in _calls.toList()) {
      call.cancel();
    }
    _calls.clear();
    _refreshing = null;
  }

  /// 修改云服务器地址（空串清除）：拒绝误填 /api/v1 前缀，
  /// 先作废旧会话再异步回读新服务器下已保存的登录态。
  Future<void> configure(String value) async {
    await ready;
    final next = value.trim().isEmpty ? null : _serverUri(value);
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
    await _restorePendingNickname();
    if (_disposed || generation != _generation) return;
    notifyListeners();
    _retryPendingNickname();
  }

  /// 应用地址前探测 /health，确认是 NoraMusic 服务且 API 版本匹配。
  Future<Map<String, dynamic>> probe(String value, ServiceCall call) async {
    final uri = _serverUri(value);
    final data = object(
      await request('GET', ['health'], call, authenticated: false, target: uri),
    );
    if (data['service'] != 'noramusic' || data['apiVersion'] != 'v1') {
      throw const ServiceFailure('INCOMPATIBLE_SERVER');
    }
    return data;
  }

  Uri _serverUri(String value) {
    final uri = serviceBase(value, allowHttp: !_requireHttps);
    if (_requireHttps && uri.scheme != 'https') {
      throw const ServiceFailure('INVALID_SERVER_URL');
    }
    return uri;
  }

  /// 统一请求通道：流式收body并限 [maxBytes]；鉴权请求令牌临期自动
  /// 刷新，401 时刷新后仅重试一次。安全约束：Bearer 绝不发往非配置
  /// 源（rawTarget 只许匿名 https）、分区不符即作废、代数变化转
  /// CANCELLED；[onChunk] 供下载直接旁路落盘，不进内存。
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
    Duration? sendTimeout,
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
          rawTarget ??
              endpoint(uri!, ['api', apiVersion, ...path], query: query),
          data: body is FormData ? body.clone() : body,
          cancelToken: call.token,
          options: Options(
            method: method,
            responseType: ResponseType.stream,
            receiveTimeout: receiveTimeout,
            sendTimeout: sendTimeout,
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
        final totalBytes =
            int.tryParse(
              response.headers.value(Headers.contentLengthHeader) ?? '',
            ) ??
            -1;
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

  /// 对外暴露的会话刷新入口（一起听房间等复用同一单飞刷新）。
  Future<void> refreshSession() => _refresh();

  /// 单飞刷新：并发调用共享同一次 Future，完成后按身份清理槽位。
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

  /// 执行一次令牌刷新：请求新会话并按服务器分区写回安全存储；
  /// AUTH_EXPIRED 时清空本地登录态。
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

  /// 登录或注册（invite 非空时走注册）：作废旧配置、请求认证端点，
  /// 成功后按分区持久化会话；调用被取消时回滚已写入的密钥。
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
    await _restorePendingNickname();
    checkGeneration(generation);
    notifyListeners();
    _retryPendingNickname();
  }

  /// 登出：先本地作废并清除会话密钥，再尽力通知服务端；
  /// 返回服务端是否确认（204）。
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

  /// 返回当前数据分区键；未登录时抛 NEEDS_LOGIN。
  String requirePartition() {
    final value = partition;
    if (value == null) throw const ServiceFailure('NEEDS_LOGIN');
    return value;
  }

  /// 列出当前分区下的云歌单镜像。
  Future<List<Map<String, dynamic>>> playlists() async {
    await ready;
    return store.list('playlists:${requirePartition()}');
  }

  /// 列出全部本地歌单（与云分区无关，纯本地桶）。
  Future<List<Map<String, dynamic>>> localPlaylists() =>
      store.list('local-playlists');

  /// 校验并保存一条本地歌单（不入 outbox，不同步云端）。
  Future<void> saveLocalPlaylist(Map<String, dynamic> value) async {
    validatePlaylist(value);
    await store.put('local-playlists', value['id'] as String, value);
    notifyListeners();
  }

  /// 歌单结构校验：字段白名单、标题/描述长度、条目数量与 ID、
  /// 快照键一致性逐一检查，任一不符抛 INVALID_PLAYLIST。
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

  /// 保存/删除云歌单：事务内生成不可变 outbox 操作（create/update/
  /// delete），同步更新本地镜像；已有在途操作的实体拒绝写入。
  Future<void> savePlaylist(
    Map<String, dynamic> value, {
    bool delete = false,
  }) async {
    validatePlaylist(value);
    final p = requirePartition();
    final entity = value['id'] as String;
    await store.transaction(() async {
      // 每个实体只保留一条在途操作；需先重试或解决它才能再次编辑。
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
      if (delete) {
        await store.remove('playlists:$p', entity);
      } else {
        await store.put('playlists:$p', entity, value);
      }
    });
    notifyListeners();
  }

  /// 列出当前分区下待处理的同步冲突记录。
  Future<List<Map<String, dynamic>>> conflicts() =>
      store.list('conflicts:${requirePartition()}');

  /// 全量重建本地镜像：拉取服务端快照，校验远端歌单后在事务内清理
  /// 旧镜像、写入远端实体，并为被服务端删除的在途操作记录冲突。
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

  /// 增量同步循环：每批最多 50 条 outbox 操作（跳过冲突阻塞项）
  /// 连同游标提交服务端，按回执清理 outbox/冲突、回写远端变更并
  /// 推进游标，直到两侧均无满页积压。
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

  /// 解决一条冲突：keepLocal=true 时以服务端版本为基线重排新操作
  /// （服务端已删除则转为「另存为新歌单」的 create）；否则丢弃本地、
  /// 采用远端快照或删除本地镜像。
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

  /// 读取服务端 v2 同步摘要（习惯、事件等统计）。
  Future<Map<String, dynamic>> syncSummary(ServiceCall call) async =>
      object(await request('GET', ['sync', 'summary'], call, apiVersion: 'v2'));

  /// 提交 v2 同步批次（SyncNotifier 的 outbox/事件上传通道）。
  Future<Map<String, dynamic>> syncBatch(
    ServiceCall call,
    Map<String, dynamic> body, {
    String? expectedPartition,
  }) async => object(
    await request(
      'POST',
      ['sync', 'batch'],
      call,
      apiVersion: 'v2',
      expectedPartition: expectedPartition,
      body: body,
      maxBytes: 16 * 1024 * 1024,
    ),
  );

  /// 拉取 v2 全量快照（含习惯等扩展实体）。
  Future<Map<String, dynamic>> syncSnapshotV2(
    ServiceCall call, {
    String? expectedPartition,
  }) async => object(
    await request(
      'GET',
      ['sync', 'snapshot'],
      call,
      apiVersion: 'v2',
      expectedPartition: expectedPartition,
      maxBytes: 16 * 1024 * 1024,
    ),
  );

  /// 请求服务端删除全部云端播放习惯数据。
  Future<void> clearRemoteHabits(ServiceCall call) async {
    await request('DELETE', ['sync', 'habits'], call, apiVersion: 'v2');
  }

  /// 更新内存与安全存储中的账号快照（不改变会话令牌）。
  Future<void> _updateCachedAccount(
    Map<String, dynamic> nextAccount,
    int expectedGeneration,
  ) async {
    checkGeneration(expectedGeneration);
    final key = serverId == null ? null : 'session:$serverId';
    final current = account;
    final merged = {...nextAccount};
    // 头像和昵称各自按修改时间合并，晚到的账号响应可能只更新了其中一个字段。
    if (current != null && current['id'] == nextAccount['id']) {
      final currentAvatar = current['avatar'];
      if (_avatarUpdatedAt(currentAvatar) >
          _avatarUpdatedAt(nextAccount['avatar'])) {
        merged['avatar'] = currentAvatar;
      }
      if (_nicknameUpdatedAt(current) > _nicknameUpdatedAt(nextAccount)) {
        merged['nickname'] = current['nickname'];
        merged['nicknameUpdatedAt'] = current['nicknameUpdatedAt'];
      }
    }
    account = merged;
    if (key != null && session != null) {
      await _writeSecret(
        key,
        jsonEncode({'account': account, 'session': session}),
      );
    }
    if (expectedGeneration == _generation) {
      notifyListeners();
    }
  }

  static int _avatarUpdatedAt(Object? avatar) => switch (avatar) {
    {'updatedAt': final int time} => time,
    _ => 0,
  };

  static int _nicknameUpdatedAt(Map<String, dynamic>? snapshot) =>
      switch (snapshot?['nicknameUpdatedAt']) {
        final int updatedAt => updatedAt,
        _ => 0,
      };

  /// 昵称最大长度（按 Unicode 字符数计数）。
  static const int maxNicknameLength = 24;

  static final RegExp _controlChars = RegExp(r'[\x00-\x1F\x7F]');

  /// 从账号快照解析用于展示的昵称：优先服务端 nickname，缺失或为空时回退邮箱前缀。
  static String resolveAccountDisplayName(
    Map<String, dynamic>? account, {
    String fallback = '',
  }) {
    if (account == null) return fallback;
    final rawNickname = account['nickname'];
    if (rawNickname is String) {
      final trimmed = rawNickname.trim();
      if (trimmed.isNotEmpty) return trimmed;
    }
    final rawEmail = account['email'];
    if (rawEmail is String) {
      final prefix = rawEmail.split('@').first.trim();
      if (prefix.isNotEmpty) return prefix;
    }
    return fallback;
  }

  /// 校验昵称合法性；不合法时返回可直接展示的中文错误文案，合法返回 null。
  static String? validateNicknameInput(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '请输入昵称';
    if (_controlChars.hasMatch(trimmed)) return '昵称不能包含换行或控制字符';
    if (trimmed.runes.length > maxNicknameLength) {
      return '昵称最多 $maxNicknameLength 个字符';
    }
    return null;
  }

  _NicknameEdit? get _pendingNicknameForPartition {
    final edit = _pendingNickname;
    return loggedIn && edit?.partition == partition ? edit : null;
  }

  /// 当前账号中比云端更新、尚待同步的本机昵称。
  String? get pendingNickname {
    final edit = _pendingNicknameForPartition;
    return edit != null && edit.updatedAt > _nicknameUpdatedAt(account)
        ? edit.nickname
        : null;
  }

  /// 当前账号展示最近的昵称，未设置时回退邮箱前缀。
  String get displayName =>
      loggedIn ? (pendingNickname ?? resolveAccountDisplayName(account)) : '';

  /// 拉取最新账号信息（含云端头像与昵称），用于多设备同步刷新。
  Future<Map<String, dynamic>> fetchAccount(ServiceCall call) async {
    await call.wait(ready);
    final p = requirePartition();
    final generation = _generation;
    final data = object(
      await request('GET', ['account'], call, expectedPartition: p),
    );
    await _updateCachedAccount(data, generation);
    return data;
  }

  /// 保存昵称及修改时间，再同步到云端。相同的待同步昵称沿用原时间重试。
  Future<Map<String, dynamic>> updateNickname(
    String nickname,
    ServiceCall call,
  ) async {
    final trimmed = nickname.trim();
    if (validateNicknameInput(trimmed) != null) {
      throw const ServiceFailure('INVALID_NICKNAME');
    }
    await call.wait(ready);
    final p = requirePartition();
    final generation = _generation;
    final submittedPending = _pendingNicknameForPartition;
    final updatedAt = math.max(
      DateTime.now().millisecondsSinceEpoch,
      _nicknameUpdatedAt(account) + 1,
    );
    return call.wait(
      _queueNicknameWork(() async {
        call.check();
        _checkNicknameAccount(generation, p);
        final pending = _pendingNicknameForPartition;
        if (submittedPending?.nickname == trimmed &&
            submittedPending != pending) {
          return account!;
        }
        if (pending != null && pending.nickname == trimmed) {
          return _syncNickname(pending, call, generation, refreshRemote: true);
        }
        if (account?['nickname'] == trimmed && pendingNickname == null) {
          if (pending != null) await _clearPendingNickname(pending, generation);
          return account!;
        }
        final edit = (partition: p, nickname: trimmed, updatedAt: updatedAt);
        await store.put(_nicknameBucket, p, {
          'nickname': edit.nickname,
          'updatedAt': edit.updatedAt,
        });
        _checkNicknameAccount(generation, p);
        _pendingNickname = edit;
        notifyListeners();
        return _syncNickname(edit, call, generation, refreshRemote: false);
      }),
    );
  }

  Future<T> _queueNicknameWork<T>(Future<T> Function() action) {
    final work = _nicknameWork.then((_) => action());
    _nicknameWork = work.then<void>((_) {}, onError: (Object _) {});
    return work;
  }

  void _checkNicknameAccount(int generation, String expectedPartition) {
    checkGeneration(generation);
    if (!loggedIn || partition != expectedPartition) {
      throw const ServiceFailure('CANCELLED');
    }
  }

  Future<void> _restorePendingNickname() async {
    final p = partition;
    if (!loggedIn || p == null) return;
    final generation = _generation;
    try {
      await _queueNicknameWork(() async {
        _checkNicknameAccount(generation, p);
        final record = await store.get(_nicknameBucket, p);
        _checkNicknameAccount(generation, p);
        _pendingNickname = switch (record) {
          {'nickname': final String nickname, 'updatedAt': final int updatedAt}
              when updatedAt > 0 && validateNicknameInput(nickname) == null =>
            (partition: p, nickname: nickname, updatedAt: updatedAt),
          _ => null,
        };
      });
    } catch (_) {
      // 本地队列不可用时仍可恢复已登录的账号资料。
    }
  }

  void _retryPendingNickname() {
    final edit = _pendingNicknameForPartition;
    if (edit == null || _disposed) return;
    final generation = _generation;
    final call = ServiceCall();
    unawaited(
      _queueNicknameWork(() async {
        if (_pendingNicknameForPartition != edit) return;
        await _syncNickname(edit, call, generation, refreshRemote: true);
      }).catchError((Object _) {}).whenComplete(call.finish),
    );
  }

  Future<Map<String, dynamic>> _syncNickname(
    _NicknameEdit edit,
    ServiceCall call,
    int generation, {
    required bool refreshRemote,
  }) async {
    _checkNicknameAccount(generation, edit.partition);
    call.check();
    if (refreshRemote) await fetchAccount(call);
    _checkNicknameAccount(generation, edit.partition);
    if (edit.updatedAt > _nicknameUpdatedAt(account)) {
      try {
        final data = object(
          await request(
            'PUT',
            ['account', 'nickname'],
            call,
            expectedPartition: edit.partition,
            headers: {'X-Nora-Nickname-Updated-At': '${edit.updatedAt}'},
            body: {'nickname': edit.nickname},
          ),
        );
        _checkNicknameAccount(generation, edit.partition);
        final confirmed = data['account'] is Map
            ? object(data['account'])
            : data;
        if (confirmed['id'] != account?['id'] ||
            confirmed['nickname'] is! String) {
          throw const ServiceFailure('INVALID_RESPONSE');
        }
        await _updateCachedAccount(confirmed, generation);
      } on ServiceFailure catch (error) {
        if (error.code == 'INVALID_NICKNAME_UPDATED_AT') {
          await _clearPendingNickname(edit, generation);
        }
        rethrow;
      }
    }
    await _clearPendingNickname(edit, generation);
    return account!;
  }

  Future<void> _clearPendingNickname(_NicknameEdit edit, int generation) async {
    _checkNicknameAccount(generation, edit.partition);
    await store.remove(_nicknameBucket, edit.partition);
    _checkNicknameAccount(generation, edit.partition);
    _pendingNickname = null;
    notifyListeners();
  }

  /// 同步内置头像预设到云端，携带修改时的 Unix 毫秒时间戳。
  Future<Map<String, dynamic>> updateAvatarPreset(
    String presetId,
    ServiceCall call, {
    int updatedAt = 0,
  }) async {
    await call.wait(ready);
    final p = requirePartition();
    final generation = _generation;
    final data = object(
      await request(
        'PUT',
        ['account', 'avatar'],
        call,
        expectedPartition: p,
        headers: _avatarUpdateHeaders(updatedAt),
        body: {'kind': 'preset', 'presetId': presetId},
      ),
    );
    if (data['account'] is Map) {
      await _updateCachedAccount(object(data['account']), generation);
    }
    return data['avatar'] is Map ? object(data['avatar']) : data;
  }

  /// 将裁剪图和原图作为一次头像更新。离线队列中的旧版头像仍可单独上传。
  Future<Map<String, dynamic>> uploadCustomAvatar(
    Uint8List bytes,
    ServiceCall call, {
    Uint8List? originalBytes,
    int updatedAt = 0,
  }) async {
    await call.wait(ready);
    final p = requirePartition();
    final generation = _generation;
    final form = FormData.fromMap({
      'file': MultipartFile.fromBytes(bytes, filename: 'avatar.png'),
      if (originalBytes != null)
        'original': MultipartFile.fromBytes(
          originalBytes,
          filename: 'original',
        ),
    });
    final data = object(
      await request(
        'PUT',
        ['account', 'avatar', if (originalBytes != null) 'images'],
        call,
        expectedPartition: p,
        headers: _avatarUpdateHeaders(updatedAt),
        body: form,
        sendTimeout: originalBytes == null ? null : const Duration(minutes: 2),
      ),
    );
    if (data['account'] is Map) {
      await _updateCachedAccount(object(data['account']), generation);
    }
    return data['avatar'] is Map ? object(data['avatar']) : data;
  }

  static Map<String, String>? _avatarUpdateHeaders(int updatedAt) =>
      updatedAt > 0 ? {'X-Nora-Avatar-Updated-At': '$updatedAt'} : null;

  /// 下载当前登录账号在云端保存的裁剪图或原图。
  Future<Uint8List> downloadCustomAvatar(
    ServiceCall call, {
    bool original = false,
  }) async {
    await call.wait(ready);
    final p = requirePartition();
    final bytes = BytesBuilder(copy: false);
    await request(
      'GET',
      ['account', 'avatar', if (original) 'original'],
      call,
      expectedPartition: p,
      responseType: ResponseType.bytes,
      onChunk: bytes.add,
      maxBytes: (original ? 16 : 4) * 1024 * 1024,
    );
    if (bytes.isEmpty) throw const ServiceFailure('INVALID_RESPONSE');
    return bytes.takeBytes();
  }

  /// 释放资源：作废旧在途请求、强制关闭 HTTP 客户端并关闭云存储。
  @override
  void dispose() {
    _disposed = true;
    _invalidate();
    http.close(force: true);
    unawaited(store.close());
    super.dispose();
  }
}
