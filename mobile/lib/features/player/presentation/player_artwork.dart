import 'package:flutter/painting.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/features/catalog/presentation/catalog_artwork.dart';
import 'package:noramusic/features/library/application/local_music.dart';
import 'package:noramusic/features/player/application/cover_palette.dart';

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
  final localTags = original?.key.sourceCode == SourceCode.local
      ? ref.watch(localEmbeddedTagsProvider(original!.key))
      : null;
  final tags = localTags?.asData?.value;
  final waitingForLocalTags = localTags?.isLoading == true;
  final resolved = original?.key.sourceCode == SourceCode.local
      ? null
      : catalogTrackCover(ref, coverTrack, preferResolved: true);
  final fallbackTrack = original?.coverUrl != null ? original : coverTrack;
  final fallback = fallbackTrack?.coverUrl == null
      ? null
      : waitingForLocalTags
      ? null
      : catalogCover(
          ref,
          fallbackTrack!.coverUrl!,
          fallbackTrack.key.sourceCode,
        );
  return (
    image: tags?.artwork != null
        ? MemoryImage(tags!.artwork!)
        : resolved ?? fallback,
    fallback: fallback,
  );
}
