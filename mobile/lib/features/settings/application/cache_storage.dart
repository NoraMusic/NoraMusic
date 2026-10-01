import 'package:flutter/painting.dart';
import 'package:noramusic/features/player/application/audio_cache_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/data/database/dao/cache_dao.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/services/platform_request_scheduler.dart';
import 'package:noramusic/infrastructure/network/catalog_network_providers.dart';

const cacheLimits = {
  '512MB': 512 * 1024 * 1024,
  '1GB': 1024 * 1024 * 1024,
  '2GB': 2 * 1024 * 1024 * 1024,
  '4GB': 4 * 1024 * 1024 * 1024,
  '8GB': 8 * 1024 * 1024 * 1024,
  '10GB': 10 * 1024 * 1024 * 1024,
  '16GB': 16 * 1024 * 1024 * 1024,
  '20GB': 20 * 1024 * 1024 * 1024,
  '30GB': 30 * 1024 * 1024 * 1024,
};

final cacheUsageProvider = StreamProvider.autoDispose<CacheUsage>(
  (ref) => ref.watch(catalogCacheStoreProvider).watchUsage(),
);

final cacheMaintenanceProvider =
    NotifierProvider.autoDispose<CacheMaintenance, AsyncValue<void>>(
      CacheMaintenance.new,
    );

class CacheMaintenance extends Notifier<AsyncValue<void>> {
  CancellationSignal? _cancel;
  Future<void> Function(RequestScope)? _lastAction;

  @override
  AsyncValue<void> build() {
    ref.onDispose(() => _cancel?.cancel());
    return const AsyncData(null);
  }

  Future<void> setLimit(String label) => _run((scope) async {
    final store = ref.read(catalogCacheStoreProvider);
    await store.setLimit(cacheLimits[label]!, scope);
    final usage = await store.usage();
    final audio = ref.read(audioFileCacheProvider);
    audio.maxBytes = usage.maxBytes;
    await audio.trim();
  });

  Future<void> clearAudio() =>
      _run((_) => ref.read(audioFileCacheProvider).clear());

  Future<void> clear() => _run((scope) async {
    await ref.read(platformCacheRepositoryProvider).clear(scope);
    PaintingBinding.instance.imageCache.clear();
  });

  Future<void> retry() async {
    final action = _lastAction;
    if (action != null) await _run(action);
  }

  Future<void> _run(Future<void> Function(RequestScope) action) async {
    if (state.isLoading) return;
    _lastAction = action;
    final cancel = _cancel = CancellationSignal();
    final scope = RequestScope(
      requestId: 'cache-maintenance',
      generation: 0,
      deadline: DateTime.now().toUtc().add(const Duration(seconds: 30)),
      cancellation: cancel,
    );
    state = const AsyncLoading();
    try {
      await RequestLifetime(scope).wait(action(scope));
      if (ref.mounted && !cancel.isCancelled) state = const AsyncData(null);
    } catch (error, stack) {
      if (ref.mounted && !cancel.isCancelled) state = AsyncError(error, stack);
    } finally {
      cancel.cancel();
    }
  }
}
