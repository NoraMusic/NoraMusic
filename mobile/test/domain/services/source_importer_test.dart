import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/source_record.dart';
import 'package:noramusic/domain/repositories/source_record_store.dart';
import 'package:noramusic/domain/services/source_importer.dart';
import 'package:noramusic/domain/services/source_script_validator.dart';

Uint8List _script({required String name, String version = '1.0.0'}) =>
    Uint8List.fromList(
      utf8.encode('/*\n * @name   $name\n * @version $version\n */\n'),
    );

String _sha(Uint8List bytes) => SourceScriptValidator.hashOf(bytes);

final class _FakeFileSource implements ScriptFileSource {
  _FakeFileSource(this._next);
  PickedScript? _next;
  int pickCalls = 0;

  void enqueue(String fileName, Uint8List bytes) =>
      _next = PickedScript(fileName: fileName, bytes: bytes);

  @override
  Future<PickedScript?> pick() async {
    pickCalls++;
    final next = _next;
    _next = null;
    return next;
  }
}

final class _FakeFileStore implements ScriptFileStore {
  final Map<String, Uint8List> files = {};
  final List<String> deleted = [];
  bool failWrite = false;

  @override
  Future<String> write(Uint8List bytes, String expectedSha256) async {
    if (failWrite) {
      throw const SourceException(
        AppError(
          code: ErrorCodes.sourceImportRejected,
          message: 'write failed',
          kind: AppErrorKind.storage,
          retryable: true,
        ),
      );
    }
    final actual = _sha(bytes);
    if (actual != expectedSha256) {
      throw const SourceException(
        AppError(
          code: ErrorCodes.sourceImportRejected,
          message: 'hash mismatch',
          kind: AppErrorKind.storage,
          retryable: true,
        ),
      );
    }
    final name = 'sources/$expectedSha256.js';
    files[name] = bytes;
    return name;
  }

  @override
  Future<void> delete(String relativeName) async {
    deleted.add(relativeName);
    files.remove(relativeName);
  }

  @override
  Future<String> absolutePath(String relativeName) async =>
      '/data/app/$relativeName';
}

final class _FakeRecordStore implements SourceRecordStore {
  final List<SourceRecord> _records = [];
  bool failUpsert = false;

  @override
  Future<List<SourceRecord>> loadAll() async => List.of(_records);

  @override
  Future<SourceRecord?> byId(SourceScriptId id) async {
    for (final r in _records) {
      if (r.id == id) return r;
    }
    return null;
  }

  @override
  Future<SourceRecord?> bySha256(String scriptSha256) async {
    for (final r in _records) {
      if (r.scriptSha256 == scriptSha256) return r;
    }
    return null;
  }

  @override
  Future<void> upsert(SourceRecord record) async {
    if (failUpsert) throw StateError('db down');
    _records.removeWhere((r) => r.id == record.id);
    _records.add(record);
  }

  @override
  Future<void> delete(SourceScriptId id) async =>
      _records.removeWhere((r) => r.id == id);

  @override
  Future<int> count() async => _records.length;

  @override
  Future<int> demoteStaleReady() async => 0;

  int get length => _records.length;
}

SourceRecord _record({
  required String id,
  required String displayName,
  required String sha,
}) => SourceRecord(
  id: SourceScriptId(id),
  displayName: displayName,
  scriptVersion: '1.0.0',
  scriptSha256: sha,
  scriptFileName: 'sources/$sha.js',
  importType: SourceImportType.localFile,
  importedAt: DateTime.utc(2026),
);

String _uuid(int n) =>
    '00000000-0000-4000-8000-${n.toRadixString(16).padLeft(12, '0')}';

String _hex64(int seed) =>
    (seed.toRadixString(16)).padLeft(64, '0').substring(0, 64);

void main() {
  late _FakeFileSource fileSource;
  late _FakeFileStore fileStore;
  late _FakeRecordStore recordStore;
  late SourceImporter importer;

  setUp(() {
    fileSource = _FakeFileSource(null);
    fileStore = _FakeFileStore();
    recordStore = _FakeRecordStore();
    importer = SourceImporter(
      fileSource: fileSource,
      fileStore: fileStore,
      recordStore: recordStore,
    );
  });

  group('导入编排', () {
    test('新脚本落盘并写入记录', () async {
      final bytes = _script(name: 'Test Source');
      final result = await importer.import(
        PickedScript(fileName: 'ignored.js', bytes: bytes),
      );

      expect(result.status, SourceImportStatus.imported);
      expect(result.isSuccess, isTrue);
      expect(recordStore.length, 1);
      expect(fileStore.files.containsKey('sources/${_sha(bytes)}.js'), isTrue);
      final record = result.record!;
      expect(record.displayName, 'Test Source');
      expect(record.scriptSha256, _sha(bytes));
      expect(record.runtimeStatus, SourceRuntimeStatus.imported);
    });

    test('在线导入使用相同校验、幂等和可激活记录', () async {
      final bytes = _script(name: 'Online Source');
      final first = await importer.import(
        PickedScript(fileName: 'online.js', bytes: bytes),
        importType: SourceImportType.url,
      );
      expect(first.status, SourceImportStatus.imported);
      expect(first.record!.importType, SourceImportType.url);
      final ready = first.record!.copyWith(
        runtimeStatus: SourceRuntimeStatus.ready,
        capabilities: {
          SourceCode.kw: const SourceCapability(
            actions: {'musicUrl'},
            qualities: {'128k'},
          ),
        },
        activatedAt: DateTime.utc(2026),
      );
      expect(ready.isHandshaked, isTrue);
      final second = await importer.import(
        PickedScript(fileName: 'online.js', bytes: bytes),
        importType: SourceImportType.url,
      );
      expect(second.status, SourceImportStatus.existingSameHash);
      expect(recordStore.length, 1);
    });

    test('同哈希重复导入幂等，不占额度不重复落盘', () async {
      final bytes = _script(name: 'Dup');
      await importer.import(PickedScript(fileName: 'a.js', bytes: bytes));
      final before = fileStore.files.length;
      final second = await importer.import(
        PickedScript(fileName: 'a.js', bytes: bytes),
      );

      expect(second.status, SourceImportStatus.existingSameHash);
      expect(second.isSuccess, isTrue);
      expect(recordStore.length, 1);
      expect(fileStore.files.length, before);
    });

    test('满 20 条后新脚本被拒，同哈希仍幂等', () async {
      for (var i = 0; i < 20; i++) {
        await recordStore.upsert(
          _record(id: _uuid(i), displayName: 'src$i', sha: _hex64(i + 1)),
        );
      }
      final fresh = _script(name: 'Fresh', version: '9.9.9');
      final rejected = await importer.import(
        PickedScript(fileName: 'f.js', bytes: fresh),
      );
      expect(rejected.status, SourceImportStatus.rejected);
      expect(rejected.error!.code, ErrorCodes.sourceQuotaExceeded);

      // 已存在的同哈希脚本即便满额也幂等成功。
      final existingBytes = _script(name: 'src0', version: '1.0.0');
      await recordStore.upsert(
        _record(id: _uuid(99), displayName: 'src0', sha: _sha(existingBytes)),
      );
      // 现在有 21 条，但同哈希命中优先于额度判定。
      final idempotent = await importer.import(
        PickedScript(fileName: 'e.js', bytes: existingBytes),
      );
      expect(idempotent.status, SourceImportStatus.existingSameHash);
    });

    test('校验失败直接拒绝，不落盘不写记录', () async {
      final result = await importer.import(
        PickedScript(fileName: 'bad.js', bytes: Uint8List(0)),
      );
      expect(result.status, SourceImportStatus.rejected);
      expect(result.error!.code, ErrorCodes.sourceImportRejected);
      expect(fileStore.files, isEmpty);
      expect(recordStore.length, 0);
    });

    test('记录写入失败时清理孤儿文件', () async {
      recordStore.failUpsert = true;
      final bytes = _script(name: 'Orphan');
      await expectLater(
        importer.import(PickedScript(fileName: 'o.js', bytes: bytes)),
        throwsA(isA<StateError>()),
      );
      expect(fileStore.files, isEmpty);
      expect(fileStore.deleted, contains('sources/${_sha(bytes)}.js'));
    });

    test('落盘失败返回 rejected，不写记录', () async {
      fileStore.failWrite = true;
      final result = await importer.import(
        PickedScript(
          fileName: 'w.js',
          bytes: _script(name: 'W'),
        ),
      );
      expect(result.status, SourceImportStatus.rejected);
      expect(recordStore.length, 0);
    });
  });

  group('同名替换', () {
    test('同名不同哈希暂存待确认，旧记录旧文件保留', () async {
      final oldBytes = _script(name: 'Same', version: '1.0.0');
      await importer.import(PickedScript(fileName: 's.js', bytes: oldBytes));
      final oldRecord = (await recordStore.loadAll()).single;

      final newBytes = _script(name: 'Same', version: '2.0.0');
      final result = await importer.import(
        PickedScript(fileName: 's.js', bytes: newBytes),
      );

      expect(result.status, SourceImportStatus.needsConfirmation);
      expect(result.conflict!.id, oldRecord.id);
      expect(result.pendingFileName, 'sources/${_sha(newBytes)}.js');
      // 旧记录仍在，新文件已暂存但未提交为记录。
      expect(recordStore.length, 1);
      expect(
        fileStore.files.containsKey('sources/${_sha(oldBytes)}.js'),
        isTrue,
      );
      expect(
        fileStore.files.containsKey('sources/${_sha(newBytes)}.js'),
        isTrue,
      );
    });

    test('确认替换提交新记录并删除旧记录与旧文件', () async {
      final oldBytes = _script(name: 'Same', version: '1.0.0');
      await importer.import(PickedScript(fileName: 's.js', bytes: oldBytes));
      final oldRecord = (await recordStore.loadAll()).single;

      final newBytes = _script(name: 'Same', version: '2.0.0');
      final staged = await importer.import(
        PickedScript(fileName: 's.js', bytes: newBytes),
      );

      final committed = await importer.confirmReplacement(
        draft: staged.draft!,
        pendingFileName: staged.pendingFileName!,
        conflict: staged.conflict!,
      );

      expect(committed.scriptSha256, _sha(newBytes));
      expect(recordStore.length, 1);
      expect((await recordStore.loadAll()).single.id, committed.id);
      expect(await recordStore.byId(oldRecord.id), isNull);
      expect(
        fileStore.files.containsKey('sources/${_sha(oldBytes)}.js'),
        isFalse,
      );
      expect(
        fileStore.files.containsKey('sources/${_sha(newBytes)}.js'),
        isTrue,
      );
    });

    test('取消替换删除暂存文件，保留旧记录', () async {
      final oldBytes = _script(name: 'Same', version: '1.0.0');
      await importer.import(PickedScript(fileName: 's.js', bytes: oldBytes));
      final newBytes = _script(name: 'Same', version: '2.0.0');
      final staged = await importer.import(
        PickedScript(fileName: 's.js', bytes: newBytes),
      );

      await importer.cancelReplacement(staged.pendingFileName!);

      expect(recordStore.length, 1);
      expect(
        fileStore.files.containsKey('sources/${_sha(newBytes)}.js'),
        isFalse,
      );
      expect(
        fileStore.files.containsKey('sources/${_sha(oldBytes)}.js'),
        isTrue,
      );
    });
  });

  group('选择并导入', () {
    test('用户取消选择返回 null', () async {
      expect(await importer.pickAndImport(), isNull);
      expect(recordStore.length, 0);
    });

    test('选中脚本走完整导入', () async {
      fileSource.enqueue('picked.js', _script(name: 'Picked'));
      final result = await importer.pickAndImport();
      expect(result!.status, SourceImportStatus.imported);
      expect(recordStore.length, 1);
    });
  });
}
