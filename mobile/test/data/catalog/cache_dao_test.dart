import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/data/database/dao/cache_dao.dart';
import 'package:noramusic/data/repositories/platform_cache_repository_impl.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/repositories/platform_cache_repository.dart';
import 'package:noramusic/infrastructure/persistence/app_database.dart';

void main() {
  final date = DateTime.utc(2026);

  CacheEntry entry(
    String key,
    String body, {
    String etag = 'original',
    String resourceType = 'coverImage',
  }) => CacheEntry(
    key: key,
    platform: 'kw',
    adapterVersion: '1',
    resourceType: resourceType,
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
    final version = await reopened
        .customSelect('PRAGMA user_version')
        .getSingle();
    expect(version.read<int>('user_version'), reopened.schemaVersion);
  });

  test(
    'retires standalone lyric responses on upgrade and on later fetches',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'nora-lyric-cache',
      );
      addTearDown(() => directory.delete(recursive: true));
      final file = File('${directory.path}/catalog.sqlite');
      const resources = ['lyrics', 'lyricsSearch', 'translatedLyrics'];
      final cover = entry('cover', '封面');
      final legacy = AppDatabase.forTesting(NativeDatabase(file));
      try {
        final dao = CacheDao(legacy);
        await dao.write(cover);
        for (final resource in resources) {
          await dao.write(entry(resource, '旧版歌词', resourceType: resource));
        }
        await legacy.customStatement('PRAGMA user_version = 4');
      } finally {
        await legacy.close();
      }

      final database = AppDatabase.forTesting(NativeDatabase(file));
      addTearDown(database.close);
      final dao = CacheDao(database);
      final repository = PlatformCacheRepositoryImpl(store: dao);
      addTearDown(repository.dispose);
      expect((await dao.usage()).usedBytes, entrySize(cover));
      expect((await dao.read(cover.key))?.body, cover.body);
      for (final resource in resources) {
        expect(await dao.read(resource), isNull);
        final identity = CacheIdentity(
          platform: 'kw',
          adapterVersion: '1',
          resourceType: resource,
          parameters: const {'song': 'example'},
        );
        final scope = RequestScope(
          requestId: resource,
          generation: 0,
          deadline: DateTime.now().toUtc().add(const Duration(seconds: 10)),
          cancellation: CancellationSignal(),
        );
        final response = await repository.get(
          identity,
          scope: scope,
          validate: (_) {},
          load: (_, _) async =>
              CacheResponse(status: 200, body: '实时请求的歌词', headers: const {}),
        );
        expect(response.entry?.body, '实时请求的歌词');
        expect(await dao.read(repository.keyFor(identity)), isNull);
      }
    },
  );

  test('eviction prefers recent accesses over lifetime usage counts', () async {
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

    final stored = await (database.select(
      database.catalogCaches,
    )..where((table) => table.cacheKey.equals(refreshed.key))).getSingle();
    expect(stored.headersJson, jsonEncode(refreshed.headers));
    expect(stored.accessCount, 2);

    final usage = await dao.usage();
    expect(usage.usedBytes, entrySize(refreshed) + entrySize(cold));
    await dao.trimTo(entrySize(cold));

    final kept = await database.select(database.catalogCaches).getSingle();
    expect(kept.cacheKey, cold.key);
    expect(kept.body, cold.body);
    expect(
      kept.lastAccessedAt,
      date.add(const Duration(seconds: 2)).millisecondsSinceEpoch,
    );
    expect((await dao.usage()).usedBytes, entrySize(cold));
  });

  test(
    'stale search results use a conditional request and retain their body',
    () async {
      final database = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(database.close);
      var now = date;
      final cache = PlatformCacheRepositoryImpl(
        store: CacheDao(database),
        clock: () => now,
      );
      addTearDown(cache.dispose);
      final identity = CacheIdentity(
        platform: 'kw',
        adapterVersion: '1',
        resourceType: 'search',
        parameters: const {'query': 'test'},
      );
      final requests = <Map<String, String>>[];
      Future<CacheSnapshot> search() => cache.get(
        identity,
        scope: RequestScope(
          requestId: 'test',
          generation: 0,
          deadline: DateTime.now().toUtc().add(const Duration(seconds: 10)),
          cancellation: CancellationSignal(),
        ),
        validate: (body) => jsonDecode(body),
        load: (headers, _) async {
          requests.add(headers);
          return requests.length == 1
              ? CacheResponse(
                  status: 200,
                  body: '[]',
                  headers: {'etag': 'fixture'},
                )
              : CacheResponse(status: 304, headers: {'etag': 'fixture'});
        },
      );
      expect((await search()).entry?.body, '[]');
      now = now.add(const Duration(minutes: 14));
      await search();
      expect(requests, hasLength(1));
      now = now.add(const Duration(minutes: 1));
      expect(
        (await cache.watchCacheState(cache.keyFor(identity)).first).phase,
        CachePhase.stale,
      );
      final refreshed = await search();
      expect(refreshed.phase, CachePhase.fresh);
      expect(refreshed.entry?.body, '[]');
      expect(refreshed.entry?.expiresAt, now.add(const Duration(minutes: 15)));
      expect(requests.last['if-none-match'], 'fixture');
    },
  );
}
