import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/catalog_entities.dart';
import 'package:noramusic/domain/models/catalog_operation.dart';
import 'package:noramusic/domain/models/comments.dart';
import 'package:noramusic/domain/models/cover_resource.dart';
import 'package:noramusic/domain/models/lyrics.dart';
import 'package:noramusic/domain/models/platform_page_rules.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/domain/models/playlist_category.dart';

/// 单平台目录策略。
///
/// 一个平台一个策略：负责该平台请求、分页、字段映射和能力声明。
/// 禁止直接更新页面状态或决定跨平台排序。未实现的能力由
/// [capabilities] 声明为 false，调用方得到 `CatalogUnsupported`；
/// 已声明但请求失败必须映射为 `CatalogUnavailable`/`CatalogSchemaChanged`，
/// 不能吞成空列表。
abstract interface class MusicPlatformStrategy {
  /// 该策略对应的音源编码。
  SourceCode get code;

  /// 适配器 schema 版本，进入缓存 key；解析器变化必须递增，使旧缓存失效。
  String get adapterVersion;

  /// 该音源支持的目录能力集合。
  CatalogCapabilities get capabilities;

  /// 拉取该平台歌单分类列表。
  Future<List<PlaylistCategory>> playlistCategories({
    required RequestScope scope,
  });

  /// 按动作声明分页规则，不能只有一套平台页码。
  PlatformPageRules pageRulesFor(CatalogOperation operation);

  /// 执行关键词搜索并返回分页结果。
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
  Future<Playlist> getPlaylist(
    CatalogEntityKey key, {
    required RequestScope scope,
  });

  /// 分页拉取歌单内曲目。
  Future<CatalogPage<Track>> getPlaylistTracks(
    CatalogEntityKey key,
    PageRequest page, {
    required RequestScope scope,
  });

  /// 拉取曲目详情。
  Future<Track> getTrack(SongKey key, {required RequestScope scope});

  /// 拉取歌手详情。
  Future<Artist> getArtist(CatalogEntityKey key, {required RequestScope scope});

  /// 拉取专辑详情。
  Future<Album> getAlbum(CatalogEntityKey key, {required RequestScope scope});

  /// 分页拉取歌手曲目。
  Future<CatalogPage<Track>> getArtistTracks(
    CatalogEntityKey key,
    PageRequest page, {
    required RequestScope scope,
  });

  /// 分页拉取专辑曲目。
  Future<CatalogPage<Track>> getAlbumTracks(
    CatalogEntityKey key,
    PageRequest page, {
    required RequestScope scope,
  });

  /// 拉取榜单歌单分页列表。
  Future<CatalogPage<Playlist>> charts(
    CatalogListRequest request, {
    required RequestScope scope,
  });

  /// 已验证确实没有歌词才返回 null；请求失败必须抛结构化错误。
  Future<LyricsDocument?> getLyrics(Track track, {required RequestScope scope});

  /// 按指定排序拉取曲目评论。
  Future<CommentsDocument> getComments(
    Track track, {
    required CommentSort sort,
    required RequestScope scope,
  });

  /// 拉取曲目封面，确无封面才返回 null；失败抛结构化错误。
  Future<CoverResource?> getCover(Track track, {required RequestScope scope});
}
