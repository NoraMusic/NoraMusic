import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

part 'app_database.g.dart';

/// 已导入音源脚本的持久化表。
///
/// 身份是 [id]（本机 UUID）与 [scriptSha256]（导入字节哈希）；displayName /
/// scriptVersion 由作者声明、不可信、不唯一，绝不作主键。`runtimeStatus`
/// 与 `capabilities` 只是上一代次握手的投影：进程重启后必须由
/// [DriftSourceRecordStore.demoteStaleReady] 降级，不当作当前能力。
@DataClassName('SourceRecordRow')
class SourceRecords extends Table {
  TextColumn get id => text()();
  TextColumn get displayName => text()();
  TextColumn get scriptVersion => text()();
  TextColumn get scriptSha256 => text()();

  /// 宿主私有目录相对文件名，不含作者路径、不逃逸私有目录。
  TextColumn get scriptFileName => text()();

  /// SourceImportType.name：localFile / url。
  TextColumn get importType => text()();

  /// UTC 毫秒时间戳。
  IntColumn get importedAt => integer()();

  /// SourceRuntimeStatus.name：imported / initializing / ready / failed。
  TextColumn get runtimeStatus => text()();

  /// `Map<SourceCode, SourceCapability>` 的 JSON 投影。
  TextColumn get capabilitiesJson => text().withDefault(const Constant('{}'))();
  IntColumn get runtimeGeneration => integer().withDefault(const Constant(0))();
  IntColumn get activatedAt => integer().nullable()();
  IntColumn get lastCheckedAt => integer().nullable()();

  /// AppError 的 JSON 投影；failed 记录必须有值。
  TextColumn get errorJson => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('CatalogCacheRow')
class CatalogCaches extends Table {
  TextColumn get cacheKey => text()();
  TextColumn get platformCode => text()();
  TextColumn get adapterVersion => text()();
  TextColumn get resourceType => text()();
  TextColumn get varyFingerprint => text()();
  TextColumn get body => text()();
  TextColumn get headersJson => text()();
  IntColumn get fetchedAt => integer()();
  IntColumn get lastValidatedAt => integer()();
  IntColumn get expiresAt => integer()();

  @override
  Set<Column> get primaryKey => {cacheKey};
}

@DriftDatabase(tables: [SourceRecords, CatalogCaches])
class AppDatabase extends _$AppDatabase {
  AppDatabase() : super(driftDatabase(name: 'noramusic'));

  /// 单测用内存执行器注入点。
  AppDatabase.forTesting(super.executor);

  @override
  int get schemaVersion => 2;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) => m.createAll(),
    onUpgrade: (m, from, to) async {
      if (from < 2) await m.createTable(catalogCaches);
    },
  );
}
