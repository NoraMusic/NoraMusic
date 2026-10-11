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
  /// 返回指定音源已声明的目录能力集合。
  CatalogCapabilities capabilities(SourceCode source);
  /// 拉取指定音源的歌单分类列表。
  Future<List<PlaylistCategory>> playlistCategories(
    SourceCode source, {
    required RequestScope scope,
  });
  /// 按关键词在指定音源搜索曲目/歌手/专辑/歌单，返回分页结果。
  Future<CatalogSearchPage> search(
    SearchRequest request, {
    required RequestScope scope,
  });
  /// 拉取推荐歌单分页列表。
  Future<CatalogPage<Playlist>> recommendedPlaylists(
    CatalogListRequest request, {
    required RequestScope scope,
  });
  /// 拉取单个歌单元数据。
  Future<Playlist> playlist(
    CatalogEntityKey key, {
    required RequestScope scope,
  });
  /// 分页拉取歌单内的曲目。
  Future<CatalogPage<Track>> playlistTracks(
    CatalogEntityKey key,
    PageRequest page, {
    required RequestScope scope,
  });
  /// 拉取曲目详情以补全元数据。
  Future<Track> trackDetails(SongKey key, {required RequestScope scope});
  /// 拉取歌手详情。
  Future<Artist> artist(CatalogEntityKey key, {required RequestScope scope});
  /// 拉取专辑详情。
  Future<Album> album(CatalogEntityKey key, {required RequestScope scope});
  /// 分页拉取歌手的曲目列表。
  Future<CatalogPage<Track>> artistTracks(
    CatalogEntityKey key,
    PageRequest page, {
    required RequestScope scope,
  });
  /// 分页拉取专辑的曲目列表。
  Future<CatalogPage<Track>> albumTracks(
    CatalogEntityKey key,
    PageRequest page, {
    required RequestScope scope,
  });
  /// 拉取榜单歌单分页列表。
  Future<CatalogPage<Playlist>> charts(
    CatalogListRequest request, {
    required RequestScope scope,
  });
  /// 拉取曲目歌词，无歌词或平台不支持时返回 null。
  Future<LyricsDocument?> lyrics(Track track, {required RequestScope scope});
  /// 按指定排序拉取曲目评论文档。
  Future<CommentsDocument> comments(
    Track track, {
    required CommentSort sort,
    required RequestScope scope,
  });
  /// 拉取曲目封面资源，无封面或平台不支持时返回 null。
  Future<CoverResource?> cover(Track track, {required RequestScope scope});
}
