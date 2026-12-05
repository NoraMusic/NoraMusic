import 'dart:convert';
import 'dart:math';

import 'package:drift/drift.dart';
import 'package:noramusic/core/services/cache_limits.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/repositories/platform_cache_repository.dart';
import 'package:noramusic/domain/services/platform_request_scheduler.dart';
import 'package:noramusic/infrastructure/persistence/app_database.dart';

/// 目录缓存的空间占用快照：已用字节与上限字节。
final class CacheUsage {
  /// 以当前用量与上限构造只读快照。
  const CacheUsage(this.usedBytes, this.maxBytes);
  final int usedBytes;
  final int maxBytes;
}

/// 平台目录缓存的 Drift DAO：读写条目、维护 LRU 用量并强制执行容量上限。
final class CacheDao implements PlatformCacheStore {
  /// 绑定主数据库；[clock] 可注入以便测试时间行为。
  CacheDao(this.db, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;
  final AppDatabase db;
  final DateTime Function() _clock;
  static const defaultMaxBytes = 4 * 1024 * 1024 * 1024;
  static const _coverMaxBytes = 192 * 1024 * 1024;
  static const _directoryMaxBytes = 64 * 1024 * 1024;
  static const _evictionBatchSize = 256;
  Future<void>? _initialized;

  /// 首次使用时在事务中执行一次容量修剪；失败则重置以便下次重试，
  /// 并发调用共享同一 Future，避免重复修剪。
  Future<void> _ensureCapacity() => _initialized ??= db
      .transaction(_trim)
      .catchError((Object error, StackTrace stack) {
        _initialized = null;
        Error.throwWithStackTrace(error, stack);
      });

  /// 读取缓存条目并更新访问计数与时间戳（LRU 依据）。
  @override
  Future<CacheEntry?> read(String key) async {
    await _ensureCapacity();
    return db.transaction(() async {
      final row = await (db.select(
        db.catalogCaches,
      )..where((t) => t.cacheKey.equals(key))).getSingleOrNull();
      if (row == null) return null;
      await (db.update(
        db.catalogCaches,
      )..where((t) => t.cacheKey.equals(key))).write(
        CatalogCachesCompanion(
          accessCount: Value(row.accessCount + 1),
          lastAccessedAt: Value(_clock().millisecondsSinceEpoch),
        ),
      );
      return CacheEntry(
        key: row.cacheKey,
        platform: row.platformCode,
        adapterVersion: row.adapterVersion,
        resourceType: row.resourceType,
        varyFingerprint: row.varyFingerprint,
        body: row.body,
        headers: Map<String, String>.from(jsonDecode(row.headersJson) as Map),
        fetchedAt: DateTime.fromMillisecondsSinceEpoch(
          row.fetchedAt,
          isUtc: true,
        ),
        lastValidatedAt: DateTime.fromMillisecondsSinceEpoch(
          row.lastValidatedAt,
          isUtc: true,
        ),
        expiresAt: DateTime.fromMillisecondsSinceEpoch(
          row.expiresAt,
          isUtc: true,
        ),
      );
    });
  }

  /// 写入或覆盖条目（保留原访问计数），随后按容量修剪。
  @override
  Future<void> write(CacheEntry entry) => db.transaction(() async {
    final headersJson = jsonEncode(entry.headers);
    await db
        .into(db.catalogCaches)
        .insert(
          CatalogCachesCompanion.insert(
            cacheKey: entry.key,
            platformCode: entry.platform,
            adapterVersion: entry.adapterVersion,
            resourceType: entry.resourceType,
            varyFingerprint: entry.varyFingerprint,
            body: entry.body,
            headersJson: headersJson,
            fetchedAt: entry.fetchedAt.millisecondsSinceEpoch,
            lastValidatedAt: entry.lastValidatedAt.millisecondsSinceEpoch,
            expiresAt: entry.expiresAt.millisecondsSinceEpoch,
            byteSize: Value(
              utf8.encode(entry.body).length + utf8.encode(headersJson).length,
            ),
            lastAccessedAt: Value(_clock().millisecondsSinceEpoch),
          ),
          onConflict: DoUpdate.withExcluded(
            (_, incoming) => CatalogCachesCompanion.custom(
              platformCode: incoming.platformCode,
              adapterVersion: incoming.adapterVersion,
              resourceType: incoming.resourceType,
              varyFingerprint: incoming.varyFingerprint,
              body: incoming.body,
              headersJson: incoming.headersJson,
              fetchedAt: incoming.fetchedAt,
              lastValidatedAt: incoming.lastValidatedAt,
              expiresAt: incoming.expiresAt,
              byteSize: incoming.byteSize,
              lastAccessedAt: incoming.lastAccessedAt,
            ),
          ),
        );
    await _trim(covers: entry.resourceType == 'coverImage');
  });

  /// 当前总用量、分组用量和上限（未设置时用默认 4 GiB）。
  Selectable<QueryRow> _usageQuery() => db.customSelect(
    '''
    SELECT cover_bytes + directory_bytes AS used_bytes, cover_bytes, directory_bytes,
      COALESCE((SELECT max_bytes FROM cache_settings WHERE id = 1), $defaultMaxBytes)
        AS max_bytes
    FROM catalog_cache_usage WHERE id = 1
  ''',
    // 汇总表随缓存条目在同一事务内更新，订阅条目的变更即可刷新用量。
    readsFrom: {db.catalogCaches, db.cacheSettings},
  );

  /// 把聚合行转成 [CacheUsage] 值对象。
  CacheUsage _usage(QueryRow row) =>
      CacheUsage(row.read<int>('used_bytes'), row.read<int>('max_bytes'));

  /// 一次性读取当前缓存用量。
  Future<CacheUsage> usage() async => _usage(await _usageQuery().getSingle());

  /// 订阅用量变化，供设置页实时展示。
  Stream<CacheUsage> watchUsage() async* {
    await _ensureCapacity();
    yield* _usageQuery()
        .watchSingle()
        .map(_usage)
        .distinct(
          (a, b) => a.usedBytes == b.usedBytes && a.maxBytes == b.maxBytes,
        );
  }

  /// 修改容量上限并立即修剪；前后各查一次 [scope] 以响应取消。
  Future<void> setLimit(int bytes, RequestScope scope) =>
      db.transaction(() async {
        if (bytes <= 0) throw ArgumentError.value(bytes, 'bytes');
        final lifetime = RequestLifetime(scope)..check();
        await db
            .into(db.cacheSettings)
            .insertOnConflictUpdate(CacheSetting(id: 1, maxBytes: bytes));
        await _trim();
        lifetime.check();
      });

  /// 清空全部目录缓存，删除前后检查取消信号。
  @override
  Future<void> clear(RequestScope scope) => db.transaction(() async {
    final lifetime = RequestLifetime(scope)..check();
    await db.delete(db.catalogCaches).go();
    lifetime.check();
  });

  /// 把缓存修剪到指定字节数以内。
  Future<void> trimTo(int bytes) =>
      db.transaction(() => _trim(targetBytes: bytes));

  /// 按最近访问时间回收，正常情况下使用高低水位减少频繁清理。
  Future<void> _trim({int? targetBytes, bool? covers}) async {
    final totals = await _usageQuery().getSingle();
    final current = _usage(totals);
    if (targetBytes != null) {
      await _evict(current.usedBytes, targetBytes);
      return;
    }
    var used = current.usedBytes;
    for (final images in covers == null ? [true, false] : [covers]) {
      final filter = images
          ? "resource_type = 'coverImage'"
          : "resource_type != 'coverImage'";
      final limit = min(
        current.maxBytes,
        images ? _coverMaxBytes : _directoryMaxBytes,
      );
      final bytes = totals.read<int>(
        images ? 'cover_bytes' : 'directory_bytes',
      );
      if (CacheWatermarks.shouldTrim(bytes, limit)) {
        used -= await _evict(
          bytes,
          CacheWatermarks.target(limit),
          filter: filter,
        );
      }
    }
    if (CacheWatermarks.shouldTrim(used, current.maxBytes)) {
      await _evict(used, CacheWatermarks.target(current.maxBytes));
    }
  }

  Future<int> _evict(int used, int target, {String? filter}) async {
    var remaining = used;
    ({int accessedAt, String key})? cursor;
    // 只读一批元数据，再一起删除，避免读取正文或逐条往返数据库。
    while (remaining > target) {
      final conditions = [
        ?filter,
        if (cursor != null) '(last_accessed_at, cache_key) > (?, ?)',
      ];
      final candidates = await db
          .customSelect(
            '''
          SELECT cache_key, byte_size, last_accessed_at FROM catalog_caches
          ${conditions.isEmpty ? '' : 'WHERE ${conditions.join(' AND ')}'}
          ORDER BY last_accessed_at ASC, cache_key ASC
          LIMIT $_evictionBatchSize
        ''',
            variables: [
              if (cursor != null) ...[
                Variable(cursor.accessedAt),
                Variable(cursor.key),
              ],
            ],
          )
          .get();
      if (candidates.isEmpty) break;
      final keys = <String>[];
      for (final row in candidates) {
        if (remaining <= target) break;
        keys.add(row.read<String>('cache_key'));
        remaining -= row.read<int>('byte_size');
      }
      await (db.delete(
        db.catalogCaches,
      )..where((table) => table.cacheKey.isIn(keys))).go();
      final last = candidates.last;
      cursor = (
        accessedAt: last.read<int>('last_accessed_at'),
        key: last.read<String>('cache_key'),
      );
    }
    return used - remaining;
  }

  /// 按 key 删除单条缓存。
  @override
  Future<void> remove(String key) => (db.delete(
    db.catalogCaches,
  )..where((t) => t.cacheKey.equals(key))).go().then((_) {});
}
