import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import 'package:noramusic/core/services/service_support.dart';
import 'package:noramusic/data/cloud/cloud_repository.dart';
import 'package:noramusic/data/cloud/cloud_store.dart';
import 'package:noramusic/data/cloud/sync_entities.dart';
import 'package:noramusic/data/cloud/sync_queue.dart';
import 'package:noramusic/features/library/application/library_persistence.dart';
import 'package:noramusic/features/library/application/listening_history.dart';
import 'package:noramusic/features/library/presentation/library_page.dart';
import 'package:noramusic/features/player/application/playback_session_backup.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';
import 'package:noramusic/features/together/application/room_hub.dart';
import 'package:noramusic/features/together/application/room_hub_providers.dart';

/// 云同步的整体状态，用于在设置页展示当前所处阶段。
enum SyncStatus { disconnected, waitingLogin, waitingNetwork, syncing, synced, failed }

/// 云同步设置与运行态快照，作为 [SyncNotifier] 的 state。
class SyncSettings {
  /// 汇总开关、状态、待处理数量与最近一次同步结果。
  const SyncSettings({required this.enabled, required this.status, required this.pendingOperations, required this.pendingEvents, required this.lastSyncedAt, this.lastErrorCode, this.isBusy = false});
  final bool enabled;
  final SyncStatus status;
  final int pendingOperations;
  final int pendingEvents;
  final DateTime? lastSyncedAt;
  final String? lastErrorCode;
  final bool isBusy;
}

/// 上传前递归剔除敏感键（本地路径、可播放 URL、脚本与各类令牌），
/// 防止隐私数据随同步 payload 离开设备。
class SyncPayloadSanitizer {
  static const forbidden = {'localPath','playableUrl','headers','providerPayload','scriptCode','token','password','refreshToken','accessToken'};
  /// 递归清理 Map/List 中命中禁用键的节点。
  static dynamic clean(dynamic value) {
    if (value is Map) {
      final out = <String, dynamic>{};
      for (final entry in value.entries) {
        final key = entry.key.toString();
        if (forbidden.contains(key)) continue;
        out[key] = clean(entry.value);
      }
      return out;
    }
    if (value is List) return value.map(clean).toList();
    return value;
  }
  /// 清理并回型化为强类型 Map，供同步请求直接使用。
  static Map<String, dynamic> object(Map<String, dynamic> value) => Map<String, dynamic>.from(clean(value) as Map);
}

/// 云同步设置页的全局状态入口。
final syncNotifierProvider = NotifierProvider<SyncNotifier, SyncSettings>(() {
  return SyncNotifier();
});

/// 维护同步开关与待同步数量，驱动 outbox 分批上传与游标推进。
class SyncNotifier extends Notifier<SyncSettings> {
  late final CloudRepository cloud;
  late final CloudStore store;
  late final CloudSyncQueue queue;
  String? _lastPartition;
  Future<void>? _running;

  /// 初始化：接线云仓库监听、加载设备 ID，登录后自动跑一轮同步。
  @override
  SyncSettings build() {
    cloud = ref.read(cloudRepositoryProvider);
    store = cloud.store;
    queue = ref.read(cloudSyncQueueProvider);
    cloud.addListener(_onCloudChanged);
    queue.addListener(_onQueueChanged);
    final timer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (cloud.loggedIn && state.enabled && !state.isBusy) {
        unawaited(synchronize().catchError((Object _) {}));
      }
    });
    ref.onDispose(() {
      timer.cancel();
      _disposed = true;
      cloud.removeListener(_onCloudChanged);
      queue.removeListener(_onQueueChanged);
    });
    unawaited(_load().catchError((Object _) {}));
    return const SyncSettings(
      enabled: true,
      status: SyncStatus.waitingNetwork,
      pendingOperations: 0,
      pendingEvents: 0,
      lastSyncedAt: null,
    );
  }
  bool _disposed = false;
  String? _deviceId;
  String get _partition => cloud.partition ?? '';

  /// 云登录状态变化时刷新展示数据。
  void _onCloudChanged() {
    if (_disposed) return;
    // 旧云歌单每次结束都会通知；只有身份变化才触发新任务，避免同步循环。
    if (_lastPartition == cloud.partition) return;
    _lastPartition = cloud.partition;
    unawaited(
      ref.read(listeningHistoryProvider.notifier).restoreRemotePartition(cloud.partition).then((_) => refresh()).then((_) {
        if (cloud.loggedIn && state.enabled && !state.isBusy) {
          return synchronize();
        }
      }).catchError((Object _) {}),
    );
  }

  void _onQueueChanged() {
    if (_disposed || state.isBusy) return;
    unawaited(synchronize().catchError((Object _) {}));
  }

  /// 加载开关与稳定设备 ID（首次生成后持久化），并触发首轮同步。
  Future<void> _load() async {
    await cloud.ready;
    final enabled = await store.syncEnabled();
    _deviceId = await queue.deviceId();
    if (_disposed) return;
    _lastPartition = cloud.partition;
    await ref.read(listeningHistoryProvider.notifier).restoreRemotePartition(cloud.partition);
    await refresh();
    if (enabled && cloud.loggedIn) await synchronize();
  }

  /// 从存储重读开关、积压数量与最近同步时间，重建状态快照。
  Future<void> refresh() async {
    final enabled = await store.syncEnabled();
    final ops = await store.pendingOperationCount(partition: _partition);
    final events = await store.pendingEventCount(partition: _partition);
    final meta = await store.get('sync-meta', 'default');
    if (_disposed) return;
    state = SyncSettings(
      enabled: enabled,
      status: _status(enabled),
      pendingOperations: ops,
      pendingEvents: events,
      lastSyncedAt: DateTime.tryParse(meta?['lastSyncedAt'] as String? ?? ''),
      lastErrorCode: state.lastErrorCode,
      isBusy: state.isBusy,
    );
  }

  /// 按「开关→是否配置→是否登录→是否失败」优先级推导展示状态。
  SyncStatus _status(bool enabled) =>
      !enabled
          ? SyncStatus.synced
          : cloud.base == null
              ? SyncStatus.disconnected
              : !cloud.loggedIn
                  ? SyncStatus.waitingLogin
                  : state.status == SyncStatus.failed
                      ? SyncStatus.failed
                      : SyncStatus.synced;

  /// 切换同步开关；开启后立即尝试一轮同步。
  Future<void> setEnabled(bool enabled) async {
    await store.setSyncEnabled(enabled);
    await refresh();
    if (enabled) await synchronize();
  }

  /// 「停止同步但保留本地数据」入口：仅关闭开关，不删除任何内容。
  Future<void> stopAndKeepLocal() => setEnabled(false);

  /// 核心同步循环：分批取 outbox 与事件，脱敏后调 syncBatch 上传，
  /// 按服务端回执清理已确认项、记录冲突并推进游标；积压未满页即结束。
  Future<void> synchronize() {
    final running = _running;
    if (running != null) return running;
    final work = _synchronize();
    _running = work;
    unawaited(work.whenComplete(() {
      if (identical(_running, work)) _running = null;
    }).catchError((Object _) {}));
    return work;
  }

  Future<void> _synchronize() async {
    if (state.isBusy || !await store.syncEnabled()) return;
    if (_disposed) return;
    // 收藏歌单等本地写入会先广播变更再等待底层事务；先收尾本地写入，
    // 避免远端快照回灌覆盖仍在保存中的新歌单。
    await ref.read(libraryPersistenceProvider).flush();
    await queue.flush();
    if (cloud.base == null || !cloud.loggedIn) {
      await refresh();
      return;
    }
    state = SyncSettings(
      enabled: state.enabled,
      status: SyncStatus.syncing,
      pendingOperations: state.pendingOperations,
      pendingEvents: state.pendingEvents,
      lastSyncedAt: state.lastSyncedAt,
      isBusy: true,
    );
    final call = ServiceCall(timeout: const Duration(seconds: 30));
    try {
      _deviceId ??= await queue.deviceId();
      // 先拉取远端快照：新设备可立即得到另一台设备的数据；本地没有
      // 待上传操作时也必须执行这一分支。
      final remote = await _pullRemote(call, apply: false);
      await _queueMissingLocalSnapshots(remote);
      while (true) {
        final operations = await store.pendingOperations(partition: _partition);
        final events = await store.pendingEvents(partition: _partition);
        if (operations.isEmpty && events.isEmpty) break;
        final body = {
          'deviceId': _deviceId,
          'cursor': await store.cursor(),
          'clientSchemaVersion': 1,
          'operations': operations
              .map((row) => {
                    'operationId': row['operation_id'],
                    'entityType': row['entity_type'],
                    'entityId': row['entity_id'],
                    'operation': row['operation'],
                    'payload': SyncPayloadSanitizer.object(
                        jsonDecode(row['payload'] as String)
                            as Map<String, dynamic>)
                  })
              .toList(),
          'events': events
              .map((row) => {
                    'eventId': row['event_id'],
                    'eventType': row['event_type'],
                    'trackKey': row['track_key'],
                    'trackSnapshot': SyncPayloadSanitizer.object(
                        jsonDecode(row['track_snapshot'] as String)
                            as Map<String, dynamic>),
                    'occurredAt': row['occurred_at'],
                    'durationMs': row['duration_ms'],
                    'completionRatio': row['completion_ratio'],
                    'sourcePlatform': row['source_platform'],
                    'deviceId': row['device_id']
                  })
              .toList(),
        };
        final result = await cloud.syncBatch(
          call,
          body,
          expectedPartition: _partition,
        );
        await store.markOperationsAcked(
            (result['ackedOperationIds'] as List? ?? const []).cast<String>());
        await store.markEventsUploaded(
            (result['ackedEventIds'] as List? ?? const []).cast<String>());
        for (final conflict in (result['conflicts'] as List? ?? const [])) {
          final c = Map<String, dynamic>.from(conflict as Map);
          await store.recordConflict(
              c['operationId'] as String, c['entityId'] as String, c);
        }
        await store.setCursor(
            (result['nextCursor'] as num?)?.toInt() ?? await store.cursor());
        if (operations.length < 100 && events.length < 500) break;
      }
      // 上传完成后再拉一次，处理本轮写入的最终版本以及并行设备的新数据。
      await _pullRemote(call);
      // 兼容旧版云歌单接口：云歌单仍使用 v1 的 outbox/mirror，账号登录
      // 后也必须由常驻同步器自动追平，不能要求用户打开云歌单页面。
      try {
        await cloud.synchronize(call);
      } on ServiceFailure catch (error) {
        if (error.code == 'CANCELLED') rethrow;
      }
      await ref.read(playbackSessionBackupProvider).synchronize();
      final now = DateTime.now().toUtc();
      await store.put('sync-meta', 'default',
          {'deviceId': _deviceId, 'lastSyncedAt': now.toIso8601String()});
      state = SyncSettings(
        enabled: true,
        status: SyncStatus.synced,
        pendingOperations: await store.pendingOperationCount(partition: _partition),
        pendingEvents: await store.pendingEventCount(partition: _partition),
        lastSyncedAt: now,
      );
    } on ServiceFailure catch (error) {
      if (_disposed) return;
      state = SyncSettings(
        enabled: state.enabled,
        status: error.code == 'CLOUD_NOT_CONFIGURED'
            ? SyncStatus.disconnected
            : error.code == 'NEEDS_LOGIN'
                ? SyncStatus.waitingLogin
                : error.code == 'SERVICE_UNAVAILABLE'
                    ? SyncStatus.waitingNetwork
                    : SyncStatus.failed,
        pendingOperations: await store.pendingOperationCount(partition: _partition),
        pendingEvents: await store.pendingEventCount(partition: _partition),
        lastSyncedAt: state.lastSyncedAt,
        lastErrorCode: error.code,
      );
    } catch (_) {
      if (_disposed) return;
      state = SyncSettings(
        enabled: state.enabled,
        status: SyncStatus.waitingNetwork,
        pendingOperations: await store.pendingOperationCount(partition: _partition),
        pendingEvents: await store.pendingEventCount(partition: _partition),
        lastSyncedAt: state.lastSyncedAt,
        lastErrorCode: 'NETWORK_ERROR',
      );
    } finally {
      call.finish();
      if (!_disposed) {
        state = SyncSettings(
          enabled: state.enabled,
          status: state.status,
          pendingOperations: await store.pendingOperationCount(partition: _partition),
          pendingEvents: await store.pendingEventCount(partition: _partition),
          lastSyncedAt: state.lastSyncedAt,
          lastErrorCode: state.lastErrorCode,
        );
      }
    }
  }

  Future<Set<String>> _pullRemote(ServiceCall call, {bool apply = true}) async {
    final partition = _partition;
    final generation = cloud.generation;
    void check() {
      call.check();
      cloud.checkGeneration(generation);
      if (_disposed || cloud.partition != partition) {
        throw const ServiceFailure('CANCELLED');
      }
    }
    final snapshot = await cloud.syncSnapshotV2(
      call,
      expectedPartition: _partition,
    );
    final entities = (snapshot['entities'] as List? ?? const [])
        .whereType<Map>()
        .map((value) => Map<String, dynamic>.from(value))
        .toList();
    final tombstones = (snapshot['tombstones'] as List? ?? const [])
        .whereType<Map>()
        .map((value) => Map<String, dynamic>.from(value))
        .toList();
    check();
    await queue.flush();
    final pending = await store.pendingOperations(partition: partition, limit: 2147483647);
    final pendingKeys = pending
        .map((row) => '${row['entity_type']}:${row['entity_id']}')
        .toSet();
    final known = <String>{};
    final remoteEntities = <SyncEntity>[];
    for (final entity in entities) {
      final type = entity['entityType'];
      final id = entity['entityId'];
      final payload = entity['payload'];
      if (type is! String || id is! String || payload is! Map) continue;
      final key = '$type:$id';
      known.add(key);
      if (pendingKeys.contains(key)) continue;
      try {
        remoteEntities.add(SyncEntity(type, id, Map<String, dynamic>.from(payload)));
      } catch (_) {
        // 远端单个实体损坏时保留本地数据，并继续同步其它实体。
      }
    }
    for (final tombstone in tombstones) {
      final type = tombstone['entityType'];
      final id = tombstone['entityId'];
      if (type is String && id is String) {
        known.add('$type:$id');
        if (!pendingKeys.contains('$type:$id')) {
          remoteEntities.add(SyncEntity(type, id, {'deleted': true}));
        }
      }
    }
    if (!apply) return known;
    // 本机在同步途中产生的新修改覆盖远端同 ID 镜像，其余远端实体照常合并。
    final overlay = <String, SyncEntity>{
      for (final entity in remoteEntities) entity.key: entity,
    };
    for (final row in pending) {
      final entity = SyncEntity(
        row['entity_type'] as String,
        row['entity_id'] as String,
        row['operation'] == 'delete' ? {'deleted': true} :
            Map<String, dynamic>.from(jsonDecode(row['payload'] as String) as Map),
      );
      overlay[entity.key] = entity;
    }
    remoteEntities
      ..clear()
      ..addAll(overlay.values);
    final playerEntities = remoteEntities.where((entity) =>
        entity.type == 'favorite' || entity.type == 'recent' || entity.type.startsWith('player.')).toList();
    if (playerEntities.isNotEmpty) {
      final local = ref.read(libraryPersistenceProvider).read('player-library') ?? {};
      await ref.read(playerProvider.notifier).applyRemoteLibrary(
        syncedPlayerDocument(playerEntities, local),
        check: check,
      );
    }
    for (final entity in remoteEntities.where((entity) => entity.type == 'library.player')) {
      await ref.read(playerProvider.notifier).applyRemoteLibrary(
        entity.payload,
        check: check,
      );
    }
    final playlistEntities = remoteEntities.where((entity) => entity.type == 'library-playlist').toList();
    if (playlistEntities.isNotEmpty || tombstones.any((item) => item['entityType'] == 'library-playlist')) {
      await ref.read(libraryProvider.notifier).applyRemoteDocument({
        'version': 1,
        'playlists': [
          for (final entity in playlistEntities)
            if (entity.payload['deleted'] != true) entity.payload,
        ],
      }, check: check);
    }
    for (final entity in remoteEntities.where((entity) => entity.type == 'library.document')) {
      await ref.read(libraryProvider.notifier).applyRemoteDocument(
        entity.payload,
        check: check,
      );
    }
    final roomEntities = remoteEntities.where((entity) => entity.type == 'room-recent').toList();
    if (roomEntities.isNotEmpty || tombstones.any((item) => item['entityType'] == 'room-recent')) {
      await ref.read(roomHubProvider.notifier).applyRemoteRecents({
        'refs': [
          for (final entity in roomEntities)
            if (entity.payload['deleted'] != true) entity.payload,
        ],
      }, check: check);
    }
    for (final entity in remoteEntities.where((entity) => entity.type == 'together.recents')) {
      await ref.read(roomHubProvider.notifier).applyRemoteRecents(
        entity.payload,
        check: check,
      );
    }
    final listeningEntities = remoteEntities
        .where((entity) => entity.type == 'listening')
        .toList();
    final hasListeningTombstone = tombstones.any(
      (item) => item['entityType'] == 'listening',
    );
    final hasPendingListening = pending.any(
      (row) => row['entity_type'] == 'listening',
    );
    if (_deviceId != null &&
        (listeningEntities.isNotEmpty ||
            hasListeningTombstone ||
            hasPendingListening)) {
      final entries = <Map<String, dynamic>>[
        for (final entity in listeningEntities)
          if (entity.payload['deleted'] != true)
            {
              'track': entity.payload['track'],
              'deviceId': entity.payload['deviceId'],
              'day': entity.payload['day'],
              'milliseconds': entity.payload['milliseconds'],
              'plays': entity.payload['plays'],
              'lastPlayed': entity.payload['lastPlayed'],
            },
      ];
      await ref.read(listeningHistoryProvider.notifier).applyRemoteEntries(
        entries,
        localDeviceId: _deviceId!,
        partition: partition,
        check: check,
      );
    }
    return known;
  }

  Future<void> _queueMissingLocalSnapshots(Set<String> remote) async {
    final pending = await store.pendingOperations(partition: _partition);
    final pendingKeys = pending
        .map((row) => '${row['entity_type']}:${row['entity_id']}')
        .toSet();
    final persistence = ref.read(libraryPersistenceProvider);
    final player = ref.read(playerProvider);
    final playerPayload = persistence.read('player-library') ?? {
      'favorites': player.favorites.toList(),
      'tracks': player.favoriteCatalogTracks.values
          .map(storeLibraryTrack)
          .toList(),
      'artists': player.followedArtists.toList(),
      'collections': player.savedCollections.toList(),
      'playlists': player.createdPlaylists,
      'recent': player.recentTracks.map(storeLibraryTrack).toList(),
    };
    for (final entity in projectSyncEntities('player-library', playerPayload).values) {
      await _queueIfMissing(remote, pendingKeys, entity: entity);
    }

    final document = persistence.load();
    final documentPayload = {
      'version': 1,
      'playlists': document.playlists.map((playlist) => playlist.toJson()).toList(),
    };
    for (final entity in projectSyncEntities('state', documentPayload).values) {
      await _queueIfMissing(remote, pendingKeys, entity: entity);
    }

    final refs = await ref.read(roomHubStoreProvider).loadRecents();
    for (final entity in projectSyncEntities('together-recents', {
      'refs': refs.map((item) => item.toJson()).toList(),
    }).values) {
      await _queueIfMissing(remote, pendingKeys, entity: entity);
    }
    final listening = persistence.read('listening-history');
    if (listening != null && _deviceId != null) {
      for (final entity in projectSyncEntities(
        'listening-history',
        listening,
        deviceId: _deviceId,
      ).values) {
        await _queueIfMissing(remote, pendingKeys, entity: entity);
      }
    }
  }

  Future<void> _queueIfMissing(
    Set<String> remote,
    Set<String> pending,
    {required SyncEntity entity,
  }) async {
    final key = '${entity.type}:${entity.id}';
    if (remote.contains(key) || pending.contains(key)) return;
    await store.enqueueOperation(
      operationId: const Uuid().v4(),
      entityType: entity.type,
      entityId: entity.id,
      operation: 'upsert',
      payload: entity.payload,
      partition: _partition,
    );
  }

  /// 请求云端清除播放习惯数据（不涉及本地 outbox）。
  Future<void> clearRemoteHabits() async {
    final call = ServiceCall();
    try {
      await cloud.clearRemoteHabits(call);
    } finally {
      call.finish();
    }
  }
}
