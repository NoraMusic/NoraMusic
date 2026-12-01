import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import 'package:noramusic/data/cloud/cloud_repository.dart';
import 'package:noramusic/data/cloud/sync_entities.dart';
import 'package:noramusic/features/library/application/library_persistence.dart';

final cloudSyncQueueProvider = Provider<CloudSyncQueue>((ref) {
  final queue = CloudSyncQueue(ref.watch(cloudRepositoryProvider));
  final subscription = ref.watch(libraryPersistenceProvider).changes.stream.listen(
    (change) => queue.documentChanged(change.key, change.previous ?? {}, change.value),
  );
  ref.onDispose(() {
    unawaited(subscription.cancel());
    queue.dispose();
  });
  return queue;
});

/// 队列写入串行化，并在调用时捕获账号，确保切换账号后仍写入原分区。
class CloudSyncQueue extends ChangeNotifier {
  CloudSyncQueue(this.cloud);
  final CloudRepository cloud;
  Future<void> _tail = Future.value();
  bool _disposed = false;
  Future<void> flush() => _tail;

  Future<void> _serialize(
    Future<bool> Function() action, {
    bool requestSync = true,
  }) {
    final work = _tail.then((_) async {
      if (!await action()) return;
      if (requestSync && !_disposed) notifyListeners();
      if (requestSync && cloud.loggedIn) cloud.notifyListeners();
    });
    _tail = work.catchError((Object _) {});
    return work;
  }

  void documentChanged(String key, Map<String, dynamic> old, Map<String, dynamic> value) {
    if (key != 'player-library' &&
        key != 'state' &&
        key != 'together-recents' &&
        key != 'listening-history') {
      return;
    }
    final partition = cloud.partition;
    if (partition == null) return;
    unawaited(
      _serialize(() async {
        final device = key == 'listening-history' ? await deviceId() : null;
        final before = projectSyncEntities(key, old, deviceId: device);
        final after = projectSyncEntities(key, value, deviceId: device);
        var changed = false;
        for (final entityKey in {...before.keys, ...after.keys}) {
          final entity = after[entityKey] ?? before[entityKey]!;
          if (sameSyncPayload(
            before[entityKey]?.payload,
            after[entityKey]?.payload,
          )) {
            continue;
          }
          // 最近播放只保留 200 条，裁掉尾部不是用户删除历史。
          if (entity.type == 'recent' && !after.containsKey(entityKey)) {
            continue;
          }
          await enqueue(
            partition,
            entity,
            delete: !after.containsKey(entityKey),
          );
          changed = true;
        }
        return changed;
      }, requestSync: key != 'listening-history').catchError((Object _) {}),
    );
  }

  Future<void> enqueue(String partition, SyncEntity entity, {bool delete = false}) =>
      cloud.store.enqueueOperation(
        operationId: const Uuid().v4(), entityType: entity.type,
        entityId: entity.id, operation: delete ? 'delete' : 'upsert',
        payload: delete ? {} : entity.payload, partition: partition,
        replaceEntity: true,
      );

  Future<void> recentsChanged(List<Map<String, dynamic>> old, List<Map<String, dynamic>> value) async {
    documentChanged('together-recents', {'refs': old}, {'refs': value});
    await flush();
  }

  Future<String> deviceId() async {
    return _deviceIdFuture ??= _loadDeviceId();
  }
  Future<String>? _deviceIdFuture;

  Future<String> _loadDeviceId() async {
    final meta = await cloud.store.get('sync-meta', 'default');
    final existing = meta?['deviceId'];
    if (existing is String && existing.isNotEmpty) return existing;
    final id = const Uuid().v4();
    await cloud.store.put('sync-meta', 'default', {...?meta, 'deviceId': id});
    return id;
  }

  Future<void> recordEvent({
    required String eventType, required String trackKey,
    required Map<String, dynamic> trackSnapshot, required DateTime occurredAt,
    int durationMs = 0, double completionRatio = 0,
    String? sourcePlatform, required String deviceId,
  }) {
    final partition = cloud.partition;
    if (partition == null) return Future.value();
    return _serialize(() async {
      final snapshot = syncTrack(trackSnapshot);
      if (snapshot == null) return false;
      await cloud.store.recordEvent(
        eventId: const Uuid().v4(), eventType: eventType, trackKey: trackKey,
        trackSnapshot: snapshot, occurredAt: occurredAt, durationMs: durationMs,
        completionRatio: completionRatio, sourcePlatform: sourcePlatform,
        deviceId: deviceId, partition: partition,
      );
      return true;
    }, requestSync: false);
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
