import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/domain/repositories/music_catalog_repository.dart';
import 'package:noramusic/features/catalog/application/catalog_search.dart';

import '../../support/catalog_test_doubles.dart';

class _Repository implements MusicCatalogRepository {
  final calls = <SearchRequest>[];
  bool nativeArtist = false;
  bool playlistSupported = false;
  late Future<CatalogSearchPage> Function(SearchRequest) respond;

  @override
  CatalogCapabilities capabilities(SourceCode source) => CatalogCapabilities(
    sourceCode: source,
    searchTypes: source.value == 'mg'
        ? const {}
        : playlistSupported && source == SourceCode.kw
        ? const {SearchType.track, SearchType.playlist}
        : nativeArtist
        ? const {SearchType.track, SearchType.artist}
        : const {SearchType.track},
  );

  @override
  Future<CatalogSearchPage> search(
    SearchRequest request, {
    required RequestScope scope,
  }) {
    calls.add(request);
    return respond(request);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late _Repository repository;
  final kw = SourceCode.kw;
  final kg = SourceCode('kg');
  final mg = SourceCode('mg');
  setUp(() => repository = _Repository());

  CatalogSearchPage result(SearchRequest request, {bool more = false}) =>
      CatalogSearchPage(
        query: request.query,
        source: request.source,
        pageInfo: PageInfo(
          page: request.page,
          pageSize: request.pageSize,
          hasMore: more,
        ),
        tracks: [
          fakeTrack(source: request.source, remoteSongId: '${request.page}'),
        ],
        fetchedAt: DateTime.utc(2026, 9, 25),
      );

  Future<CatalogSearchResult> search({
    int page = 1,
    Map<SourceCode, int?>? nextPages,
    Map<SourceCode, List<Track>> bufferedTracks = const {},
  }) => searchCatalog(
    repository: repository,
    request: SearchRequest(
      query: 'test',
      source: SourceCode('all'),
      page: page,
    ),
    scope: RequestScope(
      requestId: 'aggregate-test',
      generation: 1,
      deadline: DateTime.now().toUtc().add(const Duration(seconds: 15)),
      cancellation: CancellationSignal(),
    ),
    registeredSources: [kw, kg, mg],
    nextPages: nextPages,
    bufferedTracks: bufferedTracks,
  );

  test('searches supported sources and retains source identities', () async {
    repository.respond = (request) async => result(request);
    final found = await search();
    expect(repository.calls.map((item) => item.source), [kw, kg]);
    expect(found.page.tracks.map((track) => track.key.sourceCode), [kw, kg]);
    expect(found.nextPages, isEmpty);
  });

  test('only unfinished sources advance to the next page', () async {
    repository.respond = (request) async =>
        result(request, more: request.source == kg && request.page == 1);
    final first = await search();
    expect(first.page.pageInfo.hasMore, isTrue);
    final second = await search(page: 2, nextPages: first.nextPages);
    expect(repository.calls.map((item) => (item.source, item.page)), [
      (kw, 1),
      (kg, 1),
      (kg, 2),
    ]);
    expect(second.page.pageInfo.hasMore, isFalse);
  });

  test(
    'interleaves five tracks per source and retains fixed-size page overflow',
    () async {
      repository.respond = (request) async => CatalogSearchPage(
        query: request.query,
        source: request.source,
        pageInfo: PageInfo(page: request.page, pageSize: 20, hasMore: false),
        tracks: [
          for (var index = 1; index <= 7; index++)
            fakeTrack(source: request.source, remoteSongId: '$index'),
        ],
        fetchedAt: DateTime.utc(2026, 9, 25),
      );
      final first = await search();
      expect(repository.calls.map((call) => call.pageSize), [20, 20]);
      expect(first.page.tracks.map((track) => track.key.sourceCode), [
        kw,
        kg,
        kw,
        kg,
        kw,
        kg,
        kw,
        kg,
        kw,
        kg,
      ]);
      expect(first.page.tracks.map((track) => track.key.remoteSongId), [
        '1',
        '1',
        '2',
        '2',
        '3',
        '3',
        '4',
        '4',
        '5',
        '5',
      ]);
      expect(first.page.pageInfo.hasMore, isTrue);

      final second = await search(
        page: 2,
        nextPages: first.nextPages,
        bufferedTracks: first.bufferedTracks,
      );
      expect(repository.calls, hasLength(2));
      expect(second.page.tracks.map((track) => track.key.remoteSongId), [
        '6',
        '6',
        '7',
        '7',
      ]);
      expect(second.page.pageInfo.hasMore, isFalse);
    },
  );

  test('fetches provider page two only after four batches of twenty', () async {
    repository.respond = (request) async => CatalogSearchPage(
      query: request.query,
      source: request.source,
      pageInfo: PageInfo(
        page: request.page,
        pageSize: 20,
        hasMore: request.page == 1,
      ),
      tracks: [
        for (var index = 1; index <= 20; index++)
          fakeTrack(
            source: request.source,
            remoteSongId: '${(request.page - 1) * 20 + index}',
          ),
      ],
      fetchedAt: DateTime.utc(2026, 9, 25),
    );
    var batch = await search();
    for (var page = 2; page <= 4; page++) {
      batch = await search(
        page: page,
        nextPages: batch.nextPages,
        bufferedTracks: batch.bufferedTracks,
      );
    }
    expect(repository.calls.map((call) => call.page), [1, 1]);
    expect(batch.page.tracks.first.key.remoteSongId, '16');
    final fifth = await search(
      page: 5,
      nextPages: batch.nextPages,
      bufferedTracks: batch.bufferedTracks,
    );
    expect(repository.calls.map((call) => call.page), [1, 1, 2, 2]);
    expect(fifth.page.tracks.first.key.remoteSongId, '21');
  });

  test('partial failure keeps the failed source at its current page', () async {
    repository.respond = (request) async {
      if (request.source == kg && request.page == 1) {
        throw const CatalogException(
          AppError(
            code: ErrorCodes.catalogUnavailable,
            message: 'offline',
            kind: AppErrorKind.network,
            retryable: true,
          ),
        );
      }
      return result(request);
    };
    final first = await search();
    expect(first.page.tracks.single.key.sourceCode, kw);
    expect(first.page.warnings, hasLength(1));
    expect(first.nextPages, {kg: 1});
    repository.respond = (request) async => result(request);
    final second = await search(page: 2, nextPages: first.nextPages);
    expect(second.page.tracks.single.key.sourceCode, kg);
    expect(repository.calls.last.page, 1);
  });

  test('all sources failing surfaces an error', () async {
    repository.respond = (_) async => throw StateError('offline');
    await expectLater(search(), throwsA(isA<CatalogException>()));
  });

  test(
    'artist search uses supported track search and keeps source identity',
    () async {
      repository.respond = (request) async => CatalogSearchPage(
        query: request.query,
        source: request.source,
        pageInfo: PageInfo(page: request.page, pageSize: 20, hasMore: false),
        tracks: [
          Track(
            key: SongKey(sourceCode: request.source, remoteSongId: 'song'),
            title: '一首歌',
            artists: [
              ArtistRef(name: '测试歌手', remoteId: 'singer-1'),
              const ArtistRef(name: '其他人'),
            ],
            sourceLabel: request.source.value,
            createdAt: DateTime.utc(2026),
            updatedAt: DateTime.utc(2026),
          ),
        ],
        fetchedAt: DateTime.utc(2026),
      );
      final found = await searchCatalog(
        repository: repository,
        request: SearchRequest(
          query: '测试歌手',
          source: SourceCode('all'),
          type: SearchType.artist,
        ),
        scope: testScope(),
        registeredSources: [kw, kg, mg],
      );
      expect(repository.calls.map((request) => request.type), [
        SearchType.track,
        SearchType.track,
      ]);
      expect(found.page.tracks, isEmpty);
      expect(found.page.artists.map((artist) => artist.sourceCode), [kw, kg]);
      expect(found.page.artists.map((artist) => artist.remoteId), [
        'singer-1',
        'singer-1',
      ]);
    },
  );

  test('single-source artist search filters unrelated artists', () async {
    repository.respond = (request) async => CatalogSearchPage(
      query: request.query,
      source: request.source,
      pageInfo: PageInfo(page: request.page, pageSize: 20, hasMore: true),
      artists: const [ArtistRef(name: '无关歌手')],
      tracks: [fakeTrack(source: request.source)],
      fetchedAt: DateTime.utc(2026),
    );
    final found = await searchCatalog(
      repository: repository,
      request: SearchRequest(query: '目标', source: kw, type: SearchType.artist),
      scope: testScope(),
      registeredSources: const [],
    );
    expect(repository.calls.single.type, SearchType.track);
    expect(found.page.artists, isEmpty);
    expect(found.page.tracks, isEmpty);
    expect(found.page.pageInfo.hasMore, isTrue);
  });

  test('uses native artist search when a platform supports it', () async {
    repository.nativeArtist = true;
    repository.respond = (request) async => CatalogSearchPage(
      query: request.query,
      source: request.source,
      pageInfo: PageInfo(page: request.page, pageSize: 20, hasMore: false),
      artists: const [ArtistRef(name: '目标歌手', remoteId: 'artist-1')],
      fetchedAt: DateTime.utc(2026),
    );
    final found = await searchCatalog(
      repository: repository,
      request: SearchRequest(query: '目标', source: kw, type: SearchType.artist),
      scope: testScope(),
      registeredSources: const [],
    );
    expect(repository.calls.single.type, SearchType.artist);
    expect(found.page.artists.single.remoteId, 'artist-1');
  });

  test('aggregate playlist search only queries supported sources', () async {
    repository.playlistSupported = true;
    repository.respond = (request) async => CatalogSearchPage(
      query: request.query,
      source: request.source,
      pageInfo: PageInfo(page: request.page, pageSize: 20, hasMore: false),
      playlists: [fakePlaylist(id: 'digest-8__7001')],
      fetchedAt: DateTime.utc(2026),
    );
    final found = await searchCatalog(
      repository: repository,
      request: SearchRequest(
        query: '民谣',
        source: SourceCode('all'),
        type: SearchType.playlist,
      ),
      scope: testScope(),
      registeredSources: [kw, kg, mg],
    );
    expect(repository.calls.map((request) => (request.source, request.type)), [
      (kw, SearchType.playlist),
    ]);
    expect(found.page.playlists.single.id, 'digest-8__7001');
    expect(found.page.tracks, isEmpty);
  });
}
