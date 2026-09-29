import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/repositories/platform_cache_repository.dart';
import 'package:noramusic/domain/services/platform_request_scheduler.dart';
import 'package:noramusic/infrastructure/persistence/app_database.dart';

final class CacheUsage {
  const CacheUsage(this.usedBytes, this.maxBytes);
  final int usedBytes;
  final int maxBytes;
}

final class CacheDao implements PlatformCacheStore {
  CacheDao(this.db, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;
  final AppDatabase db;
  final DateTime Function() _clock;
  static const defaultMaxBytes = 4 * 1024 * 1024 * 1024;
  Future<void>? _initialized;

  Future<void> _ensureCapacity() => _initialized ??= db
      .transaction(_trim)
      .catchError((Object error, StackTrace stack) {
        _initialized = null;
        Error.throwWithStackTrace(error, stack);
      });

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
        // Version 2 entries remain usable even after their original HTTP TTL.
        expiresAt: DateTime.utc(9999),
      );
    });
  }

  @override
  Future<void> write(CacheEntry entry) => db.transaction(() async {
    final previous = await (db.select(
      db.catalogCaches,
    )..where((t) => t.cacheKey.equals(entry.key))).getSingleOrNull();
    final headersJson = jsonEncode(entry.headers);
    await db
        .into(db.catalogCaches)
        .insertOnConflictUpdate(
          CatalogCacheRow(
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
            byteSize:
                utf8.encode(entry.body).length +
                utf8.encode(headersJson).length,
            accessCount: previous?.accessCount ?? 1,
            lastAccessedAt: _clock().millisecondsSinceEpoch,
          ),
        );
    await _trim();
  });

  Selectable<QueryRow> _usageQuery() => db.customSelect(
    '''
    SELECT COALESCE(SUM(byte_size), 0) AS used_bytes,
      COALESCE((SELECT max_bytes FROM cache_settings WHERE id = 1), $defaultMaxBytes)
        AS max_bytes
    FROM catalog_caches
  ''',
    readsFrom: {db.catalogCaches, db.cacheSettings},
  );

  CacheUsage _usage(QueryRow row) =>
      CacheUsage(row.read<int>('used_bytes'), row.read<int>('max_bytes'));

  Future<CacheUsage> usage() async => _usage(await _usageQuery().getSingle());
  Stream<CacheUsage> watchUsage() async* {
    await _ensureCapacity();
    yield* _usageQuery().watchSingle().map(_usage);
  }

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

  @override
  Future<void> clear(RequestScope scope) => db.transaction(() async {
    final lifetime = RequestLifetime(scope)..check();
    await db.delete(db.catalogCaches).go();
    lifetime.check();
  });

  Future<void> trimTo(int bytes) =>
      db.transaction(() => _trim(targetBytes: bytes));

  Future<void> _trim({int? targetBytes}) async {
    final current = await usage();
    if (targetBytes == null && current.usedBytes * 10 < current.maxBytes * 9) {
      return;
    }
    final target = targetBytes ?? current.maxBytes ~/ 2;
    var remaining = current.usedBytes;
    // Select metadata only: a cleanup must not read all image payloads into RAM.
    final candidates = await db.customSelect('''
      SELECT cache_key, byte_size FROM catalog_caches
      ORDER BY access_count ASC, last_accessed_at ASC, cache_key ASC
    ''').get();
    for (final row in candidates) {
      if (remaining <= target) break;
      await remove(row.read<String>('cache_key'));
      remaining -= row.read<int>('byte_size');
    }
  }

  @override
  Future<void> remove(String key) => (db.delete(
    db.catalogCaches,
  )..where((t) => t.cacheKey.equals(key))).go().then((_) {});
}
