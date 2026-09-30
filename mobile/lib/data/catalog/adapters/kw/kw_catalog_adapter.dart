import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/catalog_entities.dart';
import 'package:noramusic/domain/models/catalog_operation.dart';
import 'package:noramusic/domain/models/cover_resource.dart';
import 'package:noramusic/domain/models/comments.dart';
import 'package:noramusic/domain/models/lyrics.dart';
import 'package:noramusic/domain/models/page_cursor.dart';
import 'package:noramusic/domain/models/platform_page_rules.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/domain/models/playlist_category.dart';
import 'package:noramusic/domain/services/music_platform_strategy.dart';
import 'package:noramusic/data/catalog/adapters/kw/kw_catalog_transport.dart';
import 'package:noramusic/data/catalog/adapters/kw/kw_discovery_catalog.dart';

/// kw 客户端参数集中在 profile，不散落到页面或 UseCase。
///
/// 这里只放已文档化的核心参数。参考快照中的 `uid`/`ver`/`vipver`/
/// `strategy`/`vermerge`/`mobi`/`issubtitle` 属于未在线验证的客户端参数，
/// 由 P1-04 在实测后通过 [extraClientParameters] 注入，不预先写死。
final class KwRequestProfile {
  const KwRequestProfile({
    this.client = 'kt',
    this.searchType = 'music',
    this.responseFormat = 'json',
    this.encoding = 'utf8',
    this.extraClientParameters = const {},
  });

  final String client;
  final String searchType;
  final String responseFormat;
  final String encoding;
  final Map<String, String> extraClientParameters;
}

/// kw 歌单引用。摘要把必要 digest 编进 `digest-{digest}__{id}`，进入详情
/// 使用相同 ID，不能改成名称查询。
final class KwPlaylistRef {
  const KwPlaylistRef({required this.playlistId, this.digest});

  static final _encoded = RegExp(r'^digest-(\d+)__([\S\s]+)$');

  /// digest：8 普通歌单、5 特殊目录、13 专辑型目录。未知 digest 不猜测。
  static const knownDigests = <int>{5, 8, 13};

  factory KwPlaylistRef.parse(String remoteId) {
    final match = _encoded.firstMatch(remoteId);
    if (match == null) {
      return KwPlaylistRef(playlistId: remoteId);
    }
    final digest = int.tryParse(match.group(1)!);
    if (digest == null || !knownDigests.contains(digest)) {
      throw CatalogException(
        AppError(
          code: ErrorCodes.catalogUnsupported,
          message: 'kw 歌单 digest 未接入',
          kind: AppErrorKind.unsupported,
          retryable: false,
          fieldErrors: {'digest': match.group(1)!},
        ),
      );
    }
    return KwPlaylistRef(playlistId: match.group(2)!, digest: digest);
  }

  final String playlistId;
  final int? digest;
}

/// kw 目录策略。
///
/// 本类只负责动作到线协议请求的映射、分页规则和能力声明；HTTP 传输
/// （P1-04）、缓存与调度（P1-03）在各自任务接入。
final class KwCatalogAdapter implements MusicPlatformStrategy {
  @override
  Future<List<PlaylistCategory>> playlistCategories({
    required RequestScope scope,
  }) {
    final catalog = discovery;
    if (catalog == null) {
      throw _unsupported('kw 未接入歌单分类', CatalogOperation.recommendedPlaylists);
    }
    return catalog.categories(scope);
  }

  KwCatalogAdapter({
    required this.transport,
    required this.mapper,
    this.discovery,
    this.profile = const KwRequestProfile(),
    DateTime Function()? clock,
  }) : _clock = clock ?? _systemClock;
  static DateTime _systemClock() => DateTime.now().toUtc();

  /// 搜索 zero-based（`pn = page - 1`）。
  static final PlatformPageRules searchRules = PlatformPageRules(
    firstPage: 0,
    pageSizeMode: PlatformPageSizeMode.variable,
    maxPageSize: 100,
    hasMoreRule: PlatformHasMoreRule.total,
  );

  /// 推荐 one-based（`pn` 从 1）。
  static final PlatformPageRules recommendedRules = PlatformPageRules(
    firstPage: 1,
    pageSizeMode: PlatformPageSizeMode.variable,
    maxPageSize: 100,
    hasMoreRule: PlatformHasMoreRule.total,
  );

  /// 优先使用平台总数；缺失时才按原始条数判断，避免短页提前结束。
  static final PlatformPageRules playlistTrackRules = PlatformPageRules(
    firstPage: 0,
    pageSizeMode: PlatformPageSizeMode.variable,
    maxPageSize: 100,
    hasMoreRule: PlatformHasMoreRule.total,
  );

  static const _pagedOperations = {
    CatalogOperation.search,
    CatalogOperation.recommendedPlaylists,
    CatalogOperation.playlistTracks,
  };

  final KwCatalogTransport transport;
  final KwCatalogMapper mapper;
  final KwDiscoveryCatalog? discovery;
  final DateTime Function() _clock;
  final KwRequestProfile profile;

  @override
  final SourceCode code = SourceCode.kw;

  @override
  String get adapterVersion => '2';

  @override
  CatalogCapabilities get capabilities => CatalogCapabilities(
    sourceCode: SourceCode.kw,
    searchTypes: {SearchType.track, SearchType.playlist},
    recommendedPlaylists: true,
    playlistTracks: true,
    trackDetails: true,
    lyrics: true,
    comments: true,
    charts: discovery != null,
    cover: discovery != null,
  );

  @override
  PlatformPageRules pageRulesFor(CatalogOperation operation) {
    if (operation == CatalogOperation.charts && discovery != null) {
      return recommendedRules;
    }
    if (!_pagedOperations.contains(operation)) {
      throw UnsupportedError(
        'kw ${operation.name} is not a paged catalog operation',
      );
    }
    return switch (operation) {
      CatalogOperation.search => searchRules,
      CatalogOperation.recommendedPlaylists => recommendedRules,
      CatalogOperation.playlistTracks => playlistTrackRules,
      _ => throw UnsupportedError('kw ${operation.name} has no page rules'),
    };
  }

  @override
  Future<CatalogSearchPage> search(
    SearchRequest request, {
    required RequestScope scope,
  }) async {
    _requireSource(request.source);
    if (!capabilities.searchTypes.contains(request.type)) {
      throw _unsupported('kw 未接入该搜索类型', CatalogOperation.search);
    }
    final rules = pageRulesFor(CatalogOperation.search);
    final response = await _send(
      KwCatalogRequest(
        endpoint: KwCatalogEndpoint.search,
        operation: CatalogOperation.search,
        requestedPage: request.page,
        providerPage: rules.providerPage(request.page),
        requestedSize: request.pageSize,
        queryParameters: {
          'all': request.query,
          'pn': '${rules.providerPage(request.page)}',
          'rn': '${rules.effectivePageSize(request.pageSize)}',
          'client': profile.client,
          'ft': request.type == SearchType.playlist
              ? 'playlist'
              : profile.searchType,
          'rformat': profile.responseFormat,
          'encoding': profile.encoding,
          ...profile.extraClientParameters,
        },
      ),
      scope,
    );
    final playlistSearch = request.type == SearchType.playlist;
    final trackMapping = playlistSearch ? null : mapper.mapSearch(response);
    final playlistMapping = playlistSearch
        ? mapper.mapPlaylistSearch(response)
        : null;
    final cursor = PageCursor.fromProvider(
      platform: code,
      rules: rules,
      requestedPage: request.page,
      requestedSize: request.pageSize,
      providerRawCount:
          trackMapping?.providerRawCount ?? playlistMapping!.providerRawCount,
      deduplicatedCount:
          trackMapping?.items.length ?? playlistMapping!.items.length,
      total: trackMapping?.total ?? playlistMapping?.total,
      providerHasMoreFlag:
          trackMapping?.providerHasMoreFlag ??
          playlistMapping?.providerHasMoreFlag,
      nextCursor: trackMapping?.nextCursor ?? playlistMapping?.nextCursor,
    );
    return CatalogSearchPage(
      query: request.query,
      source: code,
      pageInfo: cursor.toPageInfo(),
      tracks: trackMapping?.items ?? const [],
      playlists: playlistMapping?.items ?? const [],
      fetchedAt: response.fetchedAt ?? _clock(),
      stale: response.stale,
      warnings: trackMapping?.warnings ?? playlistMapping?.warnings ?? const [],
    );
  }

  @override
  Future<CatalogPage<Playlist>> recommendedPlaylists(
    CatalogListRequest request, {
    required RequestScope scope,
  }) async {
    _requireSource(request.source);
    if (request.category != null && request.category!.isNotEmpty) {
      if (discovery != null) return discovery!.recommended(request, scope);
      throw _unsupported('kw 未接入歌单分类', CatalogOperation.recommendedPlaylists);
    }
    final rules = pageRulesFor(CatalogOperation.recommendedPlaylists);
    final response = await _send(
      KwCatalogRequest(
        endpoint: KwCatalogEndpoint.recommendedPlaylists,
        operation: CatalogOperation.recommendedPlaylists,
        requestedPage: request.page.page,
        providerPage: rules.providerPage(request.page.page),
        requestedSize: request.page.pageSize,
        queryParameters: {
          'pn': '${rules.providerPage(request.page.page)}',
          'rn': '${rules.effectivePageSize(request.page.pageSize)}',
          'order': request.sort == CatalogSort.newItems ? 'new' : 'hot',
        },
      ),
      scope,
    );
    final mapping = mapper.mapRecommendedPlaylists(response);
    return _page(mapping, rules, request.page, response);
  }

  @override
  Future<Playlist> getPlaylist(
    CatalogEntityKey key, {
    required RequestScope scope,
  }) async {
    _requireSource(key.source);
    if (key.remoteId.startsWith('chart-') && discovery != null) {
      return discovery!.chart(key.remoteId, scope);
    }
    final ref = _playlistRef(key);
    final response = await _send(
      KwCatalogRequest(
        endpoint: KwCatalogEndpoint.playlistDetail,
        operation: CatalogOperation.playlist,
        requestedPage: 1,
        providerPage: 1,
        requestedSize: 1,
        queryParameters: _playlistParameters(ref),
      ),
      scope,
    );
    return mapper.mapPlaylist(response).copyWith(id: key.remoteId);
  }

  @override
  Future<CatalogPage<Track>> getPlaylistTracks(
    CatalogEntityKey key,
    PageRequest page, {
    required RequestScope scope,
  }) async {
    _requireSource(key.source);
    if (key.remoteId.startsWith('chart-') && discovery != null) {
      return discovery!.chartTracks(key.remoteId, page, scope);
    }
    final ref = _playlistRef(key);
    final rules = pageRulesFor(CatalogOperation.playlistTracks);
    final response = await _send(
      KwCatalogRequest(
        endpoint: KwCatalogEndpoint.playlistTracks,
        operation: CatalogOperation.playlistTracks,
        requestedPage: page.page,
        providerPage: rules.providerPage(page.page),
        requestedSize: page.pageSize,
        queryParameters: {
          ..._playlistParameters(ref),
          'pn': '${rules.providerPage(page.page)}',
          'rn': '${rules.effectivePageSize(page.pageSize)}',
        },
      ),
      scope,
    );
    return _page(mapper.mapPlaylistTracks(response), rules, page, response);
  }

  @override
  Future<Track> getTrack(SongKey key, {required RequestScope scope}) async {
    _requireSource(key.sourceCode);
    final response = await _send(
      KwCatalogRequest(
        endpoint: KwCatalogEndpoint.trackDetails,
        operation: CatalogOperation.trackDetails,
        requestedPage: 1,
        providerPage: 1,
        requestedSize: 1,
        queryParameters: {'mid': key.remoteSongId},
      ),
      scope,
    );
    final track = mapper.mapTrack(response);
    if (track.key != key) {
      throw const CatalogException(
        AppError(
          code: ErrorCodes.catalogSchemaChanged,
          message: '歌曲详情与请求 ID 不一致',
          kind: AppErrorKind.validation,
          retryable: false,
        ),
      );
    }
    return track;
  }

  @override
  Future<Artist> getArtist(
    CatalogEntityKey key, {
    required RequestScope scope,
  }) => _notImplemented(CatalogOperation.artist);

  @override
  Future<Album> getAlbum(CatalogEntityKey key, {required RequestScope scope}) =>
      _notImplemented(CatalogOperation.album);

  @override
  Future<CatalogPage<Track>> getArtistTracks(
    CatalogEntityKey key,
    PageRequest page, {
    required RequestScope scope,
  }) => _notImplemented(CatalogOperation.artistTracks);

  @override
  Future<CatalogPage<Track>> getAlbumTracks(
    CatalogEntityKey key,
    PageRequest page, {
    required RequestScope scope,
  }) => _notImplemented(CatalogOperation.albumTracks);

  @override
  Future<CatalogPage<Playlist>> charts(
    CatalogListRequest request, {
    required RequestScope scope,
  }) async {
    _requireSource(request.source);
    if (discovery == null) return _notImplemented(CatalogOperation.charts);
    return discovery!.charts(request, scope);
  }

  @override
  Future<LyricsDocument?> getLyrics(
    Track track, {
    required RequestScope scope,
  }) async {
    _requireTrack(track);
    final response = await _send(
      KwCatalogRequest(
        endpoint: KwCatalogEndpoint.lyrics,
        operation: CatalogOperation.lyrics,
        requestedPage: 1,
        providerPage: 1,
        requestedSize: 1,
        queryParameters: {
          'f': 'web',
          'type': 'lyric',
          'lrcx': '1',
          'rid': track.key.remoteSongId,
          'encode': 'utf8',
        },
      ),
      scope,
    );
    final lines = mapper.mapLyrics(response);
    return LyricsDocument(
      trackKey: track.key,
      lines: lines,
      sourceCode: code,
      fetchedAt: response.fetchedAt ?? _clock(),
    );
  }

  @override
  Future<CommentsDocument> getComments(
    Track track, {
    required CommentSort sort,
    required RequestScope scope,
  }) async {
    _requireTrack(track);
    final hot = sort == CommentSort.hot;
    final response = await _send(
      KwCatalogRequest(
        endpoint: hot
            ? KwCatalogEndpoint.hotComments
            : KwCatalogEndpoint.comments,
        operation: CatalogOperation.comments,
        requestedPage: 1,
        providerPage: 1,
        requestedSize: hot ? 100 : 20,
        queryParameters: {
          'f': 'web',
          'type': hot ? 'get_rec_comment' : 'get_comment',
          'aapiver': '1',
          'prod': 'kwplayer_ar_10.5.2.0',
          'digest': '15',
          'sid': track.key.remoteSongId,
          'start': '0',
          'msgflag': '1',
          'count': hot ? '100' : '20',
          'newver': '3',
          'uid': '0',
        },
      ),
      scope,
    );
    final mapped = mapper.mapComments(response, sort: sort);
    return CommentsDocument(
      trackKey: track.key,
      items: mapped.items,
      total: mapped.total,
      sort: sort,
      fetchedAt: response.fetchedAt ?? _clock(),
    );
  }

  @override
  Future<CoverResource?> getCover(Track track, {required RequestScope scope}) {
    if (track.key.sourceCode != code) {
      throw FormatException('Track belongs to a different source');
    }
    final catalog = discovery;
    if (catalog == null) return _notImplemented(CatalogOperation.cover);
    return catalog.songCover(track.key.remoteSongId, scope);
  }

  Future<KwCatalogResponse> _send(
    KwCatalogRequest request,
    RequestScope scope,
  ) => transport.send(request, scope: scope);

  void _requireTrack(Track track) {
    if (track.key.sourceCode != code) {
      throw const FormatException('Track belongs to a different source');
    }
  }

  CatalogPage<T> _page<T>(
    KwPageMapping<T> mapping,
    PlatformPageRules rules,
    PageRequest page,
    KwCatalogResponse response,
  ) {
    final cursor = PageCursor.fromProvider(
      platform: code,
      rules: rules,
      requestedPage: page.page,
      requestedSize: page.pageSize,
      providerRawCount: mapping.providerRawCount,
      deduplicatedCount: mapping.items.length,
      total: mapping.total,
      providerHasMoreFlag: mapping.providerHasMoreFlag,
      nextCursor: mapping.nextCursor,
    );
    return CatalogPage<T>(
      items: mapping.items,
      pageInfo: cursor.toPageInfo(),
      fetchedAt: response.fetchedAt ?? _clock(),
      stale: response.stale,
      warnings: mapping.warnings,
    );
  }

  KwPlaylistRef _playlistRef(CatalogEntityKey key) {
    if (key.kind != CatalogEntityKind.playlist) {
      throw FormatException(
        'kw playlist operations require a playlist entity key',
      );
    }
    return KwPlaylistRef.parse(key.remoteId);
  }

  Map<String, String> _playlistParameters(KwPlaylistRef ref) => {
    'id': ref.playlistId,
    if (ref.digest != null) 'digest': '${ref.digest}',
  };

  void _requireSource(SourceCode source) {
    if (source != code) {
      throw FormatException('kw adapter received source ${source.value}');
    }
  }

  CatalogException _unsupported(String reason, CatalogOperation operation) =>
      CatalogException(
        AppError(
          code: ErrorCodes.catalogUnsupported,
          message: reason,
          kind: AppErrorKind.unsupported,
          retryable: false,
          fieldErrors: {'platform': code.value, 'operation': operation.name},
        ),
      );

  Future<T> _notImplemented<T>(CatalogOperation operation) =>
      Future.error(_unsupported('kw 未接入该目录能力', operation));
}
