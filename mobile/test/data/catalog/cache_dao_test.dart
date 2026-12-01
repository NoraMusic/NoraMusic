import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/data/database/dao/cache_dao.dart';
import 'package:noramusic/domain/repositories/platform_cache_repository.dart';
import 'package:noramusic/infrastructure/persistence/app_database.dart';

void main() {
  final date = DateTime.utc(2026);

  CacheEntry entry(String key, String body, {String etag = 'original'}) =>
      CacheEntry(
        key: key,
        platform: 'kw',
        adapterVersion: '1',
        resourceType: 'coverImage',
        varyFingerprint: 'test',
        body: body,
        headers: {'etag': etag},
        fetchedAt: date,
        lastValidatedAt: date,
        expiresAt: date.add(const Duration(days: 1)),
      );

  int entrySize(CacheEntry entry) =>
      utf8.encode(entry.body).length +
      utf8.encode(jsonEncode(entry.headers)).length;

  test('version 3 catalog cache gains a covering index on upgrade', () async {
    final directory = await Directory.systemTemp.createTemp('nora-cache-test');
    addTearDown(() => directory.delete(recursive: true));
    final file = File('${directory.path}/catalog.sqlite');
    final cached = entry('art', '封面数据');

    final v3 = AppDatabase.forTesting(NativeDatabase(file));
    try {
      await CacheDao(v3).write(cached);
      // The index is the only schema change from version 3.
      await v3.customStatement('DROP INDEX catalog_caches_byte_size_idx');
      await v3.customStatement('PRAGMA user_version = 3');
    } finally {
      await v3.close();
    }

    final upgraded = AppDatabase.forTesting(NativeDatabase(file));
    addTearDown(upgraded.close);
    final dao = CacheDao(upgraded);
    final plan = await upgraded.customSelect('''
      EXPLAIN QUERY PLAN SELECT SUM(byte_size) FROM catalog_caches
    ''').get();
    expect(
      plan.map((row) => row.read<String>('detail')).join('\n'),
      contains('COVERING INDEX catalog_caches_byte_size_idx'),
    );
    expect((await dao.usage()).usedBytes, entrySize(cached));
    expect((await dao.read(cached.key))?.body, cached.body);
  });

  test('catalog cache upgrade can retry after the index was created', () async {
    final directory = await Directory.systemTemp.createTemp('nora-cache-retry');
    addTearDown(() => directory.delete(recursive: true));
    final file = File('${directory.path}/catalog.sqlite');
    final interrupted = AppDatabase.forTesting(NativeDatabase(file));
    try {
      await CacheDao(interrupted).write(entry('art', '封面数据'));
      await interrupted.customStatement('PRAGMA user_version = 3');
    } finally {
      await interrupted.close();
    }

    final reopened = AppDatabase.forTesting(NativeDatabase(file));
    addTearDown(reopened.close);
    expect((await CacheDao(reopened).read('art'))?.body, '封面数据');
    final version = await reopened.customSelect('PRAGMA user_version').getSingle();
    expect(version.read<int>('user_version'), 4);
  });

  test('overwriting cached content preserves its eviction priority', () async {
    final database = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(database.close);
    var now = date;
    final dao = CacheDao(database, clock: () => now);

    await dao.write(entry('hot', '旧封面'));
    await dao.read('hot');
    now = now.add(const Duration(seconds: 1));
    final refreshed = entry('hot', '更新后的封面', etag: 'refreshed');
    await dao.write(refreshed);
    now = now.add(const Duration(seconds: 1));
    final cold = entry('cold', '较新但未访问的封面');
    await dao.write(cold);

    final usage = await dao.usage();
    expect(usage.usedBytes, entrySize(refreshed) + entrySize(cold));
    await dao.trimTo(entrySize(refreshed));

    final kept = await database.select(database.catalogCaches).getSingle();
    expect(kept.cacheKey, refreshed.key);
    expect(kept.body, refreshed.body);
    expect(kept.headersJson, jsonEncode(refreshed.headers));
    expect(kept.accessCount, 2);
    expect(
      kept.lastAccessedAt,
      date.add(const Duration(seconds: 1)).millisecondsSinceEpoch,
    );
    expect((await dao.usage()).usedBytes, entrySize(refreshed));
  });
}
