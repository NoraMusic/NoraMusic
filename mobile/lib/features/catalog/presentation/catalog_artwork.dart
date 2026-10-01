import 'package:flutter/painting.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/domain/models/cover_resource.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/domain/services/catalog_cover_parser.dart';
import 'package:noramusic/features/catalog/application/catalog_artwork.dart';
import 'package:noramusic/infrastructure/network/catalog_network_image.dart';
import 'package:noramusic/infrastructure/network/catalog_network_providers.dart';

ImageProvider catalogCover(WidgetRef ref, Uri url, SourceCode? source) {
  final uri = CatalogCoverParser.parse(url, source: source) ?? url;
  return CatalogNetworkImage(
    uri: uri,
    platform: source?.value ?? 'public-image',
    scheduler: ref.read(platformRequestSchedulerProvider),
    cache: ref.read(platformCacheRepositoryProvider),
  );
}

ImageProvider? catalogTrackCover(
  WidgetRef ref,
  Track? track, {
  bool preferResolved = false,
}) {
  if (track == null) return null;
  final uri = ref.watch(
    catalogArtworkProvider((track: track, preferResolved: preferResolved)),
  );
  return uri == null ? null : catalogCover(ref, uri, track.key.sourceCode);
}

Uri? catalogTrackCoverUri(Track track, CoverResource? supplemental) =>
    CatalogCoverParser.first([
      track.coverUrl,
      supplemental?.uri,
    ], source: track.key.sourceCode);
