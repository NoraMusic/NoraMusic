import 'dart:async';

import 'package:flutter/painting.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/features/catalog/presentation/catalog_artwork.dart';
import 'package:noramusic/features/library/application/cover_artwork.dart';
import 'package:noramusic/features/library/application/local_music.dart';
import 'package:noramusic/features/player/application/audio_cache_providers.dart';
import 'package:noramusic/features/player/application/cover_palette.dart';
import 'package:noramusic/features/settings/presentation/settings_state.dart';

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

PlayerArtwork playerArtwork(
  WidgetRef ref, {
  required Track? original,
  required Track? resource,
}) {
  final coverTrack = resource ?? original;
  final localTags = original != null
      ? ref.watch(localEmbeddedTagsProvider(original.key))
      : null;
  final tags = localTags?.asData?.value;
  final embeddedArtwork = tags?.artwork;
  final usableEmbeddedArtwork =
      embeddedArtwork != null &&
      hasCoverMinimumDimension(
        embeddedArtwork,
        minimum: minimumEmbeddedCoverDimension,
      );
  final waitingForLocalTags = localTags?.isLoading == true;
  // A catalog track can still be backed by a completed local download. Only
  // a valid embedded image is authoritative; an empty or rejected tag must
  // continue to use the same resolved catalog cover as direct playback.
  final localOnly =
      original?.key.sourceCode == SourceCode.local || usableEmbeddedArtwork;
  final resolvedUri = localOnly || coverTrack == null
      ? null
      : catalogTrackCoverUriFromProvider(ref, coverTrack, preferResolved: true);
  final resolved = resolvedUri == null
      ? null
      : catalogCover(ref, resolvedUri, coverTrack!.key.sourceCode);
  final fallbackTrack = original?.coverUrl != null ? original : coverTrack;
  ImageProvider? fallback;
  if (!localOnly && fallbackTrack?.coverUrl != null && !waitingForLocalTags) {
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
  return (
    image: usableEmbeddedArtwork
        ? MemoryImage(embeddedArtwork)
        : resolved ?? fallback,
    fallback: fallback,
  );
}
