import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/data/catalog/adapters/kw/kw_catalog_adapter.dart';
import 'package:noramusic/data/catalog/adapters/kw/kw_catalog_mapper.dart';
import 'package:noramusic/data/catalog/adapters/kw/kw_http_transport.dart';
import 'package:noramusic/data/repositories/platform_cache_repository_impl.dart';
import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/comments.dart';
import 'package:noramusic/domain/repositories/platform_cache_repository.dart';
import 'package:noramusic/domain/services/platform_request_scheduler.dart';
import 'package:noramusic/infrastructure/network/catalog_http_client.dart';

import '../../support/catalog_test_doubles.dart' show fakeTrack;
import '../../support/kw_lyric_fixtures.dart';

class _Store implements PlatformCacheStore {
  @override
  Future<void> clear(RequestScope scope) async => entries.clear();
  final entries = <String, CacheEntry>{};
  @override
  Future<CacheEntry?> read(String key) async => entries[key];
  @override
  Future<void> write(CacheEntry entry) async => entries[entry.key] = entry;
  @override
  Future<void> remove(String key) async => entries.remove(key);
}

class _Scheduler implements PlatformRequestScheduler {
  @override
  Future<RequestTicket> acquire({
    required String platform,
    required Uri uri,
    required RequestScope scope,
    RequestPriority priority = RequestPriority.user,
    RequestBudgetLane lane = RequestBudgetLane.music,
  }) async => _Ticket();
  @override
  Future<void> coolDown({
    required String platform,
    required Uri uri,
    required Duration duration,
  }) async {}
}

class _Ticket implements RequestTicket {
  @override
  Future<void> release() async {}
}

class _Http implements HttpClientAdapter {
  String body = "{'TOTAL':'0'}";
  int status = 200;
  Uint8List? binaryBody;
  final requests = <RequestOptions>[];
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return binaryBody == null
        ? ResponseBody.fromString(body, status)
        : ResponseBody.fromBytes(binaryBody!, status);
  }

  @override
  void close({bool force = false}) {}
}

RequestScope _scope({bool refresh = false}) => RequestScope(
  requestId: 'transport-test',
  generation: 1,
  deadline: DateTime.now().toUtc().add(const Duration(seconds: 10)),
  cancellation: CancellationSignal(),
  forceRefresh: refresh,
);

void main() {
  late _Store store;
  late _Http wire;
  late KwCatalogAdapter adapter;
  setUp(() {
    store = _Store();
    wire = _Http();
    final dio = Dio()..httpClientAdapter = wire;
    final cache = PlatformCacheRepositoryImpl(store: store);
    final http = CatalogHttpClient(
      scheduler: _Scheduler(),
      dio: dio,
      allowedHosts: KwHttpTransport.hosts,
      jitterMs: () => 0,
    );
    final mapper = KwCatalogJsonMapper();
    adapter = KwCatalogAdapter(
      transport: KwHttpTransport(http: http, cache: cache, mapper: mapper),
      mapper: mapper,
    );
    addTearDown(cache.dispose);
    addTearDown(http.close);
  });
  final request = SearchRequest(query: 'synthetic', source: SourceCode.kw);

  test(
    'HTTPS search uses real mapper and cache; refresh bypasses fresh entry',
    () async {
      wire.body = """{'TOTAL':'1','SHOW':'1','abslist':[
      {'MUSICRID':'MUSIC_123','SONGNAME':'Synthetic','ARTIST':'Test'}
    ]}""";
      final first = await adapter.search(request, scope: _scope());
      expect(first.tracks.single.title, 'Synthetic');
      expect(wire.requests.single.uri.scheme, 'https');
      expect(wire.requests.single.uri.host, 'search.kuwo.cn');
      expect(wire.requests.single.uri.queryParameters['pn'], '0');
      await adapter.search(request, scope: _scope());
      expect(wire.requests, hasLength(1));
      expect(store.entries, hasLength(1));
      await adapter.search(request, scope: _scope(refresh: true));
      expect(wire.requests, hasLength(2));
    },
  );

  test('playlist detail uses the public Kuwo HTTP endpoint', () async {
    wire.body = """{'result':'ok','id':'7001','title':'Synthetic list',
    'total':'1','musiclist':[{'MUSICRID':'MUSIC_123','SONGNAME':'Synthetic',
    'ARTIST':'Test'}]}""";
    await adapter.getPlaylist(
      const CatalogEntityKey(
        source: SourceCode.kw,
        remoteId: '7001',
        kind: CatalogEntityKind.playlist,
      ),
      scope: _scope(),
    );
    expect(wire.requests.single.uri.scheme, 'http');
    expect(wire.requests.single.uri.host, 'nplserver.kuwo.cn');
  });

  test('invalid 200 response never becomes cached empty success', () async {
    wire.body = '<html>blocked</html>';
    await expectLater(
      adapter.search(request, scope: _scope()),
      throwsA(
        isA<CatalogException>().having(
          (e) => e.error.code,
          'code',
          ErrorCodes.catalogSchemaChanged,
        ),
      ),
    );
    expect(store.entries, isEmpty);
  });

  test(
    'playlist search validates and caches playlist-shaped response',
    () async {
      wire.body = """{'TOTAL':'1','SHOW':'1','abslist':[
      {'playlistid':'7001','name':'民谣歌单','pic':'https://img1.kuwo.cn/test.jpg'}
    ]}""";
      final result = await adapter.search(
        SearchRequest(
          query: '民谣',
          source: SourceCode.kw,
          type: SearchType.playlist,
        ),
        scope: _scope(),
      );
      expect(result.playlists.single.id, 'digest-8__7001');
      expect(wire.requests.single.uri.queryParameters['ft'], 'playlist');
      expect(store.entries, hasLength(1));
    },
  );

  test(
    'offline refresh retains marked stale content without renewing cache',
    () async {
      await adapter.search(request, scope: _scope());
      final old = store.entries.values.single;
      wire.status = 503;
      final result = await adapter.search(
        request,
        scope: _scope(refresh: true),
      );
      expect(result.stale, isTrue);
      expect(store.entries.values.single.expiresAt, old.expiresAt);
      expect(result.fetchedAt, old.fetchedAt);
    },
  );

  test(
    'denied response never falls back to stale successful content',
    () async {
      await adapter.search(request, scope: _scope());
      wire.status = 403;
      await expectLater(
        adapter.search(request, scope: _scope(refresh: true)),
        throwsA(
          isA<CatalogException>().having(
            (e) => e.error.code,
            'code',
            ErrorCodes.accessRestricted,
          ),
        ),
      );
      expect(wire.requests, hasLength(2));
    },
  );

  test(
    'rate limited response never falls back to stale successful content',
    () async {
      wire.body = """{'TOTAL':'1','SHOW':'1','abslist':[
      {'MUSICRID':'MUSIC_123','SONGNAME':'Synthetic','ARTIST':'Test'}
    ]}""";
      await adapter.search(request, scope: _scope());
      wire.status = 429;
      await expectLater(
        adapter.search(request, scope: _scope(refresh: true)),
        throwsA(
          isA<CatalogException>().having(
            (e) => e.error.code,
            'code',
            ErrorCodes.rateLimited,
          ),
        ),
      );
    },
  );

  test('unsupported digest never reaches the network', () async {
    await expectLater(
      adapter.getPlaylist(
        const CatalogEntityKey(
          source: SourceCode.kw,
          remoteId: 'digest-13__123',
          kind: CatalogEntityKind.playlist,
        ),
        scope: _scope(),
      ),
      throwsA(
        isA<CatalogException>().having(
          (e) => e.error.code,
          'code',
          ErrorCodes.catalogUnsupported,
        ),
      ),
    );
    expect(wire.requests, isEmpty);
  });

  test(
    'binary lyrics use the isolated HTTP stack and validated text cache',
    () async {
      wire.binaryBody = lyricPacket('[00:02.125]Synthetic real line');
      final track = fakeTrack(remoteSongId: '123');
      final result = await adapter.getLyrics(track, scope: _scope());
      expect(result!.lines.single.text, 'Synthetic real line');
      expect(result.lines.single.start.inMilliseconds, 2125);
      expect(wire.requests.single.uri.host, 'mlyric.kuwo.cn');
      expect(wire.requests.single.uri.queryParameters['rid'], '123');
      expect(store.entries.values.single.body, contains('Synthetic real line'));
      await adapter.getLyrics(track, scope: _scope());
      expect(wire.requests, hasLength(1));
    },
  );

  test('malformed lyric packet is not cached', () async {
    wire.binaryBody = Uint8List.fromList([1, 2, 3]);
    await expectLater(
      adapter.getLyrics(fakeTrack(), scope: _scope()),
      throwsA(
        isA<CatalogException>().having(
          (error) => error.error.code,
          'code',
          ErrorCodes.catalogSchemaChanged,
        ),
      ),
    );
    expect(store.entries, isEmpty);
  });

  test('comment sorts use separate requests and cached arrays', () async {
    wire.body = '''
      {"code":"200","comments_counts":50,"comments":[],
       "hot_comments":[{"id":"hot","u_name":"Synthetic","msg":"Hot"}]}
    ''';
    final track = fakeTrack();
    final hot = await adapter.getComments(
      track,
      sort: CommentSort.hot,
      scope: _scope(),
    );
    expect(hot.items.single.id, 'hot');
    expect(wire.requests.last.uri.queryParameters['type'], 'get_rec_comment');
    wire.body = '''
      {"code":"200","comments_counts":50,"hot_comments":[],
       "comments":[{"id":"new","u_name":"Synthetic","msg":"Newest"}]}
    ''';
    final newest = await adapter.getComments(
      track,
      sort: CommentSort.newest,
      scope: _scope(),
    );
    expect(newest.items.single.id, 'new');
    expect(wire.requests.last.uri.queryParameters['type'], 'get_comment');
    expect(store.entries, hasLength(2));
  });
}
