import 'package:noramusic/data/catalog/adapters/shared/catalog_json.dart';
import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/catalog_entities.dart';
import 'package:noramusic/domain/models/catalog_operation.dart';
import 'package:noramusic/domain/models/cover_resource.dart';
import 'package:noramusic/domain/models/comments.dart';
import 'package:noramusic/domain/models/lyrics.dart';
import 'package:noramusic/domain/models/platform_page_rules.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/domain/models/playlist_category.dart';
import 'package:noramusic/domain/services/music_platform_strategy.dart';

/// 目录平台策略基类：为未接入的能力提供统一"抛不支持"默认实现，
/// 并集中校验请求平台码、歌单键、搜索与列表请求的合法性。
abstract class CatalogStrategy implements MusicPlatformStrategy {
  /// 歌单分类树默认未接入，各平台适配器覆写后从各自发现/推荐接口取分类。
  @override
  Future<List<PlaylistCategory>> playlistCategories({
    required RequestScope scope,
  }) async => unsupported();
  /// 适配器版本基线，子类未覆写时上报 '1'。
  @override
  String get adapterVersion => '1';
  /// 抛出"该平台暂未接入此目录能力"的目录异常，供各默认实现复用。
  Never unsupported() =>
      throw catalogFailure(ErrorCodes.catalogUnsupported, '此平台暂未接入该目录能力');
  /// 校验请求来源与本平台一致，防止策略串用。
  void requireSource(SourceCode source) {
    if (source != code) throw const FormatException('Wrong platform');
  }

  /// 校验实体键必须是本平台的非空歌单 id。
  void requirePlaylist(CatalogEntityKey key) {
    requireSource(key.source);
    if (key.kind != CatalogEntityKind.playlist) {
      throw const FormatException('Expected playlist');
    }
    requiredText(key.remoteId);
  }

  /// 校验搜索请求属于本平台且为曲目搜索；歌手等其它搜索类型一律不支持。
  void requireSearch(SearchRequest request) {
    requireSource(request.source);
    if (request.type != SearchType.track) unsupported();
  }

  /// 校验推荐/榜单列表请求：不接受分类过滤；newItems 为 true 时放行新歌排序。
  void requireList(CatalogListRequest request, {bool newItems = false}) {
    requireSource(request.source);
    if (request.category != null ||
        (!newItems && request.sort == CatalogSort.newItems)) {
      unsupported();
    }
  }

  /// 统一分页规则：榜单（若已接入）与搜索/推荐歌单/歌单曲目均为首页第页、变长页、上限 100、按总数判断下一页；其余操作抛不支持。
  @override
  PlatformPageRules pageRulesFor(CatalogOperation operation) {
    if (operation == CatalogOperation.charts && capabilities.charts) {
      return PlatformPageRules(
        firstPage: 1,
        pageSizeMode: PlatformPageSizeMode.variable,
        maxPageSize: 100,
        hasMoreRule: PlatformHasMoreRule.total,
      );
    }
    if (!{
      CatalogOperation.search,
      CatalogOperation.recommendedPlaylists,
      CatalogOperation.playlistTracks,
    }.contains(operation)) {
      unsupported();
    }
    return PlatformPageRules(
      firstPage: 1,
      pageSizeMode: PlatformPageSizeMode.variable,
      maxPageSize: 100,
      hasMoreRule: PlatformHasMoreRule.total,
    );
  }

  /// 歌手详情默认未接入，由各平台适配器按需覆写。
  @override
  Future<Artist> getArtist(
    CatalogEntityKey key, {
    required RequestScope scope,
  }) async => unsupported();
  /// 专辑详情默认未接入，由各平台适配器按需覆写。
  @override
  Future<Album> getAlbum(
    CatalogEntityKey key, {
    required RequestScope scope,
  }) async => unsupported();
  /// 歌手曲目列表默认未接入，由各平台适配器按需覆写。
  @override
  Future<CatalogPage<Track>> getArtistTracks(
    CatalogEntityKey key,
    PageRequest page, {
    required RequestScope scope,
  }) async => unsupported();
  /// 专辑曲目列表默认未接入，由各平台适配器按需覆写。
  @override
  Future<CatalogPage<Track>> getAlbumTracks(
    CatalogEntityKey key,
    PageRequest page, {
    required RequestScope scope,
  }) async => unsupported();
  /// 榜单列表默认未接入；当前酷我、酷狗、咪咕、QQ、网易五个平台均已各自覆写实现。
  @override
  Future<CatalogPage<Playlist>> charts(
    CatalogListRequest request, {
    required RequestScope scope,
  }) async => unsupported();
  /// 歌词默认未接入，由各平台适配器覆写为各自歌词接口。
  @override
  Future<LyricsDocument?> getLyrics(
    Track track, {
    required RequestScope scope,
  }) async => unsupported();
  /// 评论默认未接入，由各平台适配器覆写为各自评论接口。
  @override
  Future<CommentsDocument> getComments(
    Track track, {
    required CommentSort sort,
    required RequestScope scope,
  }) async => unsupported();
  /// 封面默认未接入，通常 Track 已带封面 URL，仅特殊平台覆写。
  @override
  Future<CoverResource?> getCover(
    Track track, {
    required RequestScope scope,
  }) async => unsupported();
}
