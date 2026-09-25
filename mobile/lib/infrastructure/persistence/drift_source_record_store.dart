import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/source_record.dart';
import 'package:noramusic/domain/repositories/source_record_store.dart';
import 'package:noramusic/infrastructure/persistence/app_database.dart';

/// [SourceRecordStore] 的 Drift 实现。
///
/// 领域模型与行投影之间做显式映射：能力与错误以 JSON 存文本列，枚举存 name，
/// 时间存 UTC 毫秒。读取时对 `ready` 记录不做隐式信任——降级由
/// [demoteStaleReady] 在启动时统一执行。
final class DriftSourceRecordStore implements SourceRecordStore {
  DriftSourceRecordStore(this._db);

  final AppDatabase _db;

  @override
  Future<List<SourceRecord>> loadAll() async {
    final rows = await (_db.select(_db.sourceRecords)
          ..orderBy([(t) => OrderingTerm.desc(t.importedAt)]))
        .get();
    return rows.map(_toDomain).toList(growable: false);
  }

  @override
  Future<SourceRecord?> byId(SourceScriptId id) async {
    final query = _db.select(_db.sourceRecords)
      ..where((t) => t.id.equals(id.value));
    final row = await query.getSingleOrNull();
    return row == null ? null : _toDomain(row);
  }

  @override
  Future<SourceRecord?> bySha256(String scriptSha256) async {
    final query = _db.select(_db.sourceRecords)
      ..where((t) => t.scriptSha256.equals(scriptSha256));
    final row = await query.getSingleOrNull();
    return row == null ? null : _toDomain(row);
  }

  @override
  Future<void> upsert(SourceRecord record) =>
      _db.into(_db.sourceRecords).insertOnConflictUpdate(_toRow(record));

  @override
  Future<void> delete(SourceScriptId id) async {
    await (_db.delete(_db.sourceRecords)..where((t) => t.id.equals(id.value)))
        .go();
  }

  @override
  Future<int> count() async {
    final countExp = countAll();
    final query = _db.selectOnly(_db.sourceRecords)..addColumns([countExp]);
    final row = await query.getSingle();
    return row.read(countExp) ?? 0;
  }

  @override
  Future<int> demoteStaleReady() async {
    final rows = await (_db.select(_db.sourceRecords)
          ..where((t) => t.runtimeStatus.equals(SourceRuntimeStatus.ready.name)))
        .get();
    for (final row in rows) {
      final demoted = _toDomain(row).demotedForProcessRestart();
      await _db
          .into(_db.sourceRecords)
          .insertOnConflictUpdate(_toRow(demoted));
    }
    return rows.length;
  }

  // ---- mapping ----

  SourceRecordsCompanion _toRow(SourceRecord r) => SourceRecordsCompanion.insert(
    id: r.id.value,
    displayName: r.displayName,
    scriptVersion: r.scriptVersion,
    scriptSha256: r.scriptSha256,
    scriptFileName: r.scriptFileName,
    importType: r.importType.name,
    importedAt: r.importedAt.toUtc().millisecondsSinceEpoch,
    runtimeStatus: r.runtimeStatus.name,
    capabilitiesJson: Value(_encodeCapabilities(r.capabilities)),
    runtimeGeneration: Value(r.runtimeGeneration),
    activatedAt: Value(
      r.activatedAt?.toUtc().millisecondsSinceEpoch,
    ),
    lastCheckedAt: Value(r.lastCheckedAt?.toUtc().millisecondsSinceEpoch),
    errorJson: Value(r.error == null ? null : _encodeError(r.error!)),
  );

  SourceRecord _toDomain(SourceRecordRow row) => SourceRecord(
    id: SourceScriptId(row.id),
    displayName: row.displayName,
    scriptVersion: row.scriptVersion,
    scriptSha256: row.scriptSha256,
    scriptFileName: row.scriptFileName,
    importType: SourceImportType.values.byName(row.importType),
    importedAt: DateTime.fromMillisecondsSinceEpoch(
      row.importedAt,
      isUtc: true,
    ),
    runtimeStatus: SourceRuntimeStatus.values.byName(row.runtimeStatus),
    capabilities: _decodeCapabilities(row.capabilitiesJson),
    runtimeGeneration: row.runtimeGeneration,
    activatedAt: _dtOrNull(row.activatedAt),
    lastCheckedAt: _dtOrNull(row.lastCheckedAt),
    error: row.errorJson == null ? null : _decodeError(row.errorJson!),
  );

  DateTime? _dtOrNull(int? millis) => millis == null
      ? null
      : DateTime.fromMillisecondsSinceEpoch(millis, isUtc: true);

  String _encodeCapabilities(Map<SourceCode, SourceCapability> caps) {
    final map = <String, Object?>{};
    caps.forEach((code, cap) {
      map[code.value] = {
        'actions': cap.actions.toList(),
        'qualities': cap.qualities.toList(),
      };
    });
    return jsonEncode(map);
  }

  Map<SourceCode, SourceCapability> _decodeCapabilities(String raw) {
    if (raw.isEmpty) return const {};
    final decoded = jsonDecode(raw);
    if (decoded is! Map) return const {};
    final result = <SourceCode, SourceCapability>{};
    decoded.forEach((key, value) {
      if (key is! String || value is! Map) return;
      final code = _trySourceCode(key);
      if (code == null) return;
      result[code] = SourceCapability(
        actions: _stringSet(value['actions']),
        qualities: _stringSet(value['qualities']),
      );
    });
    return result;
  }

  Set<String> _stringSet(Object? raw) => raw is List
      ? raw.whereType<String>().toSet()
      : const <String>{};

  SourceCode? _trySourceCode(String raw) {
    try {
      return SourceCode(raw);
    } on FormatException {
      return null;
    }
  }

  String _encodeError(AppError e) => jsonEncode(<String, Object?>{
    'code': e.code,
    'message': e.message,
    'kind': e.kind.name,
    'retryable': e.retryable,
    if (e.cause != null) 'cause': e.cause,
    if (e.operationId != null) 'operationId': e.operationId,
    if (e.fieldErrors.isNotEmpty) 'fieldErrors': e.fieldErrors,
  });

  AppError? _decodeError(String raw) {
    final decoded = jsonDecode(raw);
    if (decoded is! Map) return null;
    final kindName = decoded['kind']?.toString();
    final kind = AppErrorKind.values.firstWhere(
      (k) => k.name == kindName,
      orElse: () => AppErrorKind.unknown,
    );
    final fieldErrors = <String, String>{};
    final rawFields = decoded['fieldErrors'];
    if (rawFields is Map) {
      rawFields.forEach((k, v) {
        if (k is String) fieldErrors[k] = v.toString();
      });
    }
    return AppError(
      code: decoded['code']?.toString() ?? ErrorCodes.sourceInitFailed,
      message: decoded['message']?.toString() ?? '',
      kind: kind,
      retryable: decoded['retryable'] == true,
      cause: decoded['cause']?.toString(),
      operationId: decoded['operationId']?.toString(),
      fieldErrors: fieldErrors,
    );
  }
}
