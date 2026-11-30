import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/features/library/application/local_music.dart';
import 'package:noramusic/features/library/presentation/library_page.dart'
    show DownloadTaskStatus, libraryProvider;
import 'package:noramusic/features/player/application/audio_cache_providers.dart';

/// 可离线播放的歌曲，以及曲目已下载时的文件记录。
class OfflineTrack {
  const OfflineTrack(this.track, {this.file});

  final Track track;
  final LocalAudioFile? file;

  bool get hasLocalFile => file != null;
}

// 只在首次读取及曲库变化时安排自动扫描，手动停止扫描不触发重扫。
final _offlineLocalScanProvider = FutureProvider.autoDispose<void>((ref) {
  Future<void> ensureLoaded() => Future<void>.microtask(() async {
    if (!ref.mounted || ref.read(localMusicProvider).error != null) return;
    await ref.read(localMusicProvider.notifier).ensureLoaded();
  });

  ref.listen(libraryProvider, (_, _) => unawaited(ensureLoaded()));
  return ensureLoaded();
});

/// 合并已下载歌曲与播放缓存，并保留来源。
final offlineInventoryProvider = FutureProvider.autoDispose<List<OfflineTrack>>(
  (ref) async {
    ref.watch(libraryProvider);
    ref.watch(localMusicProvider.select((state) => state.files));
    final localReady = ref.watch(_offlineLocalScanProvider.future);
    final cache = ref.watch(audioFileCacheProvider);
    final subscription = cache.changes.stream.listen(
      (_) => ref.invalidateSelf(),
    );
    ref.onDispose(subscription.cancel);

    await localReady;
    if (!ref.mounted) return const [];

    final downloads = {
      for (final task in ref.read(libraryProvider.notifier).downloads)
        if (task.status == DownloadTaskStatus.completed && task.path != null)
          task.path!: task.track,
    };
    final localFiles = ref.read(localMusicProvider).files;
    final cached = await cache.cachedTracks();
    final tracks = <SongKey, OfflineTrack>{
      for (final track in cached) track.key: OfflineTrack(track),
      for (final file in localFiles)
        file.track.key: OfflineTrack(
          file.withDownloadMetadata(downloads[file.path]),
          file: file,
        ),
    };
    return tracks.values.toList()..sort(
      (a, b) =>
          a.track.title.toLowerCase().compareTo(b.track.title.toLowerCase()),
    );
  },
);

/// 供播放和曲库查询复用的离线曲目视图。
final offlineTracksProvider = FutureProvider.autoDispose<List<Track>>((
  ref,
) async {
  final entries = await ref.watch(offlineInventoryProvider.future);
  return [for (final entry in entries) entry.track];
});

/// 删除选中的离线副本，返回未能完成移除的歌曲数量。
final offlineTrackRemovalProvider =
    Provider<Future<int> Function(List<OfflineTrack>)>(
      (ref) => (entries) async {
        final repository = ref.read(localMusicRepositoryProvider);
        final local = ref.read(localMusicProvider.notifier);
        final library = ref.read(libraryProvider.notifier);
        final cache = ref.read(audioFileCacheProvider);
        final cachedKeys = <SongKey>{};
        var failures = 0;
        var removedLocalFile = false;

        for (final entry in entries) {
          final file = entry.file;
          if (file == null) {
            cachedKeys.add(entry.track.key);
            continue;
          }
          try {
            await repository.delete(file);
            if (file.origin == LocalAudioOrigin.download) {
              library.removeDownloadForPath(file.path);
              library.removeDownloadForTrack(file.track.key);
            }
            local.remove(file.path);
            removedLocalFile = true;
          } catch (_) {
            failures++;
          }
        }

        if (cachedKeys.isNotEmpty) {
          try {
            failures += (await cache.removeTracks(cachedKeys)).length;
          } catch (_) {
            failures += cachedKeys.length;
          }
        }
        if (removedLocalFile) await local.refresh();
        if (ref.mounted) ref.invalidate(offlineInventoryProvider);
        return failures;
      },
    );
