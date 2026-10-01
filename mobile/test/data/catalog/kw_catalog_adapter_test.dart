import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/data/catalog/adapters/kw/kw_catalog_adapter.dart';
import 'package:noramusic/data/catalog/adapters/kw/kw_catalog_transport.dart';
import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/catalog_operation.dart';
import 'package:noramusic/domain/models/page_cursor.dart';
import 'package:noramusic/domain/models/platform_page_rules.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';

import '../../support/catalog_test_doubles.dart';

void main() {
  late RecordingKwTransport transport;
  late StubKwMapper mapper;
  late KwCatalogAdapter adapter;

  setUp(() {
    transport = RecordingKwTransport();
    mapper = StubKwMapper();
    adapter = KwCatalogAdapter(
      transport: transport,
      mapper: mapper,
      clock: () => testNow,
    );
  });

  group('能力声明', () {
    test('kw 只声明已接入的能力，未接入项保持 false', () {
      final capabilities = adapter.capabilities;
      expect(capabilities.sourceCode, SourceCode.kw);
      expect(capabilities.searchTypes, {SearchType.track, SearchType.playlist});
      expect(capabilities.recommendedPlaylists, isTrue);
      expect(capabilities.playlistTracks, isTrue);
      expect(capabilities.trackDetails, isTrue);
      expect(capabilities.artistDetails, isFalse);
      expect(capabilities.albumDetails, isFalse);
      expect(capabilities.artistTracks, isFalse);
      expect(capabilities.albumTracks, isFalse);
      expect(capabilities.charts, isFalse);
      expect(capabilities.lyrics, isTrue);
      expect(capabilities.comments, isTrue);
      expect(capabilities.cover, isFalse);
      expect(adapter.adapterVersion, '2');
    });

    test('分页动作返回线协议规则，非分页动作明确抛不支持', () {
      expect(
        adapter.pageRulesFor(CatalogOperation.search).pageBase,
        PageBase.zeroBased,
      );
      expect(
        adapter.pageRulesFor(CatalogOperation.recommendedPlaylists).pageBase,
        PageBase.oneBased,
      );
      expect(
        adapter.pageRulesFor(CatalogOperation.playlistTracks).pageBase,
        PageBase.zeroBased,
      );
      expect(
        adapter.pageRulesFor(CatalogOperation.playlistTracks).hasMoreRule,
        PlatformHasMoreRule.total,
      );
      expect(
        () => adapter.pageRulesFor(CatalogOperation.trackDetails),
        throwsUnsupportedError,
      );
      expect(
        () => adapter.pageRulesFor(CatalogOperation.lyrics),
        throwsUnsupportedError,
      );
    });
  });

  group('搜索线协议页码', () {
    test('搜索 pn 从 0 开始（领域第 1 页 -> pn=0）', () async {
      await adapter.search(
        SearchRequest(query: '受控测试', source: SourceCode.kw),
        scope: testScope(),
      );

      final request = transport.requests.single;
      expect(request.endpoint, KwCatalogEndpoint.search);
      expect(request.queryParameters['pn'], '0');
      expect(request.queryParameters['all'], '受控测试');
      expect(request.queryParameters['rn'], '20');
    });

    test('搜索第 3 页 -> pn=2，请求对象同时保留领域页与线协议页', () async {
      await adapter.search(
        SearchRequest(query: '受控测试', page: 3, source: SourceCode.kw),
        scope: testScope(),
      );

      final request = transport.requests.single;
      expect(request.requestedPage, 3);
      expect(request.providerPage, 2);
      expect(request.queryParameters['pn'], '2');
    });

    test('歌单搜索使用 playlist 类型并返回可进入详情的歌单', () async {
      mapper.playlistSearch = KwPageMapping(
        items: [fakePlaylist(id: 'digest-8__7001')],
        providerRawCount: 1,
        total: 50,
      );
      final result = await adapter.search(
        SearchRequest(
          query: '民谣',
          source: SourceCode.kw,
          type: SearchType.playlist,
          page: 2,
        ),
        scope: testScope(),
      );
      expect(transport.requests.single.queryParameters['ft'], 'playlist');
      expect(transport.requests.single.queryParameters['pn'], '1');
      expect(result.playlists.single.id, 'digest-8__7001');
      expect(result.pageInfo.hasMore, isTrue);
    });

    test('客户端参数集中在 profile，不散落到调用点', () async {
      final customized = KwCatalogAdapter(
        transport: transport,
        mapper: mapper,
        profile: const KwRequestProfile(
          extraClientParameters: {'ver': '1', 'vipver': '1'},
        ),
        clock: () => testNow,
      );

      await customized.search(
        SearchRequest(query: '受控测试', source: SourceCode.kw),
        scope: testScope(),
      );

      final parameters = transport.requests.single.queryParameters;
      expect(parameters['client'], 'kt');
      expect(parameters['ft'], 'music');
      expect(parameters['rformat'], 'json');
      expect(parameters['encoding'], 'utf8');
      expect(parameters['ver'], '1');
      expect(parameters['vipver'], '1');
    });

    test('rn 超过平台上限时由规则收紧到 maxPageSize', () {
      expect(KwCatalogAdapter.searchRules.effectivePageSize(500), 100);
      expect(KwCatalogAdapter.searchRules.effectivePageSize(20), 20);
      expect(KwCatalogAdapter.recommendedRules.maxPageSize, 100);
    });

    test('未接入的搜索类型返回 CatalogUnsupported，不发请求', () async {
      await expectLater(
        adapter.search(
          SearchRequest(
            query: '受控测试',
            source: SourceCode.kw,
            type: SearchType.artist,
          ),
          scope: testScope(),
        ),
        throwsA(
          isA<CatalogException>().having(
            (error) => error.error.code,
            'code',
            ErrorCodes.catalogUnsupported,
          ),
        ),
      );
      expect(transport.requests, isEmpty);
    });

    test('hasMore 由平台 total 决定，去重后条数不参与', () async {
      mapper.search = KwPageMapping<Track>(
        items: [fakeTrack()],
        providerRawCount: 20,
        total: 200,
      );

      final page = await adapter.search(
        SearchRequest(query: '受控测试', source: SourceCode.kw),
        scope: testScope(),
      );

      expect(page.pageInfo.hasMore, isTrue);
      expect(page.pageInfo.total, 200);
      expect(page.pageInfo.page, 1);
      expect(page.tracks, hasLength(1));
      expect(page.fetchedAt, testNow);
    });

    test('total 覆盖当前页时 hasMore 为 false，即使原始条数已满页', () async {
      mapper.search = KwPageMapping<Track>(
        items: List.generate(20, (index) => fakeTrack(remoteSongId: '$index')),
        providerRawCount: 20,
        total: 20,
      );

      final page = await adapter.search(
        SearchRequest(query: '受控测试', source: SourceCode.kw),
        scope: testScope(),
      );

      expect(page.pageInfo.hasMore, isFalse);
    });

    test('平台警告原样上抛，不被吞成空结果', () async {
      mapper.search = KwPageMapping<Track>(
        items: [fakeTrack()],
        providerRawCount: 1,
        total: 1,
        warnings: [
          AppError(
            code: ErrorCodes.catalogSchemaChanged,
            message: 'kw 字段结构变化',
            kind: AppErrorKind.validation,
            retryable: false,
          ),
        ],
      );

      final page = await adapter.search(
        SearchRequest(query: '受控测试', source: SourceCode.kw),
        scope: testScope(),
      );

      expect(page.warnings.single.code, ErrorCodes.catalogSchemaChanged);
    });
  });

  group('推荐与歌单', () {
    test('歌单短页仍使用平台总数续页，末页不额外加载', () async {
      mapper.playlistTracks = KwPageMapping<Track>(
        items: [fakeTrack()],
        providerRawCount: 1,
        total: 40,
      );
      const key = CatalogEntityKey(
        source: SourceCode.kw,
        remoteId: 'digest-8__7001',
        kind: CatalogEntityKind.playlist,
      );
      final first = await adapter.getPlaylistTracks(
        key,
        PageRequest(),
        scope: testScope(),
      );
      expect(first.pageInfo.hasMore, isTrue);
      final last = await adapter.getPlaylistTracks(
        key,
        PageRequest(page: 2),
        scope: testScope(),
      );
      expect(last.pageInfo.hasMore, isFalse);
      expect(last.pageInfo.total, 40);
    });
    test('推荐歌单 pn 从 1 开始，排序映射平台枚举', () async {
      await adapter.recommendedPlaylists(
        CatalogListRequest(source: SourceCode.kw, page: PageRequest()),
        scope: testScope(),
      );
      await adapter.recommendedPlaylists(
        CatalogListRequest(
          source: SourceCode.kw,
          page: PageRequest(page: 2),
          sort: CatalogSort.newItems,
        ),
        scope: testScope(),
      );

      expect(transport.requests[0].queryParameters['pn'], '1');
      expect(transport.requests[0].queryParameters['order'], 'hot');
      expect(transport.requests[1].queryParameters['pn'], '2');
      expect(transport.requests[1].queryParameters['order'], 'new');
      expect(
        transport.requests[1].endpoint,
        KwCatalogEndpoint.recommendedPlaylists,
      );
    });

    test('歌单详情按摘要中的 id 与 digest 查询，不用名称', () async {
      await adapter.getPlaylist(
        const CatalogEntityKey(
          source: SourceCode.kw,
          remoteId: 'digest-8__7001',
          kind: CatalogEntityKind.playlist,
        ),
        scope: testScope(),
      );

      final request = transport.requests.single;
      expect(request.endpoint, KwCatalogEndpoint.playlistDetail);
      expect(request.queryParameters['id'], '7001');
      expect(request.queryParameters['digest'], '8');
      expect(request.queryParameters.containsKey('pn'), isFalse);
    });

    test('歌单曲目 zero-based，携带 id/digest 与 pn/rn', () async {
      await adapter.getPlaylistTracks(
        const CatalogEntityKey(
          source: SourceCode.kw,
          remoteId: 'digest-5__4002',
          kind: CatalogEntityKind.playlist,
        ),
        PageRequest(page: 4),
        scope: testScope(),
      );

      final request = transport.requests.single;
      expect(request.endpoint, KwCatalogEndpoint.playlistTracks);
      expect(request.queryParameters['id'], '4002');
      expect(request.queryParameters['digest'], '5');
      expect(request.queryParameters['pn'], '3');
      expect(request.providerPage, 3);
    });

    test('专辑型 digest 13 保留原样传递', () async {
      await adapter.getPlaylistTracks(
        const CatalogEntityKey(
          source: SourceCode.kw,
          remoteId: 'digest-13__9003',
          kind: CatalogEntityKind.playlist,
        ),
        PageRequest(),
        scope: testScope(),
      );

      expect(transport.requests.single.queryParameters['digest'], '13');
    });

    test('未知 digest 返回 CatalogUnsupported，不猜测路由', () async {
      await expectLater(
        adapter.getPlaylist(
          const CatalogEntityKey(
            source: SourceCode.kw,
            remoteId: 'digest-99__7001',
            kind: CatalogEntityKind.playlist,
          ),
          scope: testScope(),
        ),
        throwsA(
          isA<CatalogException>().having(
            (error) => error.error.code,
            'code',
            ErrorCodes.catalogUnsupported,
          ),
        ),
      );
      expect(transport.requests, isEmpty);
    });

    test('非歌单实体键进入歌单动作时抛 FormatException', () async {
      await expectLater(
        adapter.getPlaylistTracks(
          const CatalogEntityKey(
            source: SourceCode.kw,
            remoteId: 'digest-8__7001',
            kind: CatalogEntityKind.artist,
          ),
          PageRequest(),
          scope: testScope(),
        ),
        throwsFormatException,
      );
    });

    test('歌单曲目 hasMore 用原始条数：整页重复也继续翻页', () async {
      mapper.playlistTracks = KwPageMapping<Track>(
        items: const [],
        providerRawCount: 30,
      );

      final page = await adapter.getPlaylistTracks(
        const CatalogEntityKey(
          source: SourceCode.kw,
          remoteId: 'digest-8__7001',
          kind: CatalogEntityKind.playlist,
        ),
        PageRequest(pageSize: 30),
        scope: testScope(),
      );

      expect(page.items, isEmpty);
      expect(page.pageInfo.hasMore, isTrue);
    });
  });

  group('按 ID 补查详情', () {
    test('歌曲详情用 mid 查询，不按歌名重搜', () async {
      await adapter.getTrack(
        SongKey(sourceCode: SourceCode.kw, remoteSongId: '100001'),
        scope: testScope(),
      );

      final request = transport.requests.single;
      expect(request.endpoint, KwCatalogEndpoint.trackDetails);
      expect(request.operation, CatalogOperation.trackDetails);
      expect(request.queryParameters['mid'], '100001');
      expect(request.queryParameters.containsKey('all'), isFalse);
    });
  });

  group('未接入能力', () {
    test('歌手、专辑、榜单、封面返回 CatalogUnsupported', () async {
      final key = const CatalogEntityKey(
        source: SourceCode.kw,
        remoteId: 'a1',
        kind: CatalogEntityKind.artist,
      );
      final albumKey = const CatalogEntityKey(
        source: SourceCode.kw,
        remoteId: 'b1',
        kind: CatalogEntityKind.album,
      );
      final track = fakeTrack();

      await expectLater(
        adapter.getArtist(key, scope: testScope()),
        throwsA(isA<CatalogException>()),
      );
      await expectLater(
        adapter.getAlbum(albumKey, scope: testScope()),
        throwsA(isA<CatalogException>()),
      );
      await expectLater(
        adapter.getArtistTracks(key, PageRequest(), scope: testScope()),
        throwsA(isA<CatalogException>()),
      );
      await expectLater(
        adapter.getAlbumTracks(albumKey, PageRequest(), scope: testScope()),
        throwsA(isA<CatalogException>()),
      );
      await expectLater(
        adapter.charts(
          CatalogListRequest(source: SourceCode.kw, page: PageRequest()),
          scope: testScope(),
        ),
        throwsA(isA<CatalogException>()),
      );
      await expectLater(
        adapter.getCover(track, scope: testScope()),
        throwsA(isA<CatalogException>()),
      );
      expect(transport.requests, isEmpty);
    });
  });

  group('来源隔离', () {
    test('收到其它平台的 key 时抛 FormatException', () async {
      final kg = SourceCode('kg');

      await expectLater(
        adapter.search(
          SearchRequest(query: '受控测试', source: kg),
          scope: testScope(),
        ),
        throwsFormatException,
      );
      await expectLater(
        adapter.getTrack(
          SongKey(sourceCode: kg, remoteSongId: '100001'),
          scope: testScope(),
        ),
        throwsFormatException,
      );
      expect(transport.requests, isEmpty);
    });
  });

  group('游标可解释性', () {
    test('搜索页游标记录平台页与结束判据来源', () async {
      mapper.search = KwPageMapping<Track>(
        items: List.generate(20, (index) => fakeTrack(remoteSongId: '$index')),
        providerRawCount: 20,
        total: 200,
      );

      final page = await adapter.search(
        SearchRequest(query: '受控测试', page: 2, source: SourceCode.kw),
        scope: testScope(),
      );

      final cursor = PageCursor.fromProvider(
        platform: SourceCode.kw,
        rules: KwCatalogAdapter.searchRules,
        requestedPage: 2,
        requestedSize: 20,
        providerRawCount: 20,
        deduplicatedCount: 20,
        total: 200,
      );
      expect(cursor.pageBase, PageBase.zeroBased);
      expect(cursor.providerPage, 1);
      expect(cursor.hasMore, isTrue);
      expect(cursor.nextPageRequest(), isNotNull);
      expect(page.pageInfo.page, 2);
    });

    test('固定页大小规则下尾部条目进入缓冲，不提前结束', () {
      final rules = PlatformPageRules(
        firstPage: 0,
        pageSizeMode: PlatformPageSizeMode.fixed,
        fixedPageSize: 100,
        maxPageSize: 100,
        hasMoreRule: PlatformHasMoreRule.itemCount,
      );
      final cursor = PageCursor.fromProvider(
        platform: SourceCode.kw,
        rules: rules,
        requestedPage: 1,
        requestedSize: 20,
        providerRawCount: 100,
        deduplicatedCount: 100,
        deliveredCount: 20,
      );

      expect(cursor.providerFixedSize, 100);
      expect(cursor.bufferedCount, 80);
      expect(cursor.hasMore, isTrue);
    });
  });
}
