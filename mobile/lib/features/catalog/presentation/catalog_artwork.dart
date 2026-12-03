import 'dart:typed_data';

import 'package:flutter/painting.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/core/platform/app_platform.dart';
import 'package:noramusic/domain/models/cover_resource.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/domain/services/catalog_cover_parser.dart';
import 'package:noramusic/features/catalog/application/catalog_artwork.dart';
import 'package:noramusic/features/library/application/cover_artwork.dart';
import 'package:noramusic/features/library/application/local_music.dart';
import 'package:noramusic/infrastructure/network/catalog_network_image.dart';
import 'package:noramusic/infrastructure/network/catalog_network_providers.dart';

/// Display embedded or saved local artwork at its available resolution.
ImageProvider? localCover(Uint8List? bytes) {
  if (bytes == null ||
      !hasCoverMinimumDimension(
        bytes,
        minimum: isIOS
            ? minimumIosLocalCoverDimension
            : minimumEmbeddedCoverDimension,
      )) {
    return null;
  }
  return MemoryImage(bytes);
}

/// 把封面地址解析为带平台调度与缓存的网络图片 provider；解析失败时回退原始地址。
ImageProvider catalogCover(
  WidgetRef ref,
  Uri url,
  SourceCode? source, {
  bool preferHighResolution = false,
  int? maxDecodeDimension,
}) {
  final uri = CatalogCoverParser.parse(url, source: source);
  return CatalogNetworkImage(
    uri: uri ?? url,
    highResolutionUri: preferHighResolution && uri != null
        ? CatalogCoverParser.highResolutionUri(uri)
        : null,
    maxDecodeDimension: maxDecodeDimension,
    platform: source?.value ?? 'public-image',
    scheduler: ref.read(platformRequestSchedulerProvider),
    cache: ref.read(platformCacheRepositoryProvider),
  );
}

/// 取曲目的封面 provider；无封面或尚不可用时返回 null，交由调用方显示占位。
/// [maxDecodeDimension] 可为卡片限制网络封面的解码像素尺寸。
ImageProvider? catalogTrackCover(
  WidgetRef ref,
  Track? track, {
  bool preferResolved = false,
  bool preferHighResolution = false,
  int? maxDecodeDimension,
}) {
  if (track == null) return null;
  var coverTrack = track;
  if (track.key.sourceCode == SourceCode.local) {
    final local = ref.watch(localTrackArtworkProvider(track.key)).value;
    final image = localCover(local?.bytes);
    if (image != null) return image;
    coverTrack =
        local?.sourceTrack ??
        ref.watch(
          localMusicProvider.select(
            (state) => state.files
                .where((file) => file.track.key == track.key)
                .firstOrNull
                ?.sourceTrack,
          ),
        ) ??
        track;
  }
  final uri = catalogTrackCoverUriFromProvider(
    ref,
    coverTrack,
    preferResolved: preferResolved,
  );
  return uri == null
      ? null
      : catalogCover(
          ref,
          uri,
          coverTrack.key.sourceCode,
          preferHighResolution: preferHighResolution,
          maxDecodeDimension: maxDecodeDimension,
        );
}

/// 返回与 [catalogTrackCover] 相同的、按平台能力感知解析出的封面地址。
///
/// 播放侧用该地址把已解析的公开封面与音频缓存条目关联起来，
/// 使后续离线界面能够复用持久化的图片缓存。
Uri? catalogTrackCoverUriFromProvider(
  WidgetRef ref,
  Track track, {
  bool preferResolved = false,
}) => ref.watch(
  catalogArtworkProvider((track: track, preferResolved: preferResolved)),
);

/// 按内联封面优先、补充封面其次的顺序挑出首个可用封面地址。
Uri? catalogTrackCoverUri(Track track, CoverResource? supplemental) =>
    CatalogCoverParser.first([
      track.coverUrl,
      supplemental?.uri,
    ], source: track.key.sourceCode);
