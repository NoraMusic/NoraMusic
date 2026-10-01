import 'dart:io';

import 'package:noramusic/features/player/data/audio_file_cache.dart';
import 'package:noramusic/features/player/application/audio_cache_providers.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/repositories/platform_cache_repository.dart';
import 'package:noramusic/features/settings/application/cache_storage.dart';
import 'package:noramusic/infrastructure/network/catalog_network_providers.dart';
import 'package:noramusic/infrastructure/persistence/app_database.dart';
import 'package:noramusic/infrastructure/persistence/persistence_providers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'storage actions persist limits and clear only ordinary cache',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'nora-storage-test',
      );
      final audioCache = AudioFileCache(
        directory: () async => directory,
        validate: (_, _) async {},
      );
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          audioFileCacheProvider.overrideWithValue(audioCache),
        ],
      );
      final sub = container.listen(cacheMaintenanceProvider, (_, _) {});
      try {
        await db.customStatement('''
        INSERT INTO source_records (id, display_name, script_version, script_sha256,
          script_file_name, import_type, imported_at, runtime_status)
        VALUES ('source', 'fixture', '1', 'hash', 'fixture.js', 'localFile', 1, 'imported')
      ''');
        final controller = container.read(cacheMaintenanceProvider.notifier);
        for (final entry in cacheLimits.entries) {
          await controller.setLimit(entry.key);
          expect(container.read(cacheMaintenanceProvider).hasError, isFalse);
          expect(
            (await container.read(catalogCacheStoreProvider).usage()).maxBytes,
            entry.value,
          );
          expect(audioCache.maxBytes, entry.value);
        }
        final scope = RequestScope(
          requestId: 'seed',
          generation: 0,
          cancellation: CancellationSignal(),
          deadline: DateTime.now().toUtc().add(const Duration(seconds: 10)),
        );
        await container
            .read(platformCacheRepositoryProvider)
            .get(
              CacheIdentity(
                platform: 'kw',
                adapterVersion: '1',
                resourceType: 'json',
                parameters: {},
              ),
              scope: scope,
              validate: (_) {},
              load: (_, _) async =>
                  CacheResponse(status: 200, headers: {}, body: '{}'),
            );
        expect(
          (await container.read(catalogCacheStoreProvider).usage()).usedBytes,
          greaterThan(0),
        );
        await controller.clear();
        expect(container.read(cacheMaintenanceProvider).hasError, isFalse);
        expect(
          (await container.read(catalogCacheStoreProvider).usage()).usedBytes,
          0,
        );
        expect((await db.select(db.sourceRecords).get()).single.id, 'source');
      } finally {
        sub.close();
        container.dispose();
        await db.close();
        await directory.delete(recursive: true);
      }
    },
  );
}
