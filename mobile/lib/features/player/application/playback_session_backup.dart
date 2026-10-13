import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import 'package:noramusic/core/logging/app_logger_provider.dart';
import 'package:noramusic/core/services/service_support.dart';
import 'package:noramusic/data/cloud/cloud_repository.dart';
import 'package:noramusic/features/player/application/playback_session_store.dart';
import 'package:noramusic/features/player/domain/playback_session.dart';

final playbackSessionBackupProvider = Provider((ref) {
  final logger = ref.read(appLoggerProvider);
  final backup = PlaybackSessionBackup(
    cloud: ref.read(cloudRepositoryProvider),
    sessions: ref.read(playbackSessionStoreProvider),
    onError: (error) => logger.record('playback.backup', error),
  );
  ref.onDispose(backup.dispose);
  return backup;
});

/// 同一账号的不同设备使用不同实体 ID；待重试操作也按服务器和账号隔离。
/// 备份只读个人播放记录，不回灌正在使用的播放器。
class PlaybackSessionBackup {
  PlaybackSessionBackup({
    required this.cloud,
    required this.sessions,
    required this.onError,
  }) {
    sessions.addListener(schedule);
    cloud.addListener(schedule);
    schedule();
  }

  static const entityType = 'playback_session';
  final CloudRepository cloud;
  final PlaybackSessionStore sessions;
  final void Function(Object) onError;
  Timer? _timer;
  Future<void>? _syncing;
  Future<String>? _device;
  bool _again = false;
  bool _disposed = false;
  int _retrySeconds = 5;

  Future<String> deviceId() => _device ??= _loadDeviceId();

  Future<String> _loadDeviceId() async {
    final saved = await cloud.store.get('playback-session-meta', 'device');
    if (saved?['id'] case final String id when id.isNotEmpty) return id;
    final id = const Uuid().v4();
    await cloud.store.put('playback-session-meta', 'device', {'id': id});
    return id;
  }

  void schedule() {
    if (_disposed) return;
    _timer?.cancel();
    _timer = Timer(const Duration(seconds: 2), () {
      unawaited(synchronize().catchError(onError));
    });
  }

  Future<void> synchronize() {
    if (_disposed) return Future.value();
    _timer?.cancel();
    final running = _syncing;
    if (running != null) {
      _again = true;
      return running;
    }
    return _syncing = _drain().whenComplete(() {
      _syncing = null;
    });
  }

  Future<void> _drain() async {
    try {
      do {
        _again = false;
        await _upload();
      } while (_again && !_disposed);
      _retrySeconds = 5;
    } catch (_) {
      if (!_disposed) {
        _timer?.cancel();
        _timer = Timer(Duration(seconds: _retrySeconds), () {
          unawaited(synchronize().catchError(onError));
        });
        _retrySeconds = (_retrySeconds * 2).clamp(5, 300);
      }
      rethrow;
    }
  }

  Future<void> _upload() async {
    await cloud.ready;
    if (_disposed || !cloud.loggedIn || !await cloud.store.syncEnabled()) {
      return;
    }
    final partition = cloud.partition!;
    final generation = cloud.generation;
    final device = await deviceId();
    await sessions.flush();
    final session = sessions.session;
    if (session == null || _disposed) return;
    final payload = session.toCloudJson(device);
    final signature = jsonEncode(payload);
    final key = '$partition:$device';
    final saved = await cloud.store.get('playback-session-backups', key);
    if (saved?['acked'] == signature) return;
    final operationId = saved?['pending'] == signature
        ? saved!['operationId'] as String
        : const Uuid().v4();
    cloud.checkGeneration(generation);
    await cloud.store.put('playback-session-backups', key, {
      'pending': signature,
      'operationId': operationId,
    });
    final call = ServiceCall(timeout: const Duration(seconds: 15));
    try {
      cloud.checkGeneration(generation);
      final result = await cloud.syncBatch(call, {
        'deviceId': device,
        'cursor': 0,
        'clientSchemaVersion': 1,
        'operations': [
          {
            'operationId': operationId,
            'entityType': entityType,
            'entityId': device,
            'operation': 'upsert',
            'payload': payload,
          },
        ],
        'events': <Object>[],
      });
      cloud.checkGeneration(generation);
      if (!(result['ackedOperationIds'] as List? ?? []).contains(operationId)) {
        throw const ServiceFailure('INVALID_SYNC_RESPONSE');
      }
      await cloud.store.put('playback-session-backups', key, {
        'acked': signature,
      });
    } finally {
      call.finish();
    }
  }

  /// 仅在本机没有记录时尝试恢复同设备备份；调用方再次检查用户是否已操作。
  Future<PlaybackSession?> recover() async {
    await cloud.ready;
    if (_disposed || !cloud.loggedIn || !await cloud.store.syncEnabled()) {
      return null;
    }
    final generation = cloud.generation;
    final device = await deviceId();
    final call = ServiceCall(timeout: const Duration(seconds: 8));
    try {
      cloud.checkGeneration(generation);
      final data = await cloud.syncSnapshotV2(call);
      cloud.checkGeneration(generation);
      for (final value in data['entities'] as List? ?? []) {
        final row = Map<String, dynamic>.from(value as Map);
        if (row['entityType'] == entityType && row['entityId'] == device) {
          return PlaybackSession.fromCloudJson(
            Map<String, dynamic>.from(row['payload'] as Map),
            deviceId: device,
          );
        }
      }
      return null;
    } finally {
      call.finish();
    }
  }

  void dispose() {
    _disposed = true;
    _timer?.cancel();
    sessions.removeListener(schedule);
    cloud.removeListener(schedule);
  }
}
