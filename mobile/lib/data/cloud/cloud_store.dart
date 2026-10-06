import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

/// Local cloud documents and v2 synchronization queues.
class CloudStore extends GeneratedDatabase {
  CloudStore([QueryExecutor? executor])
    : super(executor ?? LazyDatabase(() async => driftDatabase(name: 'nora_cloud')));

  @override
  int get schemaVersion => 2;
  @override
  Iterable<TableInfo<Table, Object?>> get allTables => const [];
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => const [];
  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      await _createDocuments();
      await _createSyncSchema();
    },
    onUpgrade: (m, from, to) async {
      if (from < 1) await _createDocuments();
      if (from < 2) await _createSyncSchema();
    },
  );

  Future<void> _createDocuments() => customStatement(
    'CREATE TABLE IF NOT EXISTS documents (bucket TEXT NOT NULL, '
    'id TEXT NOT NULL, value TEXT NOT NULL, PRIMARY KEY(bucket,id))',
  );

  Future<void> _createSyncSchema() async {
    await customStatement('''CREATE TABLE IF NOT EXISTS sync_preferences (
      id INTEGER PRIMARY KEY CHECK(id=1), enabled INTEGER NOT NULL DEFAULT 1,
      updated_at INTEGER NOT NULL)''');
    await customStatement('''CREATE TABLE IF NOT EXISTS sync_outbox (
      operation_id TEXT PRIMARY KEY, entity_type TEXT NOT NULL, entity_id TEXT NOT NULL,
      operation TEXT NOT NULL CHECK(operation IN ('upsert','delete')), payload TEXT NOT NULL,
      created_at INTEGER NOT NULL, attempt_count INTEGER NOT NULL DEFAULT 0,
      next_retry_at INTEGER NOT NULL DEFAULT 0)''');
    await customStatement('''CREATE INDEX IF NOT EXISTS sync_outbox_ready
      ON sync_outbox(next_retry_at,created_at)''');
    await customStatement('''CREATE TABLE IF NOT EXISTS sync_events (
      event_id TEXT PRIMARY KEY, event_type TEXT NOT NULL, track_key TEXT NOT NULL,
      track_snapshot TEXT NOT NULL, occurred_at TEXT NOT NULL, duration_ms INTEGER NOT NULL,
      completion_ratio REAL NOT NULL, source_platform TEXT, device_id TEXT NOT NULL,
      uploaded INTEGER NOT NULL DEFAULT 0)''');
    await customStatement('''CREATE INDEX IF NOT EXISTS sync_events_pending
      ON sync_events(uploaded,occurred_at)''');
    await customStatement('''CREATE TABLE IF NOT EXISTS sync_cursor (
      id INTEGER PRIMARY KEY CHECK(id=1), value INTEGER NOT NULL, updated_at INTEGER NOT NULL)''');
    await customStatement('''CREATE TABLE IF NOT EXISTS sync_tombstones (
      operation_id TEXT PRIMARY KEY, entity_type TEXT NOT NULL, entity_id TEXT NOT NULL,
      deleted_at INTEGER NOT NULL)''');
    await customStatement('''CREATE TABLE IF NOT EXISTS sync_conflicts (
      operation_id TEXT PRIMARY KEY, entity_id TEXT NOT NULL, payload TEXT NOT NULL,
      created_at INTEGER NOT NULL)''');
    await customStatement('INSERT OR IGNORE INTO sync_preferences(id,enabled,updated_at) VALUES(1,1,?)', [DateTime.now().toUtc().millisecondsSinceEpoch]);
  }

  Future<Map<String, dynamic>?> get(String bucket, String id) async {
    final row = await customSelect('SELECT value FROM documents WHERE bucket=? AND id=?', variables: [Variable(bucket), Variable(id)]).getSingleOrNull();
    return row == null ? null : jsonDecode(row.read<String>('value')) as Map<String, dynamic>;
  }
  Future<List<Map<String, dynamic>>> list(String bucket) async {
    final rows = await customSelect('SELECT value FROM documents WHERE bucket=? ORDER BY id', variables: [Variable(bucket)]).get();
    return rows.map((r) => jsonDecode(r.read<String>('value')) as Map<String, dynamic>).toList();
  }
  Future<void> put(String bucket, String id, Map<String, dynamic> value) => customStatement('INSERT INTO documents(bucket,id,value) VALUES(?,?,?) ON CONFLICT(bucket,id) DO UPDATE SET value=excluded.value', [bucket, id, jsonEncode(value)]);
  Future<void> remove(String bucket, String id) => customStatement('DELETE FROM documents WHERE bucket=? AND id=?', [bucket, id]);

  Future<bool> syncEnabled() async {
    final row = await customSelect('SELECT enabled FROM sync_preferences WHERE id=1').getSingleOrNull();
    if (row == null) {
      await setSyncEnabled(true);
      return true;
    }
    return row.read<int>('enabled') != 0;
  }
  Future<void> setSyncEnabled(bool enabled) => customStatement('INSERT INTO sync_preferences(id,enabled,updated_at) VALUES(1,?,?) ON CONFLICT(id) DO UPDATE SET enabled=excluded.enabled,updated_at=excluded.updated_at', [enabled ? 1 : 0, DateTime.now().toUtc().millisecondsSinceEpoch]);
  Future<int> pendingOperationCount() async => (await customSelect('SELECT COUNT(*) AS c FROM sync_outbox').getSingle()).read<int>('c');
  Future<int> pendingEventCount() async => (await customSelect('SELECT COUNT(*) AS c FROM sync_events WHERE uploaded=0').getSingle()).read<int>('c');
  Future<List<Map<String, dynamic>>> pendingOperations({int limit = 100}) async {
    final rows = await customSelect('SELECT * FROM sync_outbox WHERE next_retry_at<=? ORDER BY created_at LIMIT ?', variables: [Variable(DateTime.now().toUtc().millisecondsSinceEpoch), Variable(limit)]).get();
    return rows.map((r) => r.data).toList();
  }
  Future<List<Map<String, dynamic>>> pendingEvents({int limit = 500}) async {
    final rows = await customSelect('SELECT * FROM sync_events WHERE uploaded=0 ORDER BY occurred_at LIMIT ?', variables: [Variable(limit)]).get();
    return rows.map((r) => r.data).toList();
  }
  Future<void> enqueueOperation({required String operationId, required String entityType, required String entityId, required String operation, required Map<String, dynamic> payload}) => customStatement('INSERT INTO sync_outbox(operation_id,entity_type,entity_id,operation,payload,created_at) VALUES(?,?,?,?,?,?)', [operationId, entityType, entityId, operation, jsonEncode(payload), DateTime.now().toUtc().millisecondsSinceEpoch]);
  Future<void> recordEvent({required String eventId, required String eventType, required String trackKey, required Map<String, dynamic> trackSnapshot, required DateTime occurredAt, int durationMs = 0, double completionRatio = 0, String? sourcePlatform, required String deviceId}) => customStatement('INSERT OR IGNORE INTO sync_events(event_id,event_type,track_key,track_snapshot,occurred_at,duration_ms,completion_ratio,source_platform,device_id) VALUES(?,?,?,?,?,?,?,?,?)', [eventId,eventType,trackKey,jsonEncode(trackSnapshot),occurredAt.toUtc().toIso8601String(),durationMs,completionRatio,sourcePlatform,deviceId]);
  Future<int> cursor() async => (await customSelect('SELECT value FROM sync_cursor WHERE id=1').getSingleOrNull())?.read<int>('value') ?? 0;
  Future<void> setCursor(int value) => customStatement('INSERT INTO sync_cursor(id,value,updated_at) VALUES(1,?,?) ON CONFLICT(id) DO UPDATE SET value=excluded.value,updated_at=excluded.updated_at', [value, DateTime.now().toUtc().millisecondsSinceEpoch]);
  Future<void> markOperationsAcked(Iterable<String> ids) async { for (final id in ids) { await customStatement('DELETE FROM sync_outbox WHERE operation_id=?',[id]); } }
  Future<void> markEventsUploaded(Iterable<String> ids) async { for (final id in ids) { await customStatement('UPDATE sync_events SET uploaded=1 WHERE event_id=?',[id]); } }
  Future<void> recordConflict(String operationId, String entityId, Map<String,dynamic> payload) => customStatement('INSERT OR REPLACE INTO sync_conflicts(operation_id,entity_id,payload,created_at) VALUES(?,?,?,?)',[operationId,entityId,jsonEncode(payload),DateTime.now().toUtc().millisecondsSinceEpoch]);
  Future<void> deferOperations(Iterable<String> ids, DateTime nextRetryAt) async { for (final id in ids) { await customStatement('UPDATE sync_outbox SET attempt_count=attempt_count+1,next_retry_at=? WHERE operation_id=?',[nextRetryAt.toUtc().millisecondsSinceEpoch,id]); } }
}
