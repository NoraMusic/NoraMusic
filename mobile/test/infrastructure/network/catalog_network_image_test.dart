import 'dart:async';
import 'dart:convert';
import 'dart:ui' as ui;

import 'package:drift/native.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/data/database/dao/cache_dao.dart';
import 'package:noramusic/data/repositories/platform_cache_repository_impl.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/repositories/platform_cache_repository.dart';
import 'package:noramusic/domain/services/platform_request_scheduler.dart';
import 'package:noramusic/infrastructure/network/catalog_network_image.dart';
import 'package:noramusic/infrastructure/persistence/app_database.dart';

class _OfflineScheduler implements PlatformRequestScheduler {
  int calls = 0;
  @override
  Future<RequestTicket> acquire({
    required String platform,
    required Uri uri,
    required RequestScope scope,
    RequestPriority priority = RequestPriority.user,
    RequestBudgetLane lane = RequestBudgetLane.music,
  }) async {
    calls++;
    throw StateError('offline');
  }

  @override
  Future<void> coolDown({
    required String platform,
    required Uri uri,
    required Duration duration,
  }) async {}
}

void main() {
  testWidgets('persisted cover decodes offline after Flutter memory eviction', (
    tester,
  ) async {
    await tester.runAsync(() async {
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      final store = CacheDao(db);
      final cache = PlatformCacheRepositoryImpl(store: store);
      final scheduler = _OfflineScheduler();
      final uri = Uri.parse('https://cover.example/image.png');
      final pixels = await createTestImage(width: 8, height: 8);
      final bytes = (await pixels.toByteData(format: ui.ImageByteFormat.png))!;
      pixels.dispose();
      final identity = CacheIdentity(
        platform: 'kw',
        adapterVersion: '1',
        resourceType: 'coverImage',
        parameters: {'url': uri.toString()},
        varyFingerprint: CatalogNetworkImage.userAgent,
      );
      await store.write(
        CacheEntry(
          key: cache.keyFor(identity),
          platform: 'kw',
          adapterVersion: '1',
          resourceType: 'coverImage',
          varyFingerprint: identity.varyFingerprint,
          body: base64Encode(bytes.buffer.asUint8List()),
          headers: const {},
          fetchedAt: DateTime.utc(2020),
          lastValidatedAt: DateTime.utc(2020),
          expiresAt: DateTime.utc(2020, 1, 2),
        ),
      );
      final provider = CatalogNetworkImage(
        uri: uri,
        platform: 'kw',
        scheduler: scheduler,
        cache: cache,
      );
      try {
        for (var i = 0; i < 2; i++) {
          final loaded = Completer<ImageInfo>();
          final stream = provider.resolve(ImageConfiguration.empty);
          final listener = ImageStreamListener(
            (image, _) => loaded.complete(image),
            onError: (Object error, StackTrace? stack) =>
                loaded.completeError(error, stack),
          );
          stream.addListener(listener);
          final image = await loaded.future.timeout(const Duration(seconds: 5));
          expect(image.image.width, 8);
          image.dispose();
          stream.removeListener(listener);
          await provider.evict();
        }
        expect(scheduler.calls, 0);
        final row = (await db.select(db.catalogCaches).get()).single;
        expect(row.accessCount, 3);
      } finally {
        await cache.dispose();
        await db.close();
      }
    });
  });
}
