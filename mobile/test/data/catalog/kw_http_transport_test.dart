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
import 'package:noramusic/domain/repositories/platform_cache_repository.dart';
import 'package:noramusic/domain/services/platform_request_scheduler.dart';
import 'package:noramusic/infrastructure/network/catalog_http_client.dart';

class _Store implements PlatformCacheStore {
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
  final requests = <RequestOptions>[];
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return ResponseBody.fromString(body, status);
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
}
