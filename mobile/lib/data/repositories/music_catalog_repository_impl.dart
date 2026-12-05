import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/catalog_entities.dart';
import 'package:noramusic/domain/models/catalog_operation.dart';
import 'package:noramusic/domain/models/cover_resource.dart';
import 'package:noramusic/domain/models/comments.dart';
import 'package:noramusic/domain/models/lyrics.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/domain/models/playlist_category.dart';
import 'package:noramusic/domain/repositories/music_catalog_repository.dart';
import 'package:noramusic/domain/services/music_platform_registry.dart';
import 'package:noramusic/domain/services/music_platform_strategy.dart';
import 'package:noramusic/domain/services/qishui_track_metadata.dart';

/// 统一目录仓储：按平台把请求委托给注册表选中的策略。
///
/// 平台是否注册、能力是否接入都在这里判定，页面看不到平台分支。
/// 缓存与请求调度在 P1-03 接入，本层不自行创建网络客户端。
final class MusicCatalogRepositoryImpl implements MusicCatalogRepository {
  /// 以平台注册表 [registry] 构造；本层无状态，可常量复用。
  const MusicCatalogRepositoryImpl({required this.registry});

  final MusicPlatformRegistry registry;

  /// 拉取该平台的歌单分类页签列表。
  @override
  Future<List<PlaylistCategory>> playlistCategories(
    SourceCode source, {
    required RequestScope scope,
  }) => _strategyFor(
    source,
    CatalogOperation.recommendedPlaylists,
  ).playlistCategories(scope: scope);

  /// 查询平台的目录能力声明，供页面按能力显隐入口。
  @override
  CatalogCapabilities capabilities(SourceCode source) =>
      registry.capabilities(source);

  /// 按关键词搜索；额外校验请求的搜索类型在平台支持列表内。
  @override
  Future<CatalogSearchPage> search(
    SearchRequest request, {
    required RequestScope scope,
  }) async {
    final strategy = _strategyFor(
      request.source,
      CatalogOperation.search,
      supports: (capabilities) =>
          capabilities.searchTypes.contains(request.type),
      unsupportedReason: '平台未接入该搜索类型',
    );
    return strategy.search(request, scope: scope);
  }

  /// 分页拉取平台推荐歌单。
  @override
  Future<CatalogPage<Playlist>> recommendedPlaylists(
    CatalogListRequest request, {
    required RequestScope scope,
  }) async {
    final strategy = _strategyFor(
      request.source,
      CatalogOperation.recommendedPlaylists,
    );
    return strategy.recommendedPlaylists(request, scope: scope);
  }

  /// 获取歌单详情（不含曲目分页）。
  @override
  Future<Playlist> playlist(
    CatalogEntityKey key, {
    required RequestScope scope,
  }) async {
    final strategy = _strategyFor(
      key.source,
      CatalogOperation.playlist,
      entityKind: CatalogEntityKind.playlist,
      actualKind: key.kind,
    );
    return strategy.getPlaylist(key, scope: scope);
  }

  /// 分页拉取歌单内曲目。
  @override
  Future<CatalogPage<Track>> playlistTracks(
    CatalogEntityKey key,
    PageRequest page, {
    required RequestScope scope,
  }) async {
    final strategy = _strategyFor(
      key.source,
      CatalogOperation.playlistTracks,
      entityKind: CatalogEntityKind.playlist,
      actualKind: key.kind,
    );
    return strategy.getPlaylistTracks(key, page, scope: scope);
  }

  /// 获取单曲详情。
  @override
  Future<Track> trackDetails(SongKey key, {required RequestScope scope}) async {
    final strategy = _strategyFor(
      key.sourceCode,
      CatalogOperation.trackDetails,
    );
    return strategy.getTrack(key, scope: scope);
  }

  /// 获取歌手主页详情。
  @override
  Future<Artist> artist(
    CatalogEntityKey key, {
    required RequestScope scope,
  }) async {
    final strategy = _strategyFor(
      key.source,
      CatalogOperation.artist,
      entityKind: CatalogEntityKind.artist,
      actualKind: key.kind,
    );
    return strategy.getArtist(key, scope: scope);
  }

  /// 获取专辑详情。
  @override
  Future<Album> album(
    CatalogEntityKey key, {
    required RequestScope scope,
  }) async {
    final strategy = _strategyFor(
      key.source,
      CatalogOperation.album,
      entityKind: CatalogEntityKind.album,
      actualKind: key.kind,
    );
    return strategy.getAlbum(key, scope: scope);
  }

  /// 分页拉取歌手的热歌列表。
  @override
  Future<CatalogPage<Track>> artistTracks(
    CatalogEntityKey key,
    PageRequest page, {
    required RequestScope scope,
  }) async {
    final strategy = _strategyFor(
      key.source,
      CatalogOperation.artistTracks,
      entityKind: CatalogEntityKind.artist,
      actualKind: key.kind,
    );
    return strategy.getArtistTracks(key, page, scope: scope);
  }

  /// 分页拉取专辑内曲目。
  @override
  Future<CatalogPage<Track>> albumTracks(
    CatalogEntityKey key,
    PageRequest page, {
    required RequestScope scope,
  }) async {
    final strategy = _strategyFor(
      key.source,
      CatalogOperation.albumTracks,
      entityKind: CatalogEntityKind.album,
      actualKind: key.kind,
    );
    return strategy.getAlbumTracks(key, page, scope: scope);
  }

  /// 分页拉取平台榜单（歌单形态）。
  @override
  Future<CatalogPage<Playlist>> charts(
    CatalogListRequest request, {
    required RequestScope scope,
  }) async {
    final strategy = _strategyFor(request.source, CatalogOperation.charts);
    return strategy.charts(request, scope: scope);
  }

  /// 获取曲目歌词；平台无歌词时返回 null。
  @override
  Future<LyricsDocument?> lyrics(
    Track track, {
    required RequestScope scope,
  }) async {
    final strategy = _strategyFor(
      qishuiPlaybackKey(track.key)?.sourceCode ?? track.key.sourceCode,
      CatalogOperation.lyrics,
    );
    return strategy.getLyrics(track, scope: scope);
  }

  /// 按指定排序获取曲目评论区文档。
  @override
  Future<CommentsDocument> comments(
    Track track, {
    required CommentSort sort,
    required RequestScope scope,
  }) async {
    final strategy = _strategyFor(
      qishuiPlaybackKey(track.key)?.sourceCode ?? track.key.sourceCode,
      CatalogOperation.comments,
    );
    return strategy.getComments(track, sort: sort, scope: scope);
  }

  /// 获取曲目封面资源；平台无封面时返回 null。
  @override
  Future<CoverResource?> cover(
    Track track, {
    required RequestScope scope,
  }) async {
    final strategy = _strategyFor(track.key.sourceCode, CatalogOperation.cover);
    return strategy.getCover(track, scope: scope);
  }

  /// 统一的策略选取与准入检查：先校验实体键类型与操作匹配，
  /// 再确认平台已注册且声明支持该操作，否则抛 catalogUnsupported，
  /// 让页面无需感知平台差异分支。
  MusicPlatformStrategy _strategyFor(
    SourceCode source,
    CatalogOperation operation, {
    bool Function(CatalogCapabilities capabilities)? supports,
    String unsupportedReason = '平台未接入该目录能力',
    CatalogEntityKind? entityKind,
    CatalogEntityKind? actualKind,
  }) {
    if (entityKind != null && actualKind != entityKind) {
      throw FormatException(
        'Catalog entity key kind ${actualKind?.name} does not match '
        '${operation.name} (expected ${entityKind.name})',
      );
    }
    final strategy = registry.require(source);
    final capabilities = strategy.capabilities;
    final allowed = supports == null
        ? operation.isSupportedBy(capabilities)
        : supports(capabilities);
    if (!allowed) {
      throw CatalogException(
        AppError(
          code: ErrorCodes.catalogUnsupported,
          message: unsupportedReason,
          kind: AppErrorKind.unsupported,
          retryable: false,
          fieldErrors: {'platform': source.value, 'operation': operation.name},
        ),
      );
    }
    return strategy;
  }
}
