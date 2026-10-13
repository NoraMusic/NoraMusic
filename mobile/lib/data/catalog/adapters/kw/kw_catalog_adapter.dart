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

/// 酷我（kw）客户端参数集中在 profile，不散落到页面或 UseCase。
///
/// 这里只放已文档化的核心参数。参考快照中的 `uid`/`ver`/`vipver`/
/// `strategy`/`vermerge`/`mobi`/`issubtitle` 属于未在线验证的客户端参数，
/// 由 P1-04 在实测后通过 [extraClientParameters] 注入，不预先写死。
final class KwRequestProfile {
  /// 构造酷我客户端参数集合，默认值即线上验证过的搜索接口公共参数。
  const KwRequestProfile({
    this.client = 'kt',
    this.searchType = 'music',
    this.responseFormat = 'json',
    this.encoding = 'utf8',
    this.extraClientParameters = const {},
  });

  /// 客户端标识（client 参数），'kt' 为网页端搜索常用值。
  final String client;

  /// 搜索类型（ft 参数），music 表示曲目搜索。
  final String searchType;

  /// 期望响应格式（rformat 参数）。
  final String responseFormat;

  /// 请求编码（encoding 参数）。
  final String encoding;

  /// 实测后追加的客户端参数，不参与编译期约定。
  final Map<String, String> extraClientParameters;
}

/// 酷我（kw）歌单引用。摘要把必要 digest 编进 `digest-{digest}__{id}`，进入详情
/// 使用相同 ID，不能改成名称查询。
final class KwPlaylistRef {
  /// 直接以歌单 id（可选 digest）构造引用。
  const KwPlaylistRef({required this.playlistId, this.digest});

  /// 匹配 `digest-{digest}__{id}` 编码形式的正则。
  static final _encoded = RegExp(r'^digest-(\d+)__([\S\s]+)$');

  /// digest：8 普通歌单、5 特殊目录、13 专辑型目录。未知 digest 不猜测。
  static const knownDigests = <int>{5, 8, 13};

  /// 解析远端 id：带 digest 前缀时拆出并校验白名单，未知 digest 抛不支持；
  /// 普通 id 原样作为歌单 id。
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

  /// 酷我歌单原始 id。
  final String playlistId;

  /// 目录类型 digest；普通歌单为 8，无 digest 的原始歌单为 null。
  final int? digest;
}

/// 酷我（kw）目录策略。
///
/// 本类只负责动作到线协议请求的映射、分页规则和能力声明；HTTP 传输
/// （P1-04）、缓存与调度（P1-03）在各自任务接入。
final class KwCatalogAdapter implements MusicPlatformStrategy {
  /// 酷我歌单分类：委托发现目录（discovery）取分类树，未注入时视为未接入。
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

  /// 构造酷我适配器；transport 负责线协议请求，mapper 负责响应映射，
  /// discovery 可选注入以启用榜单/封面/分类能力，clock 便于测试注入时间。
  KwCatalogAdapter({
    required this.transport,
    required this.mapper,
    this.discovery,
    this.profile = const KwRequestProfile(),
    DateTime Function()? clock,
  }) : _clock = clock ?? _systemClock;

  /// 系统时钟：统一取 UTC 时间作为缺省 fetchedAt。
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

  /// 酷我支持分页的目录操作集合。
  static const _pagedOperations = {
    CatalogOperation.search,
    CatalogOperation.recommendedPlaylists,
    CatalogOperation.playlistTracks,
  };

  /// 酷我目录传输层（请求构造 + 响应获取）。
  final KwCatalogTransport transport;

  /// 酷我 JSON 响应到领域模型的映射器。
  final KwCatalogMapper mapper;

  /// 可选的发现类目录（榜单、分类、封面），未注入时相关能力关闭。
  final KwDiscoveryCatalog? discovery;

  /// 时间源，用于补全响应缺失的 fetchedAt。
  final DateTime Function() _clock;

  /// 酷我客户端公共参数集合。
  final KwRequestProfile profile;

  /// 本平台平台码：酷我。
  @override
  final SourceCode code = SourceCode.kw;

  /// 同 ID 详情查询与歌曲时长解析的缓存版本。
  @override
  String get adapterVersion => '3';

  /// 能力声明：支持曲目/歌单搜索、推荐歌单、歌单曲目、详情、歌词、评论；
  /// 榜单与封面取决于是否注入 discovery。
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

  /// 酷我分页规则分发：榜单复用推荐规则（one-based）；
  /// 搜索与歌单曲目是 zero-based 页码，推荐为 one-based，其余操作抛错。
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

  /// 酷我搜索：按请求类型切 ft（playlist 或 music），用 all 传关键词，
  /// pn/rn 走 zero-based 页码；结果按曲目/歌单两条映射分支组装游标。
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

  /// 酷我推荐歌单：带分类过滤时走 discovery 的分类推荐接口，
  /// 否则用 order=hot/new 直连推荐列表接口。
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

  /// 酷我歌单详情：`chart-` 前缀路由到榜单接口；
  /// 普通歌单按解析出的 id（+digest）查询，并把返回歌单的 id 归一为请求的远端 id。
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

  /// 酷我歌单曲目：`chart-` 前缀路由到榜单曲目；
  /// 普通歌单在歌单参数上追加 zero-based pn/rn 分页。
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

  /// 酷我歌曲详情：用 rid 按同 ID 查询，并校验返回条目的 key 与请求一致，
  /// 防止平台串单。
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
        queryParameters: {
          'rid': 'MUSIC_${key.remoteSongId}',
          'ft': profile.searchType,
          'rformat': profile.responseFormat,
          'encoding': profile.encoding,
          'client': profile.client,
          ...profile.extraClientParameters,
        },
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

  /// 酷我未接入歌手详情。
  @override
  Future<Artist> getArtist(
    CatalogEntityKey key, {
    required RequestScope scope,
  }) => _notImplemented(CatalogOperation.artist);

  /// 酷我未接入专辑详情。
  @override
  Future<Album> getAlbum(CatalogEntityKey key, {required RequestScope scope}) =>
      _notImplemented(CatalogOperation.album);

  /// 酷我未接入歌手曲目列表。
  @override
  Future<CatalogPage<Track>> getArtistTracks(
    CatalogEntityKey key,
    PageRequest page, {
    required RequestScope scope,
  }) => _notImplemented(CatalogOperation.artistTracks);

  /// 酷我未接入专辑曲目列表。
  @override
  Future<CatalogPage<Track>> getAlbumTracks(
    CatalogEntityKey key,
    PageRequest page, {
    required RequestScope scope,
  }) => _notImplemented(CatalogOperation.albumTracks);

  /// 酷我榜单列表：完全依赖 discovery，未注入时视为未接入。
  @override
  Future<CatalogPage<Playlist>> charts(
    CatalogListRequest request, {
    required RequestScope scope,
  }) async {
    _requireSource(request.source);
    if (discovery == null) return _notImplemented(CatalogOperation.charts);
    return discovery!.charts(request, scope);
  }

  /// 酷我歌词：用 rid（歌曲 rid）请求 web 端 lrcx 格式歌词，行解析由 mapper 完成。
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

  /// 酷我评论：热门与最新走不同端点及 type（get_rec_comment/get_comment），
  /// sid 为歌曲 rid；热门一次取 100 条，最新取 20 条。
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

  /// 酷我封面：走 discovery 的歌曲封面接口，未注入 discovery 时视为未接入。
  @override
  Future<CoverResource?> getCover(Track track, {required RequestScope scope}) {
    if (track.key.sourceCode != code) {
      throw FormatException('Track belongs to a different source');
    }
    final catalog = discovery;
    if (catalog == null) return _notImplemented(CatalogOperation.cover);
    return catalog.songCover(track.key.remoteSongId, scope);
  }

  /// 统一出口：把已构造好的线协议请求交给传输层执行。
  Future<KwCatalogResponse> _send(
    KwCatalogRequest request,
    RequestScope scope,
  ) => transport.send(request, scope: scope);

  /// 校验 track 属于酷我，避免把别的平台歌曲传给酷我歌词/评论接口。
  void _requireTrack(Track track) {
    if (track.key.sourceCode != code) {
      throw const FormatException('Track belongs to a different source');
    }
  }

  /// 把 mapper 的分页映射结果与平台侧计数组装成统一 CatalogPage。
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

  /// 从实体键解析酷我歌单引用（含 digest 编码），非歌单键直接拒绝。
  KwPlaylistRef _playlistRef(CatalogEntityKey key) {
    if (key.kind != CatalogEntityKind.playlist) {
      throw FormatException(
        'kw playlist operations require a playlist entity key',
      );
    }
    return KwPlaylistRef.parse(key.remoteId);
  }

  /// 生成歌单查询参数：id 必填，digest 仅在歌单引用携带时追加。
  Map<String, String> _playlistParameters(KwPlaylistRef ref) => {
    'id': ref.playlistId,
    if (ref.digest != null) 'digest': '${ref.digest}',
  };

  /// 校验请求来源必须是酷我。
  void _requireSource(SourceCode source) {
    if (source != code) {
      throw FormatException('kw adapter received source ${source.value}');
    }
  }

  /// 构造"酷我未接入该能力"的目录异常，附带平台与操作上下文。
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

  /// 以异常 Future 形式返回"未接入"，适配返回 Future 的接口方法。
  Future<T> _notImplemented<T>(CatalogOperation operation) =>
      Future.error(_unsupported('kw 未接入该目录能力', operation));
}
