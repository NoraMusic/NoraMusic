import 'dart:convert';
import 'package:noramusic/features/player/application/playback_session_backup.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import 'package:noramusic/core/services/service_support.dart';
import 'package:noramusic/data/cloud/cloud_repository.dart';
import 'package:noramusic/data/cloud/cloud_store.dart';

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

  /// 初始化：接线云仓库监听、加载设备 ID，登录后自动跑一轮同步。
  @override
  SyncSettings build() {
    cloud = ref.read(cloudRepositoryProvider);
    store = cloud.store;
    cloud.addListener(_onCloudChanged);
    _load();
    return const SyncSettings(
      enabled: true,
      status: SyncStatus.waitingNetwork,
      pendingOperations: 0,
      pendingEvents: 0,
      lastSyncedAt: null,
    );
  }
  final bool _disposed = false;
  String? _deviceId;

  /// 云登录状态变化时刷新展示数据。
  void _onCloudChanged() {
    if (!_disposed) refresh();
  }

  /// 加载开关与稳定设备 ID（首次生成后持久化），并触发首轮同步。
  Future<void> _load() async {
    final enabled = await store.syncEnabled();
    final meta = await store.get('sync-meta', 'default');
    _deviceId = meta?['deviceId'] as String? ?? const Uuid().v4();
    await store.put('sync-meta', 'default', {'deviceId': _deviceId});
    await refresh();
    if (enabled && cloud.loggedIn) await synchronize();
  }

  /// 从存储重读开关、积压数量与最近同步时间，重建状态快照。
  Future<void> refresh() async {
    final enabled = await store.syncEnabled();
    final ops = await store.pendingOperationCount();
    final events = await store.pendingEventCount();
    final meta = await store.get('sync-meta', 'default');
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
  Future<void> synchronize() async {
    if (state.isBusy || !await store.syncEnabled()) return;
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
      while (true) {
        final operations = await store.pendingOperations();
        final events = await store.pendingEvents();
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
        final result = await cloud.syncBatch(call, body);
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
      await ref.read(playbackSessionBackupProvider).synchronize();
      final now = DateTime.now().toUtc();
      await store.put('sync-meta', 'default',
          {'deviceId': _deviceId, 'lastSyncedAt': now.toIso8601String()});
      state = SyncSettings(
        enabled: true,
        status: SyncStatus.synced,
        pendingOperations: await store.pendingOperationCount(),
        pendingEvents: await store.pendingEventCount(),
        lastSyncedAt: now,
      );
    } on ServiceFailure catch (error) {
      state = SyncSettings(
        enabled: state.enabled,
        status: error.code == 'CLOUD_NOT_CONFIGURED'
            ? SyncStatus.disconnected
            : error.code == 'NEEDS_LOGIN'
                ? SyncStatus.waitingLogin
                : error.code == 'SERVICE_UNAVAILABLE'
                    ? SyncStatus.waitingNetwork
                    : SyncStatus.failed,
        pendingOperations: await store.pendingOperationCount(),
        pendingEvents: await store.pendingEventCount(),
        lastSyncedAt: state.lastSyncedAt,
        lastErrorCode: error.code,
      );
    } catch (_) {
      state = SyncSettings(
        enabled: state.enabled,
        status: SyncStatus.waitingNetwork,
        pendingOperations: await store.pendingOperationCount(),
        pendingEvents: await store.pendingEventCount(),
        lastSyncedAt: state.lastSyncedAt,
        lastErrorCode: 'NETWORK_ERROR',
      );
    } finally {
      call.finish();
      if (!_disposed) {
        state = SyncSettings(
          enabled: state.enabled,
          status: state.status,
          pendingOperations: await store.pendingOperationCount(),
          pendingEvents: await store.pendingEventCount(),
          lastSyncedAt: state.lastSyncedAt,
          lastErrorCode: state.lastErrorCode,
        );
      }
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
