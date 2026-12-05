import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';

part 'catalog.freezed.dart';

/// 搜索目标类型：曲目、歌手、专辑或歌单。
enum SearchType { track, artist, album, playlist }

/// 目录列表排序方式：最热或最新。
enum CatalogSort { hot, newItems }

/// 歌单类别：公开推荐、用户自建、收藏、稍后再听、远端同步或本地导入。
enum PlaylistKind {
  publicRecommendation,
  userOwned,
  favorite,
  saved,
  remote,
  localImport,
}

/// 歌单领域模型：跨来源统一的歌单元数据与版本信息。
@freezed
abstract class Playlist with _$Playlist {
  const factory Playlist({
    required String id,
    required PlaylistKind kind,
    required String title,
    String? description,
    Uri? coverUrl,
    String? ownerId,
    SourceCode? sourceCode,
    @Default(1) int version,
    @Default(false) bool isPublic,
    required DateTime createdAt,
    required DateTime updatedAt,
  }) = _Playlist;
}

/// 分页结果元信息：页码、页大小、总数、是否还有更多、游标及来源原始计数指纹。
@freezed
abstract class PageInfo with _$PageInfo {
  const factory PageInfo({
    required int page,
    required int pageSize,
    int? total,
    required bool hasMore,
    String? nextCursor,
    String? providerPageFingerprint,
    int? providerRawCount,
  }) = _PageInfo;
}

/// 列表分页请求参数：页码、页大小与可选游标；页大小限制在 1–100。
final class PageRequest {
  /// 创建分页请求；页码与页大小须落在合法范围内。
  PageRequest({this.page = 1, this.pageSize = 20, this.cursor}) {
    if (page < 1 || pageSize < 1 || pageSize > 100) {
      throw FormatException('Invalid pagination');
    }
  }

  final int page;
  final int pageSize;
  final String? cursor;
}

/// 搜索请求：关键词、指定音源、结果类型与分页；关键词去空格后不可为空。
final class SearchRequest {
  /// 创建搜索请求；非法关键词或越界分页参数将抛出格式异常。
  SearchRequest({
    required String query,
    this.page = 1,
    this.pageSize = 20,
    required this.source,
    this.type = SearchType.track,
    this.cursor,
  }) : query = query.trim() {
    if (this.query.isEmpty || page < 1 || pageSize < 1 || pageSize > 100) {
      throw FormatException('Invalid search request');
    }
  }

  final String query;
  final int page;
  final int pageSize;
  final SourceCode source;
  final SearchType type;
  final String? cursor;
}

/// 目录列表请求：按音源、分页、可选分类与排序拉取歌单/歌手等列表。
@freezed
abstract class CatalogListRequest with _$CatalogListRequest {
  const factory CatalogListRequest({
    required SourceCode source,
    required PageRequest page,
    String? category,
    @Default(CatalogSort.hot) CatalogSort sort,
  }) = _CatalogListRequest;
}

/// 目录实体类别：歌单、歌手、专辑或榜单。
enum CatalogEntityKind { playlist, artist, album, chart }

/// 目录实体主键：音源 + 远程 ID + 类别，唯一标识一个目录对象。
@freezed
abstract class CatalogEntityKey with _$CatalogEntityKey {
  const factory CatalogEntityKey({
    required SourceCode source,
    required String remoteId,
    required CatalogEntityKind kind,
  }) = _CatalogEntityKey;
}

/// 通用目录分页结果：条目列表、分页信息、抓取时间，含过期标记与告警。
@freezed
abstract class CatalogPage<T> with _$CatalogPage<T> {
  const factory CatalogPage({
    required List<T> items,
    required PageInfo pageInfo,
    required DateTime fetchedAt,
    @Default(false) bool stale,
    @Default(<AppError>[]) List<AppError> warnings,
  }) = _CatalogPage<T>;
}

/// 搜索结果分页：按类型分桶的曲目/歌手/专辑/歌单列表与分页、告警信息。
@freezed
abstract class CatalogSearchPage with _$CatalogSearchPage {
  const factory CatalogSearchPage({
    required String query,
    required SourceCode source,
    required PageInfo pageInfo,
    @Default(<Track>[]) List<Track> tracks,
    @Default(<ArtistRef>[]) List<ArtistRef> artists,
    @Default(<AlbumRef>[]) List<AlbumRef> albums,
    @Default(<Playlist>[]) List<Playlist> playlists,
    required DateTime fetchedAt,
    @Default(false) bool stale,
    @Default(<AppError>[]) List<AppError> warnings,
  }) = _CatalogSearchPage;
}

/// 音源能力声明：该音源支持的搜索类型与各目录动作是否可用，未声明的动作
/// 视为不支持而非返回空列表。
@freezed
abstract class CatalogCapabilities with _$CatalogCapabilities {
  const factory CatalogCapabilities({
    required SourceCode sourceCode,
    @Default(<SearchType>{}) Set<SearchType> searchTypes,
    @Default(false) bool recommendedPlaylists,
    @Default(false) bool playlistTracks,
    @Default(false) bool trackDetails,
    @Default(false) bool artistDetails,
    @Default(false) bool albumDetails,
    @Default(false) bool artistTracks,
    @Default(false) bool albumTracks,
    @Default(false) bool charts,
    @Default(false) bool lyrics,
    @Default(false) bool comments,
    @Default(false) bool cover,
  }) = _CatalogCapabilities;
}

/// 音源脚本上报的能力：支持的调用动作集合与音质集合。
@freezed
abstract class SourceCapability with _$SourceCapability {
  const factory SourceCapability({
    @Default(<String>{}) Set<String> actions,
    @Default(<String>{}) Set<String> qualities,
  }) = _SourceCapability;
}

/// 搜索状态机：初始、加载中、有结果、空结果、出错、音源不可用。
enum SearchStatus { initial, loading, content, empty, error, unavailable }

/// 搜索页状态：关键词、音源、状态机、结果分页、错误、加载更多标记与请求代次。
@freezed
abstract class SearchState with _$SearchState {
  const factory SearchState({
    @Default('') String query,
    required SourceCode source,
    @Default(SearchStatus.initial) SearchStatus status,
    CatalogSearchPage? result,
    AppError? error,
    @Default(1) int page,
    @Default(false) bool hasMore,
    @Default(false) bool isLoadingMore,
    AppError? nextPageError,
    @Default(0) int requestGeneration,
  }) = _SearchState;
}
