import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/data/catalog/catalog_providers.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/domain/services/catalog_cover_parser.dart';
import 'package:noramusic/features/catalog/application/catalog_feed.dart';

/// 封面请求参数：曲目本体，以及是否优先使用已解析（补充）的封面地址。
typedef CatalogArtworkRequest = ({Track track, bool preferResolved});

/// 所有曲目界面共用同一套按平台能力感知、带缓存的封面降级链：内联封面、平台补充
/// 封面、曲目详情封面逐级回退，保证列表首屏先用可得封面、后续再补齐更精确的封面。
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
