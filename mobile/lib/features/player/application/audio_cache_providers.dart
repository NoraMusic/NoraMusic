import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/features/library/application/local_music.dart';
import 'package:noramusic/features/player/data/audio_file_cache.dart';
import 'package:noramusic/features/settings/presentation/settings_state.dart';
import 'package:noramusic/features/sources/application/source_diagnostics_providers.dart';
import 'package:noramusic/infrastructure/network/catalog_network_providers.dart';

/// 全局音频文件缓存实例。
///
/// 组合缓存目录与来源诊断,监听自动缓存开关(关闭后停止写入),
/// 并把目录缓存的用量作为"其他已用字节"并入配额;用量变化时触发裁剪,
/// provider 销毁时取消监听、禁用写入。
final audioFileCacheProvider = Provider<AudioFileCache>((ref) {
  final cache = AudioFileCache(
    directory: ref.watch(localAudioDirectoriesProvider).cache,
    diagnostics: ref.watch(sourceDiagnosticsProvider),
    readAvailableBytes: () =>
        const MethodChannel('noramusic/audio_cache')
            .invokeMethod<int>('availableBytes')
            .timeout(const Duration(milliseconds: 500), onTimeout: () => null),
  );
  ref.listen(settingsProvider.select((s) => s.autoCache), (_, enabled) {
    if (!enabled) cache.disableWrites();
  });
  final store = ref.watch(catalogCacheStoreProvider);
  cache.otherUsedBytes = () async {
    final usage = await store.usage();
    cache.maxBytes = usage.maxBytes;
    return usage.usedBytes;
  };
  cache.trimOtherCache = store.trimTo;
  final subscription = store.watchUsage().listen((usage) {
    cache.maxBytes = usage.maxBytes;
    unawaited(cache.trim().catchError((Object _) {}));
  });
  unawaited(cache.cleanupInterrupted().catchError((Object _) {}));
  ref.onDispose(() {
    subscription.cancel();
    cache.disableWrites();
  });
  return cache;
});

/// 音频缓存已用字节数:先给出当前值,之后每次缓存变更时重新统计。
final audioCacheUsageProvider = StreamProvider.autoDispose<int>((ref) async* {
  final cache = ref.watch(audioFileCacheProvider);
  yield await cache.usedBytes();
  await for (final _ in cache.changes.stream) {
    yield await cache.usedBytes();
  }
});
