import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/source_record.dart';
import 'package:noramusic/infrastructure/persistence/app_database.dart';
import 'package:noramusic/infrastructure/persistence/drift_source_record_store.dart';

const _kw = SourceCode.kw;

String _uuid(int n) =>
    '00000000-0000-4000-8000-${n.toRadixString(16).padLeft(12, '0')}';

String _sha(int seed) => seed.toRadixString(16).padLeft(64, '0');

SourceRecord _imported(int n, {DateTime? at}) => SourceRecord(
  id: SourceScriptId(_uuid(n)),
  displayName: 'src$n',
  scriptVersion: '1.0.0',
  scriptSha256: _sha(n + 1),
  scriptFileName: 'sources/${_sha(n + 1)}.js',
  importType: SourceImportType.localFile,
  importedAt: at ?? DateTime.utc(2026, 1, n + 1),
);

SourceRecord _ready(int n) => _imported(n).copyWith(
  runtimeStatus: SourceRuntimeStatus.ready,
  capabilities: {
    _kw: const SourceCapability(actions: {'musicUrl'}, qualities: {'128k'}),
  },
  runtimeGeneration: 3,
  activatedAt: DateTime.utc(2026, 2, 1),
);

SourceRecord _failed(int n) => _imported(n).copyWith(
  runtimeStatus: SourceRuntimeStatus.failed,
  error: const AppError(
    code: ErrorCodes.sourceInitFailed,
    message: '握手失败',
    kind: AppErrorKind.validation,
    retryable: false,
  ),
);

void main() {
  late AppDatabase db;
  late DriftSourceRecordStore store;

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    store = DriftSourceRecordStore(db);
  });

  tearDown(() async {
    await db.close();
  });

  test('空库读取返回空列表，count 为 0', () async {
    expect(await store.loadAll(), isEmpty);
    expect(await store.count(), 0);
  });

  test('upsert 后按 id 覆盖而非新增', () async {
    final record = _imported(1);
    await store.upsert(record);
    await store.upsert(record.copyWith(displayName: 'renamed'));
    expect(await store.count(), 1);
    final loaded = (await store.loadAll()).single;
    expect(loaded.displayName, 'renamed');
    expect(loaded.id, record.id);
  });

  test('能力与错误 JSON 往返保真', () async {
    await store.upsert(_ready(1));
    await store.upsert(_failed(2));

    final ready = await store.byId(SourceScriptId(_uuid(1)));
    expect(ready!.runtimeStatus, SourceRuntimeStatus.ready);
    expect(ready.capabilities[_kw]?.actions, {'musicUrl'});
    expect(ready.capabilities[_kw]?.qualities, {'128k'});
    expect(ready.runtimeGeneration, 3);
    expect(ready.activatedAt, DateTime.utc(2026, 2, 1));
    expect(ready.error, isNull);

    final failed = await store.byId(SourceScriptId(_uuid(2)));
    expect(failed!.runtimeStatus, SourceRuntimeStatus.failed);
    expect(failed.error!.code, ErrorCodes.sourceInitFailed);
    expect(failed.error!.kind, AppErrorKind.validation);
    expect(failed.capabilities, isEmpty);
  });

  test('bySha256 命中同哈希记录', () async {
    await store.upsert(_imported(5));
    final hit = await store.bySha256(_sha(6));
    expect(hit, isNotNull);
    expect(hit!.id, SourceScriptId(_uuid(5)));
    expect(await store.bySha256(_sha(999)), isNull);
  });

  test('loadAll 按导入时间倒序', () async {
    await store.upsert(_imported(1, at: DateTime.utc(2026, 1, 1)));
    await store.upsert(_imported(2, at: DateTime.utc(2026, 3, 1)));
    await store.upsert(_imported(3, at: DateTime.utc(2026, 2, 1)));
    final names = (await store.loadAll()).map((r) => r.displayName).toList();
    expect(names, ['src2', 'src3', 'src1']);
  });

  test('delete 移除记录', () async {
    await store.upsert(_imported(1));
    await store.delete(SourceScriptId(_uuid(1)));
    expect(await store.count(), 0);
  });

  test('demoteStaleReady 把 ready 降级、failed 保留错误', () async {
    await store.upsert(_ready(1));
    await store.upsert(_failed(2));
    await store.upsert(_imported(3));

    final demoted = await store.demoteStaleReady();
    expect(demoted, 1);

    final ready = await store.byId(SourceScriptId(_uuid(1)));
    expect(ready!.runtimeStatus, SourceRuntimeStatus.imported);
    expect(ready.capabilities, isEmpty);
    expect(ready.activatedAt, isNull);

    final failed = await store.byId(SourceScriptId(_uuid(2)));
    expect(failed!.runtimeStatus, SourceRuntimeStatus.failed);
    expect(failed.error, isNotNull);

    final imported = await store.byId(SourceScriptId(_uuid(3)));
    expect(imported!.runtimeStatus, SourceRuntimeStatus.imported);
  });
}
