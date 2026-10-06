import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import 'package:noramusic/core/services/service_support.dart';
import 'package:noramusic/data/cloud/cloud_repository.dart';
import 'package:noramusic/data/cloud/cloud_store.dart';

enum SyncStatus { disconnected, waitingLogin, waitingNetwork, syncing, synced, failed }

class SyncSettings {
  const SyncSettings({required this.enabled, required this.status, required this.pendingOperations, required this.pendingEvents, required this.lastSyncedAt, this.lastErrorCode, this.isBusy = false});
  final bool enabled;
  final SyncStatus status;
  final int pendingOperations;
  final int pendingEvents;
  final DateTime? lastSyncedAt;
  final String? lastErrorCode;
  final bool isBusy;
}

class SyncPayloadSanitizer {
  static const forbidden = {'localPath','playableUrl','headers','providerPayload','scriptCode','token','password','refreshToken','accessToken'};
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
  static Map<String, dynamic> object(Map<String, dynamic> value) => Map<String, dynamic>.from(clean(value) as Map);
}

final syncNotifierProvider = ChangeNotifierProvider<SyncNotifier>((ref) {
  final value = SyncNotifier(ref.read(cloudRepositoryProvider));
  ref.onDispose(value.dispose);
  return value;
});

class SyncNotifier extends ChangeNotifier {
  SyncNotifier(this.cloud) : store = cloud.store {
    cloud.addListener(_onCloudChanged);
    _load();
  }
  final CloudRepository cloud;
  final CloudStore store;
  SyncSettings _settings = const SyncSettings(enabled: true, status: SyncStatus.waitingNetwork, pendingOperations: 0, pendingEvents: 0, lastSyncedAt: null);
  SyncSettings get settings => _settings;
  bool _disposed = false;
  String? _deviceId;
  void _onCloudChanged() {
    if (!_disposed) refresh();
  }

  Future<void> _load() async {
    final enabled = await store.syncEnabled();
    final meta = await store.get('sync-meta', 'default');
    _deviceId = meta?['deviceId'] as String? ?? const Uuid().v4();
    await store.put('sync-meta', 'default', {'deviceId': _deviceId});
    await refresh();
    if (enabled && cloud.loggedIn) await synchronize();
  }
  Future<void> refresh() async {
    final enabled = await store.syncEnabled();
    final ops = await store.pendingOperationCount();
    final events = await store.pendingEventCount();
    final meta = await store.get('sync-meta', 'default');
    _settings = SyncSettings(enabled: enabled, status: _status(enabled), pendingOperations: ops, pendingEvents: events, lastSyncedAt: DateTime.tryParse(meta?['lastSyncedAt'] as String? ?? ''), lastErrorCode: _settings.lastErrorCode, isBusy: _settings.isBusy);
    if (!_disposed) notifyListeners();
  }
  SyncStatus _status(bool enabled) => !enabled ? SyncStatus.synced : cloud.base == null ? SyncStatus.disconnected : !cloud.loggedIn ? SyncStatus.waitingLogin : _settings.status == SyncStatus.failed ? SyncStatus.failed : SyncStatus.synced;
  Future<void> setEnabled(bool enabled) async { await store.setSyncEnabled(enabled); await refresh(); if (enabled) await synchronize(); }
  Future<void> stopAndKeepLocal() => setEnabled(false);

  Future<void> synchronize() async {
    if (_settings.isBusy || !await store.syncEnabled()) return;
    if (cloud.base == null || !cloud.loggedIn) { await refresh(); return; }
    _settings = SyncSettings(enabled: _settings.enabled, status: SyncStatus.syncing, pendingOperations: _settings.pendingOperations, pendingEvents: _settings.pendingEvents, lastSyncedAt: _settings.lastSyncedAt, isBusy: true);
    notifyListeners();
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
          'operations': operations.map((row) => {'operationId': row['operation_id'], 'entityType': row['entity_type'], 'entityId': row['entity_id'], 'operation': row['operation'], 'payload': SyncPayloadSanitizer.object(jsonDecode(row['payload'] as String) as Map<String,dynamic>)}).toList(),
          'events': events.map((row) => {'eventId': row['event_id'], 'eventType': row['event_type'], 'trackKey': row['track_key'], 'trackSnapshot': SyncPayloadSanitizer.object(jsonDecode(row['track_snapshot'] as String) as Map<String,dynamic>), 'occurredAt': row['occurred_at'], 'durationMs': row['duration_ms'], 'completionRatio': row['completion_ratio'], 'sourcePlatform': row['source_platform'], 'deviceId': row['device_id']}).toList(),
        };
        final result = await cloud.syncBatch(call, body);
        await store.markOperationsAcked((result['ackedOperationIds'] as List? ?? const []).cast<String>());
        await store.markEventsUploaded((result['ackedEventIds'] as List? ?? const []).cast<String>());
        for (final conflict in (result['conflicts'] as List? ?? const [])) { final c = Map<String,dynamic>.from(conflict as Map); await store.recordConflict(c['operationId'] as String, c['entityId'] as String, c); }
        await store.setCursor((result['nextCursor'] as num?)?.toInt() ?? await store.cursor());
        if (operations.length < 100 && events.length < 500) break;
      }
      final now = DateTime.now().toUtc();
      await store.put('sync-meta', 'default', {'deviceId': _deviceId, 'lastSyncedAt': now.toIso8601String()});
      _settings = SyncSettings(enabled: true, status: SyncStatus.synced, pendingOperations: await store.pendingOperationCount(), pendingEvents: await store.pendingEventCount(), lastSyncedAt: now);
    } on ServiceFailure catch (error) {
      _settings = SyncSettings(enabled: _settings.enabled, status: error.code == 'CLOUD_NOT_CONFIGURED' ? SyncStatus.disconnected : error.code == 'NEEDS_LOGIN' ? SyncStatus.waitingLogin : error.code == 'SERVICE_UNAVAILABLE' ? SyncStatus.waitingNetwork : SyncStatus.failed, pendingOperations: await store.pendingOperationCount(), pendingEvents: await store.pendingEventCount(), lastSyncedAt: _settings.lastSyncedAt, lastErrorCode: error.code);
    } catch (_) {
      _settings = SyncSettings(enabled: _settings.enabled, status: SyncStatus.waitingNetwork, pendingOperations: await store.pendingOperationCount(), pendingEvents: await store.pendingEventCount(), lastSyncedAt: _settings.lastSyncedAt, lastErrorCode: 'NETWORK_ERROR');
    } finally { call.finish(); if (!_disposed) { _settings = SyncSettings(enabled: _settings.enabled, status: _settings.status, pendingOperations: await store.pendingOperationCount(), pendingEvents: await store.pendingEventCount(), lastSyncedAt: _settings.lastSyncedAt, lastErrorCode: _settings.lastErrorCode); notifyListeners(); } }
  }
  Future<void> clearRemoteHabits() async { final call = ServiceCall(); try { await cloud.clearRemoteHabits(call); } finally { call.finish(); } }
  @override void dispose() { _disposed = true; cloud.removeListener(_onCloudChanged); super.dispose(); }
}
