import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/data/database/dao/cache_dao.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/repositories/platform_cache_repository.dart';
import 'package:noramusic/infrastructure/persistence/app_database.dart';

RequestScope _scope() => RequestScope(
  requestId: 'cache-test',
  generation: 0,
  cancellation: CancellationSignal(),
  deadline: DateTime.now().toUtc().add(const Duration(seconds: 10)),
);

CacheEntry _entry(String key, {int size = 100}) => CacheEntry(
  key: key,
  platform: 'kw',
  adapterVersion: '1',
  resourceType: 'coverImage',
  varyFingerprint: '',
  body: 'x' * (size - 2),
  headers: const {},
  fetchedAt: DateTime.utc(2020),
  lastValidatedAt: DateTime.utc(2020),
  expiresAt: DateTime.utc(2020, 1, 2),
);

void main() {
  late AppDatabase db;
  late CacheDao store;
  late DateTime now;
  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    now = DateTime.utc(2026);
    store = CacheDao(db, clock: () => now);
  });
  tearDown(() => db.close());

  test('fresh cache uses a 4GB limit', () async {
    expect((await store.usage()).maxBytes, 4 * 1024 * 1024 * 1024);
  });

  test(
    '89% retained; 90% evicts low frequency then oldest down to 50%',
    () async {
      await store.setLimit(1000, _scope());
      for (var i = 0; i < 8; i++) {
        await store.write(_entry('$i'));
        now = now.add(const Duration(seconds: 1));
      }
      await store.read('0'); // Oldest entry is popular and must survive.
      await store.read('0');
      await store.write(_entry('small', size: 90));
      expect((await store.usage()).usedBytes, 890);
      await store.write(_entry('trigger', size: 10));
      expect((await store.usage()).usedBytes, 500);
      final keys = (await db.select(db.catalogCaches).get()).map(
        (e) => e.cacheKey,
      );
      expect(keys, containsAll(['0', '5', '6', '7', 'small', 'trigger']));
      expect(keys, isNot(contains('1')));
      expect((await store.read('0'))!.expiresAt, DateTime.utc(9999));
    },
  );

  test(
    'shrinking limit trims immediately; cancelled setting rolls back',
    () async {
      for (var i = 0; i < 9; i++) {
        await store.write(_entry('$i'));
      }
      final cancelled = _scope()..cancellation.cancel();
      await expectLater(store.setLimit(1000, cancelled), throwsA(anything));
      expect((await store.usage()).maxBytes, CacheDao.defaultMaxBytes);
      await store.setLimit(1000, _scope());
      expect((await store.usage()).usedBytes, 500);
      await store.clear(_scope());
      expect((await store.usage()).usedBytes, 0);
      expect((await store.usage()).maxBytes, 1000);
    },
  );

  test('oversized entry cannot leave cache above its target', () async {
    await store.setLimit(1000, _scope());
    await store.write(_entry('oversized', size: 2000));
    expect((await store.usage()).usedBytes, 0);
  });

  test(
    'first read after restart trims an already full persistent cache',
    () async {
      await store.setLimit(1000, _scope());
      for (var i = 0; i < 8; i++) {
        await store.write(_entry('$i'));
      }
      await db.customStatement(
        'UPDATE cache_settings SET max_bytes = 800 WHERE id = 1',
      );
      final restarted = CacheDao(db);
      final usage = await restarted.watchUsage().first;
      expect(usage.usedBytes, 400);
    },
  );

  test('limit and access metadata survive reopening', () async {
    final directory = await Directory.systemTemp.createTemp('cache-capacity-');
    final file = File('${directory.path}/cache.sqlite');
    final first = AppDatabase.forTesting(NativeDatabase(file));
    final dao = CacheDao(first);
    await dao.setLimit(2048, _scope());
    await dao.write(_entry('retained'));
    await dao.read('retained');
    await first.close();
    final second = AppDatabase.forTesting(NativeDatabase(file));
    try {
      expect((await CacheDao(second).usage()).maxBytes, 2048);
      final row = (await second.select(second.catalogCaches).get()).single;
      expect(row.accessCount, 2);
      expect(row.lastAccessedAt, greaterThan(0));
      expect(row.byteSize, 100);
      expect(
        (await second.customSelect('PRAGMA auto_vacuum').getSingle()).read<int>(
          'auto_vacuum',
        ),
        1,
      );
    } finally {
      await second.close();
      await directory.delete(recursive: true);
    }
  });
}
