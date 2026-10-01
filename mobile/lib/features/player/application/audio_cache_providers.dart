import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/features/library/application/local_music.dart';
import 'package:noramusic/features/player/data/audio_file_cache.dart';
import 'package:noramusic/features/settings/presentation/settings_state.dart';
import 'package:noramusic/features/sources/application/source_diagnostics_providers.dart';
import 'package:noramusic/infrastructure/network/catalog_network_providers.dart';

final audioFileCacheProvider = Provider<AudioFileCache>((ref) {
  final cache = AudioFileCache(
    directory: ref.watch(localAudioDirectoriesProvider).cache,
    diagnostics: ref.watch(sourceDiagnosticsProvider),
  );
  ref.listen(settingsProvider.select((s) => s.autoCache), (_, enabled) {
    if (!enabled) cache.disableWrites();
  });
  final store = ref.watch(catalogCacheStoreProvider);
  cache.otherUsedBytes = () async => (await store.usage()).usedBytes;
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

final audioCacheUsageProvider = StreamProvider.autoDispose<int>((ref) async* {
  final cache = ref.watch(audioFileCacheProvider);
  yield await cache.usedBytes();
  await for (final _ in cache.changes.stream) {
    yield await cache.usedBytes();
  }
});
