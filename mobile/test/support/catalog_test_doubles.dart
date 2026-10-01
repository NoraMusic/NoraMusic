import 'package:noramusic/data/catalog/adapters/kw/kw_catalog_transport.dart';
import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/comments.dart';
import 'package:noramusic/domain/models/catalog_entities.dart';
import 'package:noramusic/domain/models/catalog_operation.dart';
import 'package:noramusic/domain/models/cover_resource.dart';
import 'package:noramusic/domain/models/lyrics.dart';
import 'package:noramusic/domain/models/platform_page_rules.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/domain/models/playlist_category.dart';
import 'package:noramusic/domain/services/music_platform_strategy.dart';

final DateTime testNow = DateTime.utc(2026, 9, 25, 12);

RequestScope testScope({int generation = 1, String requestId = 'req-1'}) =>
    RequestScope(
      requestId: requestId,
      generation: generation,
      deadline: testNow.add(const Duration(seconds: 15)),
      cancellation: CancellationSignal(),
    );

Track fakeTrack({
  String remoteSongId = '100001',
  String title = '受控测试歌曲',
  SourceCode source = SourceCode.kw,
}) => Track(
  key: SongKey(sourceCode: source, remoteSongId: remoteSongId),
  title: title,
  artists: const [ArtistRef(name: '测试作者')],
  sourceLabel: source.value,
  createdAt: testNow,
  updatedAt: testNow,
);

Playlist fakePlaylist({String id = 'digest-8__7001'}) => Playlist(
  id: id,
  kind: PlaylistKind.publicRecommendation,
  title: '受控测试歌单',
  sourceCode: SourceCode.kw,
  createdAt: testNow,
  updatedAt: testNow,
);

/// 记录调用的受控策略，用于证明页面/仓储只依赖统一契约。
final class RecordingPlatformStrategy implements MusicPlatformStrategy {
  @override
  Future<List<PlaylistCategory>> playlistCategories({
    required RequestScope scope,
  }) async => [];
  RecordingPlatformStrategy({
    required SourceCode platform,
    CatalogCapabilities? capabilities,
    PlatformPageRules? rules,
    this.failure,
  }) : code = platform,
       capabilities =
           capabilities ??
           CatalogCapabilities(
             sourceCode: platform,
             searchTypes: const {SearchType.track},
             recommendedPlaylists: true,
             playlistTracks: true,
             trackDetails: true,
           ),
       rules =
           rules ??
           PlatformPageRules(
             firstPage: 1,
             pageSizeMode: PlatformPageSizeMode.variable,
             maxPageSize: 100,
             hasMoreRule: PlatformHasMoreRule.itemCount,
           );

  @override
  final SourceCode code;

  @override
  final CatalogCapabilities capabilities;

  final PlatformPageRules rules;

  /// 设置后所有请求都以该结构化错误失败，用于验证失败不被吞成空列表。
  AppError? failure;

  final List<CatalogOperation> calls = [];

  SearchRequest? lastSearch;
  PageRequest? lastPage;
  CatalogListRequest? lastListRequest;

  @override
  String get adapterVersion => 'fake-1';

  @override
  PlatformPageRules pageRulesFor(CatalogOperation operation) => rules;

  Never _fail(CatalogOperation operation) {
    calls.add(operation);
    throw CatalogException(
      failure ??
          AppError(
            code: ErrorCodes.catalogUnavailable,
            message: '受控失败',
            kind: AppErrorKind.network,
            retryable: true,
            fieldErrors: {'operation': operation.name},
          ),
    );
  }

  @override
  Future<CatalogSearchPage> search(
    SearchRequest request, {
    required RequestScope scope,
  }) async {
    if (failure != null) _fail(CatalogOperation.search);
    calls.add(CatalogOperation.search);
    lastSearch = request;
    return CatalogSearchPage(
      query: request.query,
      source: code,
      pageInfo: PageInfo(
        page: request.page,
        pageSize: request.pageSize,
        total: 1,
        hasMore: false,
      ),
      tracks: [fakeTrack(source: code)],
      fetchedAt: testNow,
    );
  }

  @override
  Future<CatalogPage<Playlist>> recommendedPlaylists(
    CatalogListRequest request, {
    required RequestScope scope,
  }) async {
    if (failure != null) _fail(CatalogOperation.recommendedPlaylists);
    calls.add(CatalogOperation.recommendedPlaylists);
    lastListRequest = request;
    return CatalogPage<Playlist>(
      items: [fakePlaylist()],
      pageInfo: PageInfo(
        page: request.page.page,
        pageSize: request.page.pageSize,
        hasMore: false,
      ),
      fetchedAt: testNow,
    );
  }

  @override
  Future<Playlist> getPlaylist(
    CatalogEntityKey key, {
    required RequestScope scope,
  }) async {
    if (failure != null) _fail(CatalogOperation.playlist);
    calls.add(CatalogOperation.playlist);
    return fakePlaylist(id: key.remoteId);
  }

  @override
  Future<CatalogPage<Track>> getPlaylistTracks(
    CatalogEntityKey key,
    PageRequest page, {
    required RequestScope scope,
  }) async {
    if (failure != null) _fail(CatalogOperation.playlistTracks);
    calls.add(CatalogOperation.playlistTracks);
    lastPage = page;
    return CatalogPage<Track>(
      items: [fakeTrack(source: code)],
      pageInfo: PageInfo(
        page: page.page,
        pageSize: page.pageSize,
        hasMore: false,
      ),
      fetchedAt: testNow,
    );
  }

  @override
  Future<Track> getTrack(SongKey key, {required RequestScope scope}) async {
    if (failure != null) _fail(CatalogOperation.trackDetails);
    calls.add(CatalogOperation.trackDetails);
    return fakeTrack(remoteSongId: key.remoteSongId, source: key.sourceCode);
  }

  @override
  Future<Artist> getArtist(
    CatalogEntityKey key, {
    required RequestScope scope,
  }) async {
    if (failure != null) _fail(CatalogOperation.artist);
    calls.add(CatalogOperation.artist);
    return Artist(
      id: key.remoteId,
      sourceCode: key.source,
      remoteId: key.remoteId,
      name: '测试歌手',
    );
  }

  @override
  Future<Album> getAlbum(
    CatalogEntityKey key, {
    required RequestScope scope,
  }) async {
    if (failure != null) _fail(CatalogOperation.album);
    calls.add(CatalogOperation.album);
    return Album(
      id: key.remoteId,
      sourceCode: key.source,
      remoteId: key.remoteId,
      title: '测试专辑',
      artists: const [ArtistRef(name: '测试作者')],
    );
  }

  @override
  Future<CatalogPage<Track>> getArtistTracks(
    CatalogEntityKey key,
    PageRequest page, {
    required RequestScope scope,
  }) async {
    if (failure != null) _fail(CatalogOperation.artistTracks);
    calls.add(CatalogOperation.artistTracks);
    return CatalogPage<Track>(
      items: [fakeTrack(source: code)],
      pageInfo: PageInfo(
        page: page.page,
        pageSize: page.pageSize,
        hasMore: false,
      ),
      fetchedAt: testNow,
    );
  }

  @override
  Future<CatalogPage<Track>> getAlbumTracks(
    CatalogEntityKey key,
    PageRequest page, {
    required RequestScope scope,
  }) async {
    if (failure != null) _fail(CatalogOperation.albumTracks);
    calls.add(CatalogOperation.albumTracks);
    return CatalogPage<Track>(
      items: [fakeTrack(source: code)],
      pageInfo: PageInfo(
        page: page.page,
        pageSize: page.pageSize,
        hasMore: false,
      ),
      fetchedAt: testNow,
    );
  }

  @override
  Future<CatalogPage<Playlist>> charts(
    CatalogListRequest request, {
    required RequestScope scope,
  }) async {
    if (failure != null) _fail(CatalogOperation.charts);
    calls.add(CatalogOperation.charts);
    return CatalogPage<Playlist>(
      items: [fakePlaylist()],
      pageInfo: PageInfo(
        page: request.page.page,
        pageSize: request.page.pageSize,
        hasMore: false,
      ),
      fetchedAt: testNow,
    );
  }

  @override
  Future<LyricsDocument?> getLyrics(
    Track track, {
    required RequestScope scope,
  }) async {
    if (failure != null) _fail(CatalogOperation.lyrics);
    calls.add(CatalogOperation.lyrics);
    return null;
  }

  @override
  Future<CommentsDocument> getComments(
    Track track, {
    required CommentSort sort,
    required RequestScope scope,
  }) async {
    if (failure != null) _fail(CatalogOperation.comments);
    calls.add(CatalogOperation.comments);
    return CommentsDocument(
      trackKey: track.key,
      items: const [],
      total: 0,
      sort: sort,
      fetchedAt: testNow,
    );
  }

  @override
  Future<CoverResource?> getCover(
    Track track, {
    required RequestScope scope,
  }) async {
    if (failure != null) _fail(CatalogOperation.cover);
    calls.add(CatalogOperation.cover);
    return null;
  }
}

/// 记录 kw 请求的受控传输，用于断言线协议页码和查询参数。
final class RecordingKwTransport implements KwCatalogTransport {
  RecordingKwTransport({
    this.response = const KwCatalogResponse(statusCode: 200),
  });

  KwCatalogResponse response;
  final List<KwCatalogRequest> requests = [];

  @override
  Future<KwCatalogResponse> send(
    KwCatalogRequest request, {
    required RequestScope scope,
  }) async {
    requests.add(request);
    return response;
  }
}

/// 返回可配置映射结果的受控 mapper，让分页契约测试与真实字段映射解耦。
final class StubKwMapper implements KwCatalogMapper {
  StubKwMapper({
    this.search = const KwPageMapping(items: [], providerRawCount: 0),
    this.playlistSearch = const KwPageMapping(items: [], providerRawCount: 0),
    this.recommended = const KwPageMapping(items: [], providerRawCount: 0),
    this.playlistTracks = const KwPageMapping(items: [], providerRawCount: 0),
  });

  KwPageMapping<Track> search;
  KwPageMapping<Playlist> playlistSearch;
  KwPageMapping<Playlist> recommended;
  KwPageMapping<Track> playlistTracks;

  @override
  KwPageMapping<Track> mapSearch(KwCatalogResponse response) => search;

  @override
  KwPageMapping<Playlist> mapPlaylistSearch(KwCatalogResponse response) =>
      playlistSearch;

  @override
  KwPageMapping<Playlist> mapRecommendedPlaylists(KwCatalogResponse response) =>
      recommended;

  @override
  KwPageMapping<Track> mapPlaylistTracks(KwCatalogResponse response) =>
      playlistTracks;

  @override
  Playlist mapPlaylist(KwCatalogResponse response) => fakePlaylist();

  @override
  Track mapTrack(KwCatalogResponse response) => fakeTrack();

  @override
  List<LyricLine> mapLyrics(KwCatalogResponse response) => const [];

  @override
  KwCommentsMapping mapComments(
    KwCatalogResponse response, {
    CommentSort sort = CommentSort.hot,
  }) => const KwCommentsMapping(items: [], total: 0);
}
