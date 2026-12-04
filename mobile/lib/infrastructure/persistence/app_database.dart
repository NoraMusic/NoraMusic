import 'package:drift/drift.dart';
import 'package:noramusic/domain/repositories/platform_cache_repository.dart';
import 'package:noramusic/infrastructure/persistence/nora_database_connection.dart';

part 'app_database.g.dart';

const _catalogCacheLruIndexSql = '''
  CREATE INDEX IF NOT EXISTS catalog_caches_lru_idx
  ON catalog_caches (last_accessed_at, cache_key, byte_size, resource_type)
''';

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

/// 目录响应缓存表：按缓存键存平台/音源接口的原始响应体与响应头，
/// 由 data/database/dao/cache_dao.dart 读写，依据 byteSize 与访问统计
/// 在容量预算内做 LRU 修剪。
@DataClassName('CatalogCacheRow')
@TableIndex.sql(_catalogCacheLruIndexSql)
class CatalogCaches extends Table {
  /// 唯一缓存键（含平台 / 资源 / vary 维度），主键。
  TextColumn get cacheKey => text()();
  /// 平台编码。
  TextColumn get platformCode => text()();
  /// 生成该响应的适配器版本，版本升级即缓存失效。
  TextColumn get adapterVersion => text()();
  /// 资源类型（目录等投影类别），键的组成维度之一。
  TextColumn get resourceType => text()();
  /// 影响响应内容的可变参数指纹，用于区分同键不同 vary 的响应。
  TextColumn get varyFingerprint => text()();
  /// 响应体原文。
  TextColumn get body => text()();
  /// 响应头的 JSON 投影。
  TextColumn get headersJson => text()();
  /// 首次抓取时间，UTC 毫秒。
  IntColumn get fetchedAt => integer()();
  /// 最近一次校验（命中确认仍有效）时间，UTC 毫秒。
  IntColumn get lastValidatedAt => integer()();
  /// 上次验证后可直接使用的期限，UTC 毫秒。仓库按资源类型计算旧条目的期限。
  IntColumn get expiresAt => integer()();
  /// 序列化字节大小，用于缓存请求预算统计。
  IntColumn get byteSize => integer().withDefault(const Constant(0))();
  /// 累计访问次数，用于诊断。
  IntColumn get accessCount => integer().withDefault(const Constant(1))();
  /// 最近访问时间，UTC 毫秒，用于 LRU 淘汰排序。
  IntColumn get lastAccessedAt => integer().withDefault(const Constant(0))();

  @override
  Set<Column> get primaryKey => {cacheKey};
}

/// 目录缓存容量配置：约定 id=1 的单行存储用户设定的总字节预算，
/// 未写入时由 CacheDao 回退默认 4 GiB；设置页修改后立即触发修剪。
class CacheSettings extends Table {
  /// 单行标识，固定取 1，作主键。
  IntColumn get id => integer()();
  /// 缓存总字节上限，默认 4 GiB。
  IntColumn get maxBytes =>
      integer().withDefault(const Constant(4 * 1024 * 1024 * 1024))();

  @override
  Set<Column> get primaryKey => {id};
}

/// 应用主库：承载音源记录、目录缓存与缓存容量三张表。
/// 由 persistence_providers 里的全局 provider 创建单例，随容器释放时关闭。
@DriftDatabase(tables: [SourceRecords, CatalogCaches, CacheSettings])
class AppDatabase extends _$AppDatabase {
  AppDatabase() : super(openNoraDatabase('noramusic'));

  /// 单测用内存执行器注入点。
  AppDatabase.forTesting(super.executor);

  @override
  int get schemaVersion => 6;

  /// 按版本增量迁移：v2 建目录缓存表；v3 补 byteSize / accessCount /
  /// lastAccessedAt 统计列并建容量配置表，同时回填存量条目的字节与访问时间。
  /// v5 清理旧版单独持久化的歌词响应。v6 增加容量汇总和 LRU 索引。
  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) => transaction(() async {
      await m.createAll();
      await _createCatalogCacheUsage();
    }),
    onUpgrade: (m, from, to) => transaction(() async {
      if (from < 2) await m.createTable(catalogCaches);
      if (from == 2) {
        final columns = await customSelect('PRAGMA table_info(catalog_caches)')
            .get();
        final existing = columns.map((row) => row.read<String>('name')).toSet();
        for (final column in [
          catalogCaches.byteSize,
          catalogCaches.accessCount,
          catalogCaches.lastAccessedAt,
        ]) {
          if (!existing.contains(column.name)) {
            await m.addColumn(catalogCaches, column);
          }
        }
      }
      if (from < 3) {
        await m.createTable(cacheSettings);
        await customStatement('''
          UPDATE catalog_caches SET
            byte_size = length(CAST(body AS BLOB)) + length(CAST(headers_json AS BLOB)),
            last_accessed_at = last_validated_at
        ''');
      }
      if (from < 5) {
        await (delete(
          catalogCaches,
        )..where((row) => row.resourceType.isIn(lyricResponseResources))).go();
      }
      if (from < 6) {
        await _createCatalogCacheUsage();
        await customStatement(_catalogCacheLruIndexSql);
        await customStatement(
          'DROP INDEX IF EXISTS catalog_caches_byte_size_idx',
        );
      }
    }),
    beforeOpen: (_) async {
      // SQLite 的 REPLACE 需要打开递归触发器，才会触发被替换行的删除统计。
      await customStatement('PRAGMA recursive_triggers = ON');
      final mode = await customSelect('PRAGMA auto_vacuum').getSingle();
      if (mode.read<int>('auto_vacuum') != 1) {
        // 在提交时物理回收被删除缓存的页，而仅释放逻辑行空间不够。
        await customStatement('PRAGMA auto_vacuum = FULL');
        await customStatement('VACUUM');
      }
    },
  );

  /// 一次性汇总已有条目，此后在每次条目变更的同一事务里更新字节用量。
  Future<void> _createCatalogCacheUsage() async {
    await customStatement('''
      CREATE TABLE IF NOT EXISTS catalog_cache_usage (
        id INTEGER PRIMARY KEY CHECK (id = 1),
        cover_bytes INTEGER NOT NULL,
        directory_bytes INTEGER NOT NULL
      )
    ''');
    await customStatement('''
      INSERT OR REPLACE INTO catalog_cache_usage (id, cover_bytes, directory_bytes)
      SELECT 1,
        COALESCE(SUM(byte_size * (resource_type = 'coverImage')), 0),
        COALESCE(SUM(byte_size * (resource_type <> 'coverImage')), 0)
      FROM catalog_caches
    ''');
    await customStatement('''
      CREATE TRIGGER IF NOT EXISTS catalog_cache_usage_insert
      AFTER INSERT ON catalog_caches BEGIN
        UPDATE catalog_cache_usage SET
          cover_bytes = cover_bytes + NEW.byte_size * (NEW.resource_type = 'coverImage'),
          directory_bytes = directory_bytes + NEW.byte_size * (NEW.resource_type <> 'coverImage')
        WHERE id = 1;
      END
    ''');
    await customStatement('''
      CREATE TRIGGER IF NOT EXISTS catalog_cache_usage_update
      AFTER UPDATE OF byte_size, resource_type ON catalog_caches
      WHEN NEW.byte_size <> OLD.byte_size OR NEW.resource_type <> OLD.resource_type
      BEGIN
        UPDATE catalog_cache_usage SET
          cover_bytes = cover_bytes - OLD.byte_size * (OLD.resource_type = 'coverImage')
            + NEW.byte_size * (NEW.resource_type = 'coverImage'),
          directory_bytes = directory_bytes - OLD.byte_size * (OLD.resource_type <> 'coverImage')
            + NEW.byte_size * (NEW.resource_type <> 'coverImage')
        WHERE id = 1;
      END
    ''');
    await customStatement('''
      CREATE TRIGGER IF NOT EXISTS catalog_cache_usage_delete
      AFTER DELETE ON catalog_caches BEGIN
        UPDATE catalog_cache_usage SET
          cover_bytes = cover_bytes - OLD.byte_size * (OLD.resource_type = 'coverImage'),
          directory_bytes = directory_bytes - OLD.byte_size * (OLD.resource_type <> 'coverImage')
        WHERE id = 1;
      END
    ''');
  }
}
