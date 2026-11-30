import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/core/platform/app_platform.dart';
import 'package:noramusic/data/database/dao/cache_dao.dart';
import 'package:noramusic/data/repositories/platform_cache_repository_impl.dart';
import 'package:noramusic/domain/repositories/platform_cache_repository.dart';
import 'package:noramusic/domain/services/platform_request_scheduler.dart';
import 'package:noramusic/infrastructure/network/pigeon_request_scheduler.dart';
import 'package:noramusic/infrastructure/network/local_request_scheduler.dart';
import 'package:noramusic/infrastructure/persistence/persistence_providers.dart';

/// 平台请求预算调度器：经 Pigeon 桥接到 Android 原生的请求预算引擎。
final platformRequestSchedulerProvider = Provider<PlatformRequestScheduler>((
  ref,
) {
  if (!isIOS) return PigeonRequestScheduler();
  final scheduler = LocalRequestScheduler();
  ref.onDispose(scheduler.close);
  return scheduler;
});

/// 目录 HTTP 缓存的 DAO，挂载在应用数据库上。
final catalogCacheStoreProvider = Provider<CacheDao>(
  (ref) => CacheDao(ref.watch(appDatabaseProvider)),
);

/// 目录缓存仓库；随容器一起释放底层资源。
final platformCacheRepositoryProvider = Provider<PlatformCacheRepository>((
  ref,
) {
  final repository = PlatformCacheRepositoryImpl(
    store: ref.watch(catalogCacheStoreProvider),
  );
  ref.onDispose(repository.dispose);
  return repository;
});

/// 按缓存 key 订阅条目状态的 autoDispose family 流。
final catalogCacheStateProvider = StreamProvider.autoDispose
    .family<CacheSnapshot, String>(
      (ref, key) =>
          ref.watch(platformCacheRepositoryProvider).watchCacheState(key),
    );
