import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/data/catalog/catalog_providers.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/domain/repositories/music_catalog_repository.dart';

final roomSongMetadataProvider = Provider(
  (ref) => RoomSongMetadata(ref.watch(musicCatalogRepositoryProvider)),
);

/// 入队前刷新共享元数据。播放载荷是否完整与封面、时长是否完整是独立的。
class RoomSongMetadata {
  RoomSongMetadata(this.catalog);
  final MusicCatalogRepository catalog;

  Future<Track> refresh(Track original, {required RequestScope scope}) async {
    final capabilities = catalog.capabilities(original.key.sourceCode);
    Track? fresh;
    // 收藏/歌单快照可能保存过错误的榜单时长。先按同 ID 获取详情，
    // 不依赖标题搜索的排名，也不把非零的旧时长当作已校准。
    if (capabilities.trackDetails) {
      try {
        final details = await catalog.trackDetails(original.key, scope: scope);
        if (details.key == original.key &&
            (details.duration?.inMilliseconds ?? 0) > 0) {
          fresh = details;
        }
      } catch (_) {
        // 详情接口故障时使用搜索结果兜底。
      }
    }
    if (fresh == null && capabilities.searchTypes.contains(SearchType.track)) {
      try {
        final page = await catalog.search(
          SearchRequest(
            query: original.title,
            source: original.key.sourceCode,
            page: 1,
            pageSize: 50,
          ),
          scope: scope,
        );
        fresh = page.tracks
            .where(
              (track) =>
                  track.key == original.key &&
                  (track.duration?.inMilliseconds ?? 0) > 0,
            )
            .firstOrNull;
      } catch (_) {
        // 保留原曲目，目录短暂不可用不阻断点歌。
      }
    }
    // 不把旧的短时长当作成功刷新，也不按标题替换成另一首歌。
    var resolved = fresh ?? original;
    if ((resolved.duration?.inMilliseconds ?? 0) <= 0 &&
        (original.duration?.inMilliseconds ?? 0) > 0) {
      resolved = original;
    }
    if (capabilities.cover) {
      try {
        final cover = await catalog.cover(resolved, scope: scope);
        if (cover != null) resolved = resolved.withCoverUrl(cover.uri);
      } catch (_) {
        // 封面故障不能改变歌曲身份或阻止已获取完整时长的曲目入队。
      }
    }
    return resolved.withCoverUrl(resolved.coverUrl ?? original.coverUrl);
  }
}
