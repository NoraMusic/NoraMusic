import 'dart:async';

import 'package:flutter/painting.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/core/platform/app_platform.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/features/catalog/presentation/catalog_artwork.dart';
import 'package:noramusic/features/library/application/local_music.dart';
import 'package:noramusic/features/player/application/audio_cache_providers.dart';
import 'package:noramusic/features/player/application/cover_palette.dart';
import 'package:noramusic/features/settings/presentation/settings_state.dart';

/// 播放器封面图:主图 [image] 与降级用的 [fallback],两者可能相同。
typedef PlayerArtwork = ({ImageProvider? image, ImageProvider? fallback});

/// 封面取色结果;无封面、解码中或失败时回退到 [fallback]。
List<Color> playerPalette(
  WidgetRef ref,
  ImageProvider? cover,
  List<Color> fallback,
) {
  if (cover == null) return fallback;
  final palette = ref.watch(coverPaletteProvider(cover)).asData?.value;
  return palette?.colors ?? fallback;
}

/// 解析当前播放曲目的封面:优先本地内嵌图,其次目录解析地址,最后回退远程封面。
///
/// [original] 是队列里的原始曲目,[resource] 是实际播放资源曲目(投屏或缓存场景可能不同)。
/// 命中本地缓存开关时顺带把封面地址写回音频文件缓存的元数据。
PlayerArtwork playerArtwork(
  WidgetRef ref, {
  required Track? original,
  required Track? resource,
}) {
  final isLocal = original?.key.sourceCode == SourceCode.local;
  final downloaded = isIOS && isLocal
      ? ref.watch(
          localMusicProvider.select(
            (state) => state.files
                .where((file) => file.track.key == original?.key)
                .firstOrNull
                ?.sourceTrack,
          ),
        )
      : null;
  final localArtwork = original != null
      ? ref.watch(localTrackArtworkProvider(original.key))
      : null;
  final downloadTrack = downloaded ?? localArtwork?.value?.sourceTrack;
  final coverTrack = downloadTrack ?? resource ?? original;
  final embedded = localCover(localArtwork?.value?.bytes);
  final waitingForLocalArtwork = localArtwork?.isLoading == true;
  // 目录曲目也可能已经有下载完成的本地文件。只有合法的内嵌图片才具有
  // 决定性;空标签或被拒绝的标签要继续使用与直接播放相同的、已解析出
  // 的目录封面。
  final localOnly =
      embedded != null ||
      (isLocal &&
          (!isIOS || (waitingForLocalArtwork && coverTrack?.coverUrl == null)));
  final resolvedUri = localOnly || coverTrack == null
      ? null
      : catalogTrackCoverUriFromProvider(ref, coverTrack, preferResolved: true);
  final resolved = resolvedUri == null
      ? null
      : catalogCover(ref, resolvedUri, coverTrack!.key.sourceCode);
  final fallbackTrack = downloadTrack?.coverUrl != null
      ? downloadTrack
      : (original?.coverUrl != null ? original : coverTrack);
  ImageProvider? fallback;
  if (!localOnly && fallbackTrack?.coverUrl != null) {
    fallback = catalogCover(
      ref,
      fallbackTrack!.coverUrl!,
      fallbackTrack.key.sourceCode,
    );
  }
  final cacheTrack = original ?? coverTrack;
  final cacheCoverUrl = resolvedUri ?? fallbackTrack?.coverUrl;
  if (cacheTrack != null &&
      cacheTrack.key.sourceCode != SourceCode.local &&
      cacheCoverUrl != null &&
      ref.read(settingsProvider).autoCache) {
    unawaited(
      ref
          .read(audioFileCacheProvider)
          .updateMetadata(cacheTrack, coverUrl: cacheCoverUrl)
          .catchError((Object _) {}),
    );
  }
  return (image: embedded ?? resolved ?? fallback, fallback: fallback);
}
