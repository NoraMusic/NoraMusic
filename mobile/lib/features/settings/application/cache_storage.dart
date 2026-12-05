import 'package:flutter/painting.dart';
import 'package:noramusic/features/player/application/audio_cache_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/data/database/dao/cache_dao.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/services/platform_request_scheduler.dart';
import 'package:noramusic/features/catalog/application/catalog_playlist_categories.dart';
import 'package:noramusic/infrastructure/network/catalog_network_providers.dart';

/// 缓存容量上限的可选档位：显示标签（如 "512MB"）到字节数的映射，
/// 供设置页下拉选择与持久化时按标签存取。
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

/// 目录缓存用量流的 provider；页面离开即自动释放订阅。
final cacheUsageProvider = StreamProvider.autoDispose<CacheUsage>(
  (ref) => ref.watch(catalogCacheStoreProvider).watchUsage(),
);

/// 缓存维护（改上限/清理）任务的 Notifier provider，随页面自动释放。
final cacheMaintenanceProvider =
    NotifierProvider.autoDispose<CacheMaintenance, AsyncValue<void>>(
      CacheMaintenance.new,
    );

/// 缓存维护执行器：串行执行"设置上限、清理音频、清理全部"等操作，
/// 以 AsyncValue 状态驱动设置页的加载/错误/重试 UI。
class CacheMaintenance extends Notifier<AsyncValue<void>> {
  /// 当前操作的取消信号；provider 销毁时用它中断进行中的任务。
  CancellationSignal? _cancel;
  /// 最近一次执行的动作，用于失败后 retry 原样重放。
  Future<void> Function(RequestScope)? _lastAction;

  /// 初始化为成功空态，并注册销毁时的取消回调。
  @override
  AsyncValue<void> build() {
    ref.onDispose(() => _cancel?.cancel());
    return const AsyncData(null);
  }

  /// 按标签设置缓存上限；同步收紧目录缓存后，把同一上限传给音频文件
  /// 缓存并立即裁剪，保证两类缓存的容量口径一致。
  Future<void> setLimit(String label) => _run((scope) async {
    final store = ref.read(catalogCacheStoreProvider);
    await store.setLimit(cacheLimits[label]!, scope);
    final usage = await store.usage();
    final audio = ref.read(audioFileCacheProvider);
    audio.maxBytes = usage.maxBytes;
    await audio.trim();
  });

  /// 仅清空音频文件缓存，不动目录缓存。
  Future<void> clearAudio() =>
      _run((_) => ref.read(audioFileCacheProvider).clear());

  /// 清空平台目录缓存，同时清掉内存中的分类封面地址和图片缓存。
  Future<void> clear() => _run((scope) async {
    final container = ref.container;
    await ref.read(platformCacheRepositoryProvider).clear(scope);
    container.invalidate(categoryCoverProvider, asReload: true);
    PaintingBinding.instance.imageCache.clear();
  });

  /// 重放最近一次失败的操作；没有历史操作时不做任何事。
  Future<void> retry() async {
    final action = _lastAction;
    if (action != null) await _run(action);
  }

  /// 统一执行入口：拒绝并发任务，构造带 30 秒截止时间的请求作用域，
  /// 并在取消或销毁后丢弃结果，防止过期任务污染状态。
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
