import 'dart:async';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/data/catalog/adapters/shared/catalog_transport.dart';
import 'package:noramusic/data/repositories/platform_cache_repository_impl.dart';
import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/models/request_scope.dart';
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
  final platforms = <String>[];
  int active = 0;
  int cooldowns = 0;
  @override
  Future<RequestTicket> acquire({
    required String platform,
    required Uri uri,
    required RequestScope scope,
    RequestPriority priority = RequestPriority.user,
    RequestBudgetLane lane = RequestBudgetLane.music,
  }) async {
    platforms.add(platform);
    active++;
    return _Ticket(() => active--);
  }

  @override
  Future<void> coolDown({
    required String platform,
    required Uri uri,
    required Duration duration,
  }) async => cooldowns++;
}

class _Ticket implements RequestTicket {
  _Ticket(this.releaseTicket);
  final void Function() releaseTicket;
  @override
  Future<void> release() async => releaseTicket();
}

class _Wire implements HttpClientAdapter {
  final calls = <RequestOptions>[];
  Future<ResponseBody> Function(RequestOptions) respond = (_) async =>
      ResponseBody.fromString(
        '{}',
        200,
        headers: {
          'etag': ['"fixture"'],
        },
      );
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    calls.add(options);
    return respond(options);
  }

  @override
  void close({bool force = false}) {}
}

RequestScope _scope({bool refresh = false}) => RequestScope(
  requestId: 'synthetic-cache',
  generation: 1,
  deadline: DateTime.now().toUtc().add(const Duration(seconds: 15)),
  cancellation: CancellationSignal(),
  forceRefresh: refresh,
);

void main() {
  late _Store store;
  late _Wire wire;
  late _Scheduler scheduler;
  late PlatformCacheRepositoryImpl cache;
  late CatalogHttpClient http;
  final uri = Uri.https('catalog.example', '/search');
  setUp(() {
    store = _Store();
    wire = _Wire();
    scheduler = _Scheduler();
    http = CatalogHttpClient(
      scheduler: scheduler,
      allowedHosts: {'catalog.example'},
      dio: Dio()..httpClientAdapter = wire,
    );
    cache = PlatformCacheRepositoryImpl(store: store);
    addTearDown(http.close);
    addTearDown(cache.dispose);
  });
  CachedCatalogTransport transport(String platform, {String version = '1'}) =>
      CachedCatalogTransport(
        platform: platform,
        http: http,
        cache: cache,
        version: version,
      );
  void validate(Object? value) {
    expect(value, isA<Map<String, dynamic>>());
  }

  test(
    'cache isolates platform, version, operation, query and form body',
    () async {
      for (final platform in ['kg', 'tx', 'wy', 'mg']) {
        await transport(platform).get(uri, scope: _scope(), validate: validate);
      }
      await transport(
        'wy',
        version: '2',
      ).get(uri, scope: _scope(), validate: validate);
      await transport(
        'wy',
      ).get(uri, scope: _scope(), validate: validate, resource: 'trackDetails');
      await transport('wy').get(
        uri.replace(queryParameters: {'page': '2'}),
        scope: _scope(),
        validate: validate,
      );
      for (final query in ['one', 'two']) {
        await transport('wy')
            .get(uri, scope: _scope(), validate: validate, form: {'s': query});
      }
      expect(wire.calls, hasLength(9));
      await transport('wy')
          .get(uri, scope: _scope(), validate: validate, form: {'s': 'two'});
      expect(wire.calls, hasLength(9));
      expect(store.entries, hasLength(9));
      for (final entry in store.entries.values) {
        expect(
          entry.expiresAt.difference(entry.fetchedAt).inSeconds,
          inInclusiveRange(1800, 3600),
        );
      }
    },
  );

  test('force refresh revalidates with ETag; 304 retains body', () async {
    final client = transport('wy');
    final first = await client.get(uri, scope: _scope(), validate: validate);
    wire.respond = (options) async {
      expect(options.headers['if-none-match'], '"fixture"');
      return ResponseBody.fromString('', 304);
    };
    final next = await client.get(
      uri,
      scope: _scope(refresh: true),
      validate: validate,
    );
    expect(next.value, first.value);
    expect(next.fetchedAt, first.fetchedAt);
    expect(next.stale, isFalse);
  });

  test(
    'restriction and rate limit cannot become stale successful results',
    () async {
      final client = transport('mg');
      await client.get(uri, scope: _scope(), validate: validate);
      final expiry = store.entries.values.single.expiresAt;
      for (final status in [403, 429]) {
        wire.respond = (_) async => ResponseBody.fromString(
          '',
          status,
          headers: {
            'retry-after': ['3600'],
          },
        );
        await expectLater(
          client.get(uri, scope: _scope(refresh: true), validate: validate),
          throwsA(
            isA<CatalogException>().having(
              (e) => e.error.code,
              'code',
              status == 403 ? 'AccessRestricted' : 'RateLimited',
            ),
          ),
        );
      }
      expect(store.entries.values.single.expiresAt, expiry);
      expect(scheduler.cooldowns, 1);
    },
  );

  test(
    'each platform cancels in-flight reads and discards late responses',
    () async {
      for (final platform in ['kg', 'tx', 'wy', 'mg']) {
        final started = Completer<void>();
        final pending = Completer<ResponseBody>();
        wire.respond = (_) {
          started.complete();
          return pending.future;
        };
        final scope = _scope();
        final result = transport(platform)
            .get(uri, scope: scope, validate: validate);
        final check = expectLater(
          result,
          throwsA(
            isA<CatalogException>().having(
              (e) => e.error.code,
              'code',
              'Cancelled',
            ),
          ),
        );
        await started.future;
        scope.cancellation.cancel();
        await check;
        pending.complete(ResponseBody.fromString('{}', 200));
        await Future<void>.delayed(const Duration(milliseconds: 10));
        expect(store.entries, isEmpty);
        expect(scheduler.active, 0);
      }
    },
  );
}
