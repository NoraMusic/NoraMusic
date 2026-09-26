import 'dart:convert';

import 'package:noramusic/domain/repositories/platform_cache_repository.dart';
import 'package:noramusic/infrastructure/persistence/app_database.dart';

final class CacheDao implements PlatformCacheStore {
  CacheDao(this.db);
  final AppDatabase db;

  @override
  Future<CacheEntry?> read(String key) async {
    final row = await (db.select(
      db.catalogCaches,
    )..where((t) => t.cacheKey.equals(key))).getSingleOrNull();
    if (row == null) return null;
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
  }

  @override
  Future<void> write(CacheEntry entry) => db
      .into(db.catalogCaches)
      .insertOnConflictUpdate(
        CatalogCacheRow(
          cacheKey: entry.key,
          platformCode: entry.platform,
          adapterVersion: entry.adapterVersion,
          resourceType: entry.resourceType,
          varyFingerprint: entry.varyFingerprint,
          body: entry.body,
          headersJson: jsonEncode(entry.headers),
          fetchedAt: entry.fetchedAt.millisecondsSinceEpoch,
          lastValidatedAt: entry.lastValidatedAt.millisecondsSinceEpoch,
          expiresAt: entry.expiresAt.millisecondsSinceEpoch,
        ),
      )
      .then((_) {});

  @override
  Future<void> remove(String key) => (db.delete(
    db.catalogCaches,
  )..where((t) => t.cacheKey.equals(key))).go().then((_) {});
}
