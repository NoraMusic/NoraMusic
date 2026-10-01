import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

/// Isolated P2 documents, outbox and cursors. Music/cache ownership is unchanged.
class CloudStore extends GeneratedDatabase {
  CloudStore([QueryExecutor? executor])
    : super(
        executor ?? LazyDatabase(() async => driftDatabase(name: 'nora_cloud')),
      );
  @override
  int get schemaVersion => 1;
  @override
  Iterable<TableInfo<Table, Object?>> get allTables => const [];
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => const [];
  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (_) async {
      await customStatement(
        'CREATE TABLE documents (bucket TEXT NOT NULL, '
        'id TEXT NOT NULL, value TEXT NOT NULL, PRIMARY KEY(bucket,id))',
      );
    },
  );

  Future<Map<String, dynamic>?> get(String bucket, String id) async {
    final row = await customSelect(
      'SELECT value FROM documents WHERE bucket=? AND id=?',
      variables: [Variable(bucket), Variable(id)],
    ).getSingleOrNull();
    return row == null
        ? null
        : jsonDecode(row.read<String>('value')) as Map<String, dynamic>;
  }

  Future<List<Map<String, dynamic>>> list(String bucket) async {
    final rows = await customSelect(
      'SELECT value FROM documents WHERE bucket=? ORDER BY id',
      variables: [Variable(bucket)],
    ).get();
    return rows
        .map((r) => jsonDecode(r.read<String>('value')) as Map<String, dynamic>)
        .toList();
  }

  Future<void> put(String bucket, String id, Map<String, dynamic> value) =>
      customStatement(
        'INSERT INTO documents(bucket,id,value) VALUES(?,?,?) '
        'ON CONFLICT(bucket,id) DO UPDATE SET value=excluded.value',
        [bucket, id, jsonEncode(value)],
      );
  Future<void> remove(String bucket, String id) => customStatement(
    'DELETE FROM documents WHERE bucket=? AND id=?',
    [bucket, id],
  );
}
