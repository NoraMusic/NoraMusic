import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/data/database/dao/cache_dao.dart';
import 'package:noramusic/data/repositories/platform_cache_repository_impl.dart';
import 'package:noramusic/domain/repositories/platform_cache_repository.dart';
import 'package:noramusic/domain/services/platform_request_scheduler.dart';
import 'package:noramusic/infrastructure/network/pigeon_request_scheduler.dart';
import 'package:noramusic/infrastructure/persistence/persistence_providers.dart';

final platformRequestSchedulerProvider = Provider<PlatformRequestScheduler>(
  (ref) => PigeonRequestScheduler(),
);

final catalogCacheStoreProvider = Provider<CacheDao>(
  (ref) => CacheDao(ref.watch(appDatabaseProvider)),
);

final platformCacheRepositoryProvider = Provider<PlatformCacheRepository>((
  ref,
) {
  final repository = PlatformCacheRepositoryImpl(
    store: ref.watch(catalogCacheStoreProvider),
  );
  ref.onDispose(repository.dispose);
  return repository;
});

final catalogCacheStateProvider = StreamProvider.autoDispose
    .family<CacheSnapshot, String>(
      (ref, key) =>
          ref.watch(platformCacheRepositoryProvider).watchCacheState(key),
    );
