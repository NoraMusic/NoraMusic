import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/catalog_entities.dart';
import 'package:noramusic/domain/models/comments.dart';
import 'package:noramusic/domain/models/cover_resource.dart';
import 'package:noramusic/domain/models/lyrics.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/domain/models/playlist_category.dart';

/// 页面向下的唯一目录入口。
///
/// 页面和 UseCase 只依赖本接口，平台差异由注册表选择的
/// `MusicPlatformStrategy` 承担。未注册或未接入的能力抛
/// `CatalogException(CatalogUnsupported)`；已接入但故障抛
/// `CatalogUnavailable`/`CatalogSchemaChanged`；真实空结果才返回 Empty。
abstract interface class MusicCatalogRepository {
  CatalogCapabilities capabilities(SourceCode source);
  Future<List<PlaylistCategory>> playlistCategories(
    SourceCode source, {
    required RequestScope scope,
  });
  Future<CatalogSearchPage> search(
    SearchRequest request, {
    required RequestScope scope,
  });
  Future<CatalogPage<Playlist>> recommendedPlaylists(
    CatalogListRequest request, {
    required RequestScope scope,
  });
  Future<Playlist> playlist(
    CatalogEntityKey key, {
    required RequestScope scope,
  });
  Future<CatalogPage<Track>> playlistTracks(
    CatalogEntityKey key,
    PageRequest page, {
    required RequestScope scope,
  });
  Future<Track> trackDetails(SongKey key, {required RequestScope scope});
  Future<Artist> artist(CatalogEntityKey key, {required RequestScope scope});
  Future<Album> album(CatalogEntityKey key, {required RequestScope scope});
  Future<CatalogPage<Track>> artistTracks(
    CatalogEntityKey key,
    PageRequest page, {
    required RequestScope scope,
  });
  Future<CatalogPage<Track>> albumTracks(
    CatalogEntityKey key,
    PageRequest page, {
    required RequestScope scope,
  });
  Future<CatalogPage<Playlist>> charts(
    CatalogListRequest request, {
    required RequestScope scope,
  });
  Future<LyricsDocument?> lyrics(Track track, {required RequestScope scope});
  Future<CommentsDocument> comments(
    Track track, {
    required CommentSort sort,
    required RequestScope scope,
  });
  Future<CoverResource?> cover(Track track, {required RequestScope scope});
}
