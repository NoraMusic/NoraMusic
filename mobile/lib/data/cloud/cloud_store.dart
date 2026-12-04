import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:noramusic/infrastructure/persistence/nora_database_connection.dart';

/// 本地云文档存储与 v2 同步队列（outbox / 事件 / 游标 / 冲突），
/// 使用手写 SQL 建表，不依赖 Drift 代码生成的表定义。
class CloudStore extends GeneratedDatabase {
  /// 默认使用 `nora_cloud` 独立数据库文件，与主音乐库分离。
  CloudStore([QueryExecutor? executor])
    : super(
        executor ?? LazyDatabase(() async => openNoraDatabase('nora_cloud')),
      );

  /// v3 为同步队列增加服务器和账号分区，v4 按分区重建同步索引。
  @override
  int get schemaVersion => 4;
  /// 表结构由手写 SQL 管理，无 Drift 生成表。
  @override
  Iterable<TableInfo<Table, Object?>> get allTables => const [];
  /// 同上：不提供声明式 schema 实体。
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => const [];
  /// 建表全部走手写 SQL：v1 建文档表，v2 增补同步队列结构。
  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) => transaction(() async {
      await _createDocuments();
      await _createSyncSchema();
      await _createPartitionSchema();
      await _createSyncIndexes();
    }),
    onUpgrade: (m, from, to) => transaction(() async {
      if (from < 1) await _createDocuments();
      if (from < 2) await _createSyncSchema();
      if (from < 3) await _createPartitionSchema();
      if (from < 4) await _createSyncIndexes();
    }),
  );

  Future<void> _createPartitionSchema() async {
    // 旧队列没有账号信息，保留在空分区而不猜测所有者，防止上传到错误账号。
    for (final table in const ['sync_outbox', 'sync_events']) {
      final column = await customSelect('''
        SELECT 1 FROM pragma_table_info('$table') WHERE name = 'partition_key'
      ''').getSingleOrNull();
      if (column == null) {
        await customStatement(
          "ALTER TABLE $table ADD COLUMN partition_key TEXT NOT NULL DEFAULT ''",
        );
      }
    }
  }

  Future<void> _createSyncIndexes() async {
    await customStatement('DROP INDEX IF EXISTS sync_outbox_ready');
    await customStatement('DROP INDEX IF EXISTS sync_events_pending');
    await customStatement('DROP INDEX IF EXISTS sync_events_partition');
    await customStatement('''
      CREATE INDEX IF NOT EXISTS sync_outbox_partition
      ON sync_outbox(partition_key, created_at)
    ''');
    await customStatement('''
      CREATE INDEX IF NOT EXISTS sync_outbox_partition_retry
      ON sync_outbox(partition_key, next_retry_at)
    ''');
    await customStatement('''
      CREATE INDEX IF NOT EXISTS sync_outbox_partition_entity
      ON sync_outbox(partition_key, entity_type, entity_id)
    ''');
    await customStatement('''
      CREATE INDEX IF NOT EXISTS sync_events_partition_pending
      ON sync_events(partition_key, occurred_at) WHERE uploaded = 0
    ''');
  }

  /// 建通用文档表（bucket+id 主键，value 存 JSON）。
  Future<void> _createDocuments() => customStatement(
    'CREATE TABLE IF NOT EXISTS documents (bucket TEXT NOT NULL, '
    'id TEXT NOT NULL, value TEXT NOT NULL, PRIMARY KEY(bucket,id))',
  );

  /// v2 同步结构：outbox、事件、游标、墓碑、冲突与偏好单行表，
  /// 并预置默认开启的同步偏好。
  Future<void> _createSyncSchema() async {
    await customStatement('''CREATE TABLE IF NOT EXISTS sync_preferences (
      id INTEGER PRIMARY KEY CHECK(id=1), enabled INTEGER NOT NULL DEFAULT 1,
      updated_at INTEGER NOT NULL)''');
    await customStatement('''CREATE TABLE IF NOT EXISTS sync_outbox (
      operation_id TEXT PRIMARY KEY, entity_type TEXT NOT NULL, entity_id TEXT NOT NULL,
      operation TEXT NOT NULL CHECK(operation IN ('upsert','delete')), payload TEXT NOT NULL,
      created_at INTEGER NOT NULL, attempt_count INTEGER NOT NULL DEFAULT 0,
      next_retry_at INTEGER NOT NULL DEFAULT 0)''');
    await customStatement('''CREATE TABLE IF NOT EXISTS sync_events (
      event_id TEXT PRIMARY KEY, event_type TEXT NOT NULL, track_key TEXT NOT NULL,
      track_snapshot TEXT NOT NULL, occurred_at TEXT NOT NULL, duration_ms INTEGER NOT NULL,
      completion_ratio REAL NOT NULL, source_platform TEXT, device_id TEXT NOT NULL,
      uploaded INTEGER NOT NULL DEFAULT 0)''');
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

  /// 按 bucket + id 读取一条云文档，不存在时返回 null。
  Future<Map<String, dynamic>?> get(String bucket, String id) async {
    final row = await customSelect('SELECT value FROM documents WHERE bucket=? AND id=?', variables: [Variable(bucket), Variable(id)]).getSingleOrNull();
    return row == null ? null : jsonDecode(row.read<String>('value')) as Map<String, dynamic>;
  }
  /// 列出指定 bucket 下的全部云文档，按 id 排序。
  Future<List<Map<String, dynamic>>> list(String bucket) async => [
    for (final value in await listDocumentValues(bucket))
      jsonDecode(value) as Map<String, dynamic>,
  ];

  /// 读取原始文档文本，把 SQLite 读取与调用方的 JSON 校验分开。
  Future<List<String>> listDocumentValues(String bucket) async {
    final rows = await customSelect(
      'SELECT value FROM documents WHERE bucket=? ORDER BY id',
      variables: [Variable(bucket)],
    ).get();
    return rows.map((row) => row.read<String>('value')).toList();
  }
  /// 写入或覆盖一条云文档（value 以 JSON 文本存放）。
  Future<void> put(String bucket, String id, Map<String, dynamic> value) => customStatement('INSERT INTO documents(bucket,id,value) VALUES(?,?,?) ON CONFLICT(bucket,id) DO UPDATE SET value=excluded.value', [bucket, id, jsonEncode(value)]);
  /// 删除一条云文档。
  Future<void> remove(String bucket, String id) => customStatement('DELETE FROM documents WHERE bucket=? AND id=?', [bucket, id]);

  /// 读取云同步开关；偏好行缺失时初始化为开启。
  Future<bool> syncEnabled() async {
    final row = await customSelect('SELECT enabled FROM sync_preferences WHERE id=1').getSingleOrNull();
    if (row == null) {
      await setSyncEnabled(true);
      return true;
    }
    return row.read<int>('enabled') != 0;
  }
  /// 更新云同步开关（单行偏好表，upsert 语义）。
  Future<void> setSyncEnabled(bool enabled) => customStatement('INSERT INTO sync_preferences(id,enabled,updated_at) VALUES(1,?,?) ON CONFLICT(id) DO UPDATE SET enabled=excluded.enabled,updated_at=excluded.updated_at', [enabled ? 1 : 0, DateTime.now().toUtc().millisecondsSinceEpoch]);
  /// 待上传的同步操作数量。
  Future<int> pendingOperationCount({String partition = ''}) async => (await customSelect('SELECT COUNT(*) AS c FROM sync_outbox WHERE partition_key=?', variables: [Variable(partition)]).getSingle()).read<int>('c');
  /// 待上传的播放事件数量。
  Future<int> pendingEventCount({String partition = ''}) async =>
      (await customSelect(
        'SELECT COUNT(*) AS c FROM sync_events WHERE uploaded=0 AND partition_key=?',
        variables: [Variable(partition)],
      ).getSingle()).read<int>('c');

  /// 检查当前账号是否有已到重试时间的上传任务。
  Future<bool> hasPendingSync({required String partition}) async {
    final row = await customSelect(
      '''SELECT EXISTS(SELECT 1 FROM sync_outbox
        WHERE partition_key=? AND next_retry_at<=?) OR EXISTS(
        SELECT 1 FROM sync_events WHERE partition_key=? AND uploaded=0) AS pending''',
      variables: [
        Variable(partition),
        Variable(DateTime.now().millisecondsSinceEpoch),
        Variable(partition),
      ],
    ).getSingle();
    return row.read<int>('pending') != 0;
  }

  /// 取出已到重试时间的 outbox 操作，按入队先后排序。
  Future<List<Map<String, dynamic>>> pendingOperations({
    int limit = 100,
    String partition = '',
  }) async {
    // 顺序读取后到达批次大小即可停止，避免先按重试时间筛选再排序。
    final rows = await customSelect(
      '''SELECT * FROM sync_outbox INDEXED BY sync_outbox_partition
        WHERE partition_key=? AND next_retry_at<=? ORDER BY created_at,rowid LIMIT ?''',
      variables: [
        Variable(partition),
        Variable(DateTime.now().toUtc().millisecondsSinceEpoch),
        Variable(limit),
      ],
    ).get();
    return rows.map((r) => r.data).toList();
  }

  /// 取出尚未上传的播放事件，按发生时间先后排序。
  Future<List<Map<String, dynamic>>> pendingEvents({int limit = 500, String partition = ''}) async {
    final rows = await customSelect('SELECT * FROM sync_events WHERE uploaded=0 AND partition_key=? ORDER BY occurred_at LIMIT ?', variables: [Variable(partition), Variable(limit)]).get();
    return rows.map((r) => r.data).toList();
  }
  /// 把一次实体变更写入 outbox，等待后台同步上传。
  Future<void> enqueueOperation({
    required String operationId,
    required String entityType,
    required String entityId,
    required String operation,
    required Map<String, dynamic> payload,
    String partition = '',
    bool replaceEntity = false,
  }) async {
    const insert = '''
      INSERT INTO sync_outbox(operation_id,entity_type,entity_id,operation,payload,created_at,partition_key)
      VALUES(?,?,?,?,?,?,?)
    ''';
    final arguments = [
      operationId,
      entityType,
      entityId,
      operation,
      jsonEncode(payload),
      DateTime.now().toUtc().millisecondsSinceEpoch,
      partition,
    ];
    if (!replaceEntity) return customStatement(insert, arguments);
    return batch((batch) {
      batch.customStatement(
        'DELETE FROM sync_outbox WHERE entity_type=? AND entity_id=? AND partition_key=?',
        [entityType, entityId, partition],
      );
      batch.customStatement(insert, arguments);
    });
  }

  /// 记录一条播放事件；INSERT OR IGNORE 保证同一 eventId 不重复入队。
  Future<void> recordEvent({required String eventId, required String eventType, required String trackKey, required Map<String, dynamic> trackSnapshot, required DateTime occurredAt, int durationMs = 0, double completionRatio = 0, String? sourcePlatform, required String deviceId, String partition = ''}) => customStatement('INSERT OR IGNORE INTO sync_events(event_id,event_type,track_key,track_snapshot,occurred_at,duration_ms,completion_ratio,source_platform,device_id,partition_key) VALUES(?,?,?,?,?,?,?,?,?,?)', [eventId,eventType,trackKey,jsonEncode(trackSnapshot),occurredAt.toUtc().toIso8601String(),durationMs,completionRatio,sourcePlatform,deviceId,partition]);
  /// 读取增量同步游标（服务端事件位点），未设置时为 0。
  Future<int> cursor() async => (await customSelect('SELECT value FROM sync_cursor WHERE id=1').getSingleOrNull())?.read<int>('value') ?? 0;
  /// 保存增量同步游标（单行表，upsert 语义）。
  Future<void> setCursor(int value) => customStatement('INSERT INTO sync_cursor(id,value,updated_at) VALUES(1,?,?) ON CONFLICT(id) DO UPDATE SET value=excluded.value,updated_at=excluded.updated_at', [value, DateTime.now().toUtc().millisecondsSinceEpoch]);
  /// 服务器确认后删除对应 outbox 操作；ACK 即成功，无需保留墓碑以外的痕迹。
  Future<void> markOperationsAcked(Iterable<String> ids) async {
    if (ids.isEmpty) return;
    await batch((batch) {
      for (final id in ids) {
        batch.customStatement(
          'DELETE FROM sync_outbox WHERE operation_id=?',
          [id],
        );
      }
    });
  }

  /// 标记播放事件已上传，保留行以便排查。
  Future<void> markEventsUploaded(Iterable<String> ids) async {
    if (ids.isEmpty) return;
    await batch((batch) {
      for (final id in ids) {
        batch.customStatement(
          'UPDATE sync_events SET uploaded=1 WHERE event_id=?',
          [id],
        );
      }
    });
  }

  /// 记录与服务端冲突的本地操作，供后续人工或策略性合并。
  Future<void> recordConflict(String operationId, String entityId, Map<String,dynamic> payload) => customStatement('INSERT OR REPLACE INTO sync_conflicts(operation_id,entity_id,payload,created_at) VALUES(?,?,?,?)',[operationId,entityId,jsonEncode(payload),DateTime.now().toUtc().millisecondsSinceEpoch]);
}
