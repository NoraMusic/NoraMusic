import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/features/player/domain/playback_queue_item.dart';
import 'package:noramusic/features/library/application/library_persistence.dart';
import 'package:noramusic/features/library/application/local_music.dart';
import 'package:noramusic/features/player/application/audio_cache_providers.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';
import 'package:path/path.dart' as p;

/// 当前曲目对应的本地音频文件信息:路径、来源、大小、容器格式与音频头信息。
final class SongFileMetadata {
  /// 创建音频文件信息;[sizeBytes]、[container]、[header] 在读取失败时可为空。
  const SongFileMetadata({
    required this.path,
    required this.origin,
    this.sizeBytes,
    this.container,
    this.header,
  });

  final String path;
  final SongFileOrigin origin;
  final int? sizeBytes;
  final String? container;
  final LocalAudioHeader? header;
}

/// 音频文件的来源:下载落盘/曲库本地文件,或播放过程中的临时缓存。
enum SongFileOrigin { download, playbackCache }

/// 歌曲详情弹层需要的元数据聚合:队列项、目录曲目与本地音频文件信息。
final class SongMetadata {
  /// 创建元数据聚合;[catalog] 与 [file] 在缺失时可为空。
  const SongMetadata({required this.track, this.catalog, this.file});

  final PlaybackQueueItem track;
  final Track? catalog;
  final SongFileMetadata? file;
}

/// 队列中找不到目标曲目时抛出的异常,表示歌曲元数据不可用。
final class SongMetadataMissing implements Exception {
  /// 创建元数据缺失异常(无状态,可直接用 const 构造)。
  const SongMetadataMissing();
}

/// 支持解析音频头信息(时长、码率等)的容器扩展名。
const _headerExtensions = {'.mp3', '.flac', '.m4a'};

/// 按曲目 key 聚合歌曲元数据的 provider。
///
/// 依次尝试:已完成的下载文件、曲库本地文件、播放音频缓存;
/// 拿到路径后读取文件大小,并在缺少头信息时按需解析容器头。
final songMetadataProvider = FutureProvider.family<SongMetadata, String>((
  ref,
  trackKey,
) async {
  final player = ref.read(playerProvider);
  final track = [
    ...player.queue,
    if (player.currentTrack != null) player.currentTrack!,
  ].where((item) => item.id == trackKey).firstOrNull;
  if (track == null) throw const SongMetadataMissing();

  final local = ref
      .watch(localMusicProvider)
      .files
      .where((item) => item.track.key.toString() == trackKey)
      .firstOrNull;
  final download = ref
      .read(libraryPersistenceProvider)
      .load()
      .downloads
      .where(
        (item) =>
            item.status == 'completed' &&
            item.path != null &&
            item.track.key.toString() == trackKey,
      )
      .firstOrNull;

  // 按"下载文件 > 曲库本地文件 > 播放缓存"的优先级确定音频路径。
  String? path;
  var origin = SongFileOrigin.download;
  if (download != null) {
    path = download.path;
  } else if (local != null) {
    path = local.path;
  } else {
    final cachedTrack =
        player.catalogTracks[trackKey] ?? track.catalogTrack ?? track.track;
    // 播放缓存只在读取元数据时借用,拿到路径后立即释放租约,避免占用缓存名额。
    final lease = await ref.read(audioFileCacheProvider).acquire(cachedTrack, null);
    if (lease != null) {
      path = lease.file.path;
      origin = SongFileOrigin.playbackCache;
      lease.release();
    }
  }

  SongFileMetadata? file;
  if (path != null) {
    final handle = File(path);
    int? sizeBytes;
    try {
      sizeBytes = await handle.length().timeout(const Duration(seconds: 3));
    } catch (_) {
      sizeBytes = null;
    }
    final extension = p.extension(path).toLowerCase();
    var header = local?.tags?.header;
    // 本地标签已解析过头信息就复用,否则对支持的容器补一次解析(带超时保护)。
    if (header == null && _headerExtensions.contains(extension)) {
      try {
        final repository = ref.read(localMusicRepositoryProvider);
        header =
            (await (local == null
                        ? repository.tags.read(handle)
                        : repository.readTags(local))
                    .timeout(const Duration(seconds: 5)))
                ?.header;
      } catch (_) {
        header = null;
      }
    }
    final container = extension.replaceFirst('.', '').toUpperCase();
    file = SongFileMetadata(
      path: path,
      origin: origin,
      sizeBytes: sizeBytes,
      container: container.isEmpty ? null : container,
      header: header,
    );
  }
  return SongMetadata(
    track: track,
    catalog: player.catalogTracks[trackKey],
    file: file,
  );
});
