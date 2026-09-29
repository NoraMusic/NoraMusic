import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/data/catalog/catalog_providers.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/domain/services/catalog_cover_parser.dart';
import 'package:noramusic/features/catalog/application/catalog_feed.dart';

typedef CatalogArtworkRequest = ({Track track, bool preferResolved});

/// All song surfaces use the same capability-aware, cached metadata fallback.
final catalogArtworkProvider = Provider.autoDispose
    .family<Uri?, CatalogArtworkRequest>((ref, request) {
      final track = request.track;
      final source = track.key.sourceCode;
      final inline = CatalogCoverParser.parse(track.coverUrl, source: source);
      if (inline != null && !request.preferResolved) return inline;
      final capabilities = ref
          .watch(musicCatalogRepositoryProvider)
          .capabilities(source);
      if (capabilities.cover) {
        final supplemental = ref.watch(catalogTrackCoverProvider(track));
        final resolved = supplemental.asData?.value?.uri;
        if (resolved != null) {
          return CatalogCoverParser.parse(resolved, source: source) ?? inline;
        }
        if (inline != null || supplemental.isLoading) return inline;
      }
      if (inline != null || !capabilities.trackDetails) return inline;
      final details = ref.watch(catalogTrackProvider(track.key)).asData?.value;
      if (details?.key != track.key) return null;
      return CatalogCoverParser.parse(details?.coverUrl, source: source);
    });
