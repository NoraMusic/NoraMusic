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
  static const _uploadInterval = Duration(seconds: 30);
  static const _minPollInterval = Duration(minutes: 1);
  static const _maxPollInterval = Duration(minutes: 5);

  late final CloudRepository cloud;
  late final CloudStore store;
  late final CloudSyncQueue queue;
  String? _lastPartition;
  Future<void>? _running;
  bool _pullingSnapshot = false;
  Duration _pollInterval = _minPollInterval;
  DateTime? _nextRemotePoll;

  /// 初始化：接线云仓库监听、加载设备 ID，登录后自动跑一轮同步。
  @override
  SyncSettings build() {
    cloud = ref.read(cloudRepositoryProvider);
    store = cloud.store;
    queue = ref.read(cloudSyncQueueProvider);
    cloud.addListener(_onCloudChanged);
    queue.addListener(_attemptAutomaticSync);
    final timer = Timer.periodic(_uploadInterval, (_) => _attemptAutomaticSync());
    ref.onDispose(() {
      timer.cancel();
      _disposed = true;
      cloud.removeListener(_onCloudChanged);
      queue.removeListener(_attemptAutomaticSync);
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
  bool get _canSync => !_disposed && cloud.loggedIn && state.enabled;
  bool get _pollDue => _nextRemotePoll?.isAfter(DateTime.now()) != true;

  /// 云登录状态变化时刷新展示数据。
  void _onCloudChanged() {
    if (_disposed) return;
    // 旧云歌单每次结束都会通知；只有身份变化才触发新任务，避免同步循环。
    if (_lastPartition == cloud.partition) return;
    _lastPartition = cloud.partition;
    _nextRemotePoll = null;
    _pollInterval = _minPollInterval;
    unawaited(_switchPartition(cloud.generation).catchError((Object _) {}));
  }

  Future<void> _switchPartition(int generation) async {
    await ref
        .read(listeningHistoryProvider.notifier)
        .restoreRemotePartition(cloud.partition);
    await _running;
    if (_disposed || generation != cloud.generation) return;
    await refresh();
    if (_canSync && generation == cloud.generation) await synchronize();
  }

  void _attemptAutomaticSync() {
    if (!_canSync || _running != null) return;
    unawaited(_startSync(pullSnapshot: _pollDue).catchError((Object _) {}));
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
    final partition = _partition;
    final generation = cloud.generation;
    final enabled = await store.syncEnabled();
    final ops = await store.pendingOperationCount(partition: partition);
    final events = await store.pendingEventCount(partition: partition);
    final meta = await store.get('sync-meta', 'default');
    if (_disposed || generation != cloud.generation) return;
    state = SyncSettings(
      enabled: enabled,
      status: _status(enabled),
      pendingOperations: ops,
      pendingEvents: events,
      lastSyncedAt: DateTime.tryParse(meta?['lastSyncedAt'] as String? ?? ''),
      lastErrorCode: state.lastErrorCode,
      isBusy: _running != null && state.isBusy,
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
  Future<void> synchronize() => _startSync(pullSnapshot: true);

  Future<void> _startSync({required bool pullSnapshot}) {
    final running = _running;
    if (running != null) {
      return pullSnapshot && !_pullingSnapshot
          ? running.then((_) => synchronize())
          : running;
    }
    _pullingSnapshot = pullSnapshot;
    final work = _synchronize(pullSnapshot: pullSnapshot);
    _running = work;
    unawaited(work.whenComplete(() {
      if (identical(_running, work)) _running = null;
    }).catchError((Object _) {}));
    return work;
  }

  Future<void> _synchronize({required bool pullSnapshot}) async {
    final generation = cloud.generation;
    final partition = cloud.partition;
    bool isCurrent() =>
        !_disposed &&
        generation == cloud.generation &&
        partition == cloud.partition;
    if (_disposed || !await store.syncEnabled() || !isCurrent()) return;
    // 收藏歌单等本地写入会先广播变更再等待底层事务；先收尾本地写入，
    // 避免远端快照回灌覆盖仍在保存中的新歌单。
    await ref.read(libraryPersistenceProvider).flush();
    await queue.flush();
    if (!isCurrent()) return;
    if (partition == null || cloud.base == null || !cloud.loggedIn) {
      await refresh();
      return;
    }
    if (!pullSnapshot && !await store.hasPendingSync(partition: partition)) {
      return;
    }
    if (!isCurrent()) return;
    state = SyncSettings(
      enabled: state.enabled,
      status: SyncStatus.syncing,
      pendingOperations: state.pendingOperations,
      pendingEvents: state.pendingEvents,
      lastSyncedAt: state.lastSyncedAt,
      isBusy: true,
    );
    final call = ServiceCall(timeout: const Duration(seconds: 30));
    void check() {
      call.check();
      if (!isCurrent()) throw const ServiceFailure('CANCELLED');
    }

    var uploaded = false;
    var status = SyncStatus.synced;
    var lastSyncedAt = state.lastSyncedAt;
    String? lastErrorCode;
    try {
      _deviceId ??= await queue.deviceId();
      check();
      if (pullSnapshot) await _pullRemote(call, partition, check);
      while (true) {
        final operations = await store.pendingOperations(partition: partition);
        final events = await store.pendingEvents(partition: partition);
        check();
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
        check();
        final result = await cloud.syncBatch(
          call,
          body,
          expectedPartition: partition,
        );
        check();
        uploaded = true;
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
      check();
      if (pullSnapshot) {
        // 旧云歌单仍使用 v1 的增量接口，随远端轮询追平。
        try {
          await cloud.synchronize(call);
        } on ServiceFailure catch (error) {
          if (error.code == 'CANCELLED') rethrow;
        }
        check();
        await ref.read(playbackSessionBackupProvider).synchronize();
      }
      check();
      lastSyncedAt = DateTime.now().toUtc();
      await store.put('sync-meta', 'default', {
        'deviceId': _deviceId,
        'lastSyncedAt': lastSyncedAt.toIso8601String(),
      });
    } on ServiceFailure catch (error) {
      status = switch (error.code) {
        'CLOUD_NOT_CONFIGURED' => SyncStatus.disconnected,
        'NEEDS_LOGIN' => SyncStatus.waitingLogin,
        'SERVICE_UNAVAILABLE' => SyncStatus.waitingNetwork,
        _ => SyncStatus.failed,
      };
      lastErrorCode = error.code;
    } catch (_) {
      status = SyncStatus.waitingNetwork;
      lastErrorCode = 'NETWORK_ERROR';
    } finally {
      call.finish();
      if (isCurrent()) {
        if (pullSnapshot) {
          if (uploaded) _pollInterval = _minPollInterval;
          _nextRemotePoll = DateTime.now().add(_pollInterval);
          if (!uploaded && _pollInterval < _maxPollInterval) {
            final doubled = _pollInterval * 2;
            _pollInterval = doubled < _maxPollInterval
                ? doubled
                : _maxPollInterval;
          }
        }
        var operations = state.pendingOperations;
        var events = state.pendingEvents;
        try {
          operations = await store.pendingOperationCount(partition: partition);
          events = await store.pendingEventCount(partition: partition);
        } finally {
          if (isCurrent()) {
            state = SyncSettings(
              enabled: state.enabled,
              status: status,
              pendingOperations: operations,
              pendingEvents: events,
              lastSyncedAt: lastSyncedAt,
              lastErrorCode: lastErrorCode,
            );
          }
        }
      }
    }
  }

  Future<void> _pullRemote(
    ServiceCall call,
    String partition,
    void Function() check,
  ) async {
    final snapshot = await cloud.syncSnapshotV2(
      call,
      expectedPartition: partition,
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
    check();
    final known = <String, SyncEntity>{};
    final remoteEntities = <SyncEntity>[];
    for (final entity in entities) {
      final type = entity['entityType'];
      final id = entity['entityId'];
      final payload = entity['payload'];
      if (type is! String || id is! String || payload is! Map) continue;
      try {
        final remote = SyncEntity(type, id, Map<String, dynamic>.from(payload));
        known[remote.key] = remote;
        remoteEntities.add(remote);
      } catch (_) {
        // 远端单个实体损坏时保留本地数据，并继续同步其它实体。
      }
    }
    for (final tombstone in tombstones) {
      final type = tombstone['entityType'];
      final id = tombstone['entityId'];
      if (type is String && id is String) {
        final remote = SyncEntity(type, id, {'deleted': true});
        known[remote.key] = remote;
        remoteEntities.add(remote);
      }
    }
    // 用同一份快照辨认已删除的实体，再补入离线期间独有的本地数据。
    await _queueMissingLocalSnapshots(known, partition, check);
    await queue.flush();
    final pending = await store.pendingOperations(
      partition: partition,
      limit: 2147483647,
    );
    check();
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
      ..addAll(withSyncLxBindings(overlay));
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
    final playlistOrderEntity = remoteEntities
        .where((entity) => entity.type == 'playlist-order' && entity.id == 'default' && entity.payload['deleted'] != true)
        .firstOrNull;
    if (playlistEntities.isNotEmpty ||
        playlistOrderEntity != null ||
        tombstones.any((item) => item['entityType'] == 'library-playlist')) {
      final playlists = ref.read(libraryPersistenceProvider).load().playlists;
      final localPayloads = <String, Object?>{
        for (final playlist in playlists)
          for (final track in playlist.tracks)
            if (track.providerPayload != null)
              track.key.toString(): storeLibraryTrack(track)['providerPayload'],
      };
      await ref.read(libraryProvider.notifier).applyRemoteDocument({
        'version': 1,
        'playlists': [
          for (final entity in playlistEntities)
            if (entity.payload['deleted'] != true) syncedPlaylistPayload(entity, localPayloads),
        ],
        if (playlistOrderEntity != null) 'playlistOrder': playlistOrderEntity.payload,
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
      await ref
          .read(listeningHistoryProvider.notifier)
          .applyRemoteEntries(
            entries,
            localDeviceId: _deviceId!,
            partition: partition,
            check: check,
          );
    }
  }

  Future<void> _queueMissingLocalSnapshots(
    Map<String, SyncEntity> remote,
    String partition,
    void Function() check,
  ) async {
    final pending = await store.pendingOperations(
      partition: partition,
      limit: 2147483647,
    );
    check();
    final pendingKeys = pending
        .map((row) => '${row['entity_type']}/${row['entity_id']}')
        .toSet();
    final persistence = ref.read(libraryPersistenceProvider);
    final player = ref.read(playerProvider);
    final playerPayload =
        persistence.read('player-library') ??
        {
          'favorites': player.favorites.toList(),
          'favoriteAddedAt': player.favoriteAddedAt,
          'tracks': player.favoriteCatalogTracks.values
              .map(storeLibraryTrack)
              .toList(),
          'artists': player.followedArtists.toList(),
          'collections': player.savedCollections.toList(),
          'playlists': player.createdPlaylists,
          'recent': player.recentTracks.map(storeLibraryTrack).toList(),
        };
    Future<void> enqueueMissing(Iterable<SyncEntity> entities) async {
      for (final entity in entities) {
        if (remote.containsKey(entity.key)) continue;
        final collection = switch (entity.type) {
          'favorite-lx' => remote['favorite/${entity.id}'],
          'library-playlist-lx' => remote['library-playlist/${entity.id}'],
          _ => null,
        };
        if (collection?.payload['deleted'] == true || !pendingKeys.add(entity.key)) continue;
        check();
        await store.enqueueOperation(
          operationId: const Uuid().v4(),
          entityType: entity.type,
          entityId: entity.id,
          operation: 'upsert',
          payload: entity.payload,
          partition: partition,
        );
      }
    }

    await enqueueMissing(
      projectSyncEntities('player-library', playerPayload).values,
    );
    check();
    final document = persistence.load();
    final documentPayload = {
      'version': 1,
      'playlists': document.playlists.map((playlist) => playlist.toJson()).toList(),
      if (document.playlistOrderUpdatedAtMs != null)
        'playlistOrderUpdatedAtMs': document.playlistOrderUpdatedAtMs,
    };
    await enqueueMissing(projectSyncEntities('state', documentPayload).values);

    check();
    final refs = await ref.read(roomHubStoreProvider).loadRecents();
    check();
    await enqueueMissing(
      projectSyncEntities('together-recents', {
        'refs': refs.map((item) => item.toJson()).toList(),
      }).values,
    );
    final listening = persistence.read('listening-history');
    if (listening != null && _deviceId != null) {
      await enqueueMissing(
        projectSyncEntities(
          'listening-history',
          listening,
          deviceId: _deviceId,
        ).values,
      );
    }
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
