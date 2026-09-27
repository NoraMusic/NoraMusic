import 'dart:async';
import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/data/database/dao/cache_dao.dart';
import 'package:noramusic/data/repositories/platform_cache_repository_impl.dart';
import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/repositories/platform_cache_repository.dart';
import 'package:noramusic/infrastructure/persistence/app_database.dart';

RequestScope scope([String id = 'read']) => RequestScope(
  requestId: id,
  generation: 1,
  deadline: DateTime.now().toUtc().add(const Duration(seconds: 5)),
  cancellation: CancellationSignal(),
);

void validate(String body) => jsonDecode(body);

void main() {
  late AppDatabase db;
  late CacheDao store;
  late PlatformCacheRepositoryImpl cache;
  late DateTime now;
  var calls = 0;
  final identity = CacheIdentity(
    platform: 'kw',
    adapterVersion: '1',
    resourceType: 'search',
    parameters: {'query': 'test', 'page': 1},
  );

  Future<CacheResponse> load(
    Map<String, String> headers,
    RequestScope scope,
  ) async {
    calls++;
    return CacheResponse(
      status: 200,
      headers: {'etag': '"v1"'},
      body: '{"value":1}',
    );
  }

  setUp(() {
    now = DateTime.utc(2026, 9, 26);
    calls = 0;
    db = AppDatabase.forTesting(NativeDatabase.memory());
    store = CacheDao(db);
    cache = PlatformCacheRepositoryImpl(store: store, clock: () => now);
  });
  tearDown(() async {
    await cache.dispose();
    await db.close();
  });

  for (final days in [1, 30, 3650]) {
    test(
      'successful 200 survives $days days; reads do not revalidate',
      () async {
        final first = await cache.get(
          identity,
          scope: scope(),
          load: load,
          validate: validate,
        );
        expect(first.entry!.expiresAt, DateTime.utc(9999));
        now = now.add(Duration(days: days));
        final next = await cache.get(
          identity,
          scope: scope(),
          load: load,
          validate: validate,
        );
        expect(next.entry!.expiresAt, first.entry!.expiresAt);
        expect(calls, 1);
        expect(
          (await store.read(cache.keyFor(identity)))!.expiresAt,
          first.entry!.expiresAt,
        );
      },
    );
  }

  test(
    'canonical key sorts nested parameters and isolates adapter/credentials',
    () {
      final a = CacheIdentity(
        platform: 'kw',
        adapterVersion: '1',
        resourceType: 'search',
        parameters: {
          'b': {'d': 1, 'c': 2},
          'a': 1,
        },
      );
      final b = CacheIdentity(
        platform: 'kw',
        adapterVersion: '1',
        resourceType: 'search',
        parameters: {
          'a': 1,
          'b': {'c': 2, 'd': 1},
        },
      );
      expect(cache.keyFor(a), cache.keyFor(b));
      expect(
        cache.keyFor(a),
        isNot(
          cache.keyFor(
            CacheIdentity(
              platform: 'kw',
              adapterVersion: '2',
              resourceType: 'search',
              parameters: a.parameters,
            ),
          ),
        ),
      );
      expect(
        cache.keyFor(a),
        isNot(
          cache.keyFor(
            CacheIdentity(
              platform: 'kw',
              adapterVersion: '1',
              resourceType: 'search',
              parameters: a.parameters,
              varyFingerprint: 'digest-only',
            ),
          ),
        ),
      );
    },
  );

  test('manual refresh uses validators and preserves body/fetchedAt', () async {
    final first = await cache.get(
      identity,
      scope: scope(),
      load: load,
      validate: validate,
    );
    now = now.add(const Duration(minutes: 31));
    final refreshed = await cache.get(
      identity,
      scope: scope(),
      forceRefresh: true,
      validate: validate,
      load: (headers, _) async {
        expect(headers['if-none-match'], '"v1"');
        return CacheResponse(status: 304, headers: {'etag': '"v1"'});
      },
    );
    expect(refreshed.entry!.body, first.entry!.body);
    expect(refreshed.entry!.fetchedAt, first.entry!.fetchedAt);
    expect(refreshed.entry!.lastValidatedAt, now);
    expect(refreshed.entry!.expiresAt, DateTime.utc(9999));
  });

  test('304 without body retries once unconditionally', () async {
    var count = 0;
    final result = await cache.get(
      identity,
      scope: scope(),
      validate: validate,
      load: (headers, _) async {
        count++;
        expect(headers, isEmpty);
        return count == 1
            ? CacheResponse(status: 304, headers: {})
            : CacheResponse(status: 200, headers: {}, body: '{}');
      },
    );
    expect(count, 2);
    expect(result.entry!.body, '{}');
  });

  test('mismatched 304 validator requires unconditional 200', () async {
    await cache.get(identity, scope: scope(), load: load, validate: validate);
    now = now.add(const Duration(hours: 1));
    var count = 0;
    await cache.get(
      identity,
      scope: scope(),
      forceRefresh: true,
      validate: validate,
      load: (headers, _) async {
        count++;
        if (count == 1) {
          return CacheResponse(status: 304, headers: {'etag': '"v2"'});
        }
        expect(headers, isEmpty);
        return CacheResponse(
          status: 200,
          headers: {'etag': '"v2"'},
          body: '{}',
        );
      },
    );
    expect(count, 2);
  });

  test('failed refresh publishes stale error without renewal', () async {
    final first = await cache.get(
      identity,
      scope: scope(),
      load: load,
      validate: validate,
    );
    now = now.add(const Duration(hours: 1));
    final events = <CacheSnapshot>[];
    final sub = cache
        .watchCacheState(cache.keyFor(identity))
        .listen(events.add);
    await expectLater(
      cache.get(
        identity,
        scope: scope(),
        forceRefresh: true,
        validate: validate,
        load: (_, _) => Future.error(StateError('offline')),
      ),
      throwsStateError,
    );
    expect(events.last.phase, CachePhase.refreshFailed);
    expect(events.last.entry!.expiresAt, first.entry!.expiresAt);
    expect(
      (await store.read(cache.keyFor(identity)))!.expiresAt,
      first.entry!.expiresAt,
    );
    await sub.cancel();
  });

  test(
    'single-flight before queue; cancelling one subscriber preserves another',
    () async {
      final started = Completer<void>();
      final response = Completer<CacheResponse>();
      RequestScope? shared;
      Future<CacheResponse> blocked(Map<String, String> _, RequestScope s) {
        calls++;
        shared = s;
        if (!started.isCompleted) started.complete();
        return response.future;
      }

      final one = scope('one');
      final a = cache.get(
        identity,
        scope: one,
        load: blocked,
        validate: validate,
      );
      final aError = expectLater(a, throwsA(isA<CatalogException>()));
      await started.future;
      final b = cache.get(
        identity,
        scope: scope('two'),
        load: blocked,
        validate: validate,
      );
      await Future<void>.delayed(const Duration(milliseconds: 20));
      one.cancellation.cancel();
      await aError;
      expect(shared!.isCancelled, isFalse);
      response.complete(CacheResponse(status: 200, headers: {}, body: '{}'));
      expect((await b).phase, CachePhase.fresh);
      expect(calls, 1);
    },
  );

  test(
    'last subscriber cancellation discards late result and cache write',
    () async {
      final started = Completer<void>();
      final response = Completer<CacheResponse>();
      RequestScope? shared;
      final one = scope();
      final result = cache.get(
        identity,
        scope: one,
        validate: validate,
        load: (_, s) {
          shared = s;
          started.complete();
          return response.future;
        },
      );
      final error = expectLater(result, throwsA(isA<CatalogException>()));
      await started.future;
      one.cancellation.cancel();
      await error;
      expect(shared!.isCancelled, isTrue);
      response.complete(CacheResponse(status: 200, headers: {}, body: '{}'));
      await Future<void>.delayed(Duration.zero);
      expect(await store.read(cache.keyFor(identity)), isNull);
    },
  );

  test('invalidation drops late generation', () async {
    final started = Completer<void>();
    final response = Completer<CacheResponse>();
    final result = cache.get(
      identity,
      scope: scope(),
      validate: validate,
      load: (_, _) {
        started.complete();
        return response.future;
      },
    );
    final error = expectLater(result, throwsA(isA<CatalogException>()));
    await started.future;
    await cache.invalidate(cache.keyFor(identity));
    response.complete(CacheResponse(status: 200, headers: {}, body: '{}'));
    await error;
    expect(await store.read(cache.keyFor(identity)), isNull);
  });

  test(
    'clear cancels pending writes and late results cannot refill storage',
    () async {
      await cache.get(identity, scope: scope(), validate: validate, load: load);
      final response = Completer<CacheResponse>();
      final started = Completer<void>();
      final result = cache.get(
        identity,
        scope: scope(),
        forceRefresh: true,
        validate: validate,
        load: (_, _) {
          started.complete();
          return response.future;
        },
      );
      final rejected = expectLater(result, throwsA(isA<CatalogException>()));
      await started.future;
      await cache.clear(scope());
      response.complete(
        CacheResponse(status: 200, headers: {}, body: '{"late":true}'),
      );
      await rejected;
      await Future<void>.delayed(Duration.zero);
      expect(await store.read(cache.keyFor(identity)), isNull);
      expect(
        (await cache.get(
          identity,
          scope: scope(),
          validate: validate,
          load: load,
        )).entry!.body,
        '{"value":1}',
      );
      expect(calls, 2);
    },
  );

  test('no-store and Vary wildcard never persist', () async {
    for (final headers in [
      {'cache-control': 'no-store'},
      {'vary': '*'},
    ]) {
      await cache.get(
        identity,
        scope: scope(),
        validate: validate,
        load: (_, _) async =>
            CacheResponse(status: 200, headers: headers, body: '{}'),
      );
      expect(await store.read(cache.keyFor(identity)), isNull);
    }
  });

  test(
    'upstream freshness headers do not expire retained public snapshots',
    () async {
      final first = await cache.get(
        identity,
        scope: scope(),
        validate: validate,
        load: (_, _) async => CacheResponse(
          status: 200,
          headers: {'cache-control': 'max-age=120', 'age': '30'},
          body: '{}',
        ),
      );
      expect(first.entry!.expiresAt, DateTime.utc(9999));
      await cache.invalidate(cache.keyFor(identity));
      final second = await cache.get(
        identity,
        scope: scope(),
        validate: validate,
        load: (_, _) async => CacheResponse(
          status: 200,
          headers: {'cache-control': 'no-cache', 'etag': '"v"'},
          body: '{}',
        ),
      );
      expect(second.phase, CachePhase.fresh);
      await cache.get(
        identity,
        scope: scope(),
        validate: validate,
        load: (_, _) async => throw StateError('must display cached snapshot'),
      );
    },
  );

  test('schema failure is never stored', () async {
    await expectLater(
      cache.get(
        identity,
        scope: scope(),
        validate: validate,
        load: (_, _) async =>
            CacheResponse(status: 200, headers: {}, body: '<html>'),
      ),
      throwsFormatException,
    );
    expect(await store.read(cache.keyFor(identity)), isNull);
  });

  test('upstream Age does not reduce retained lifetime', () async {
    final result = await cache.get(
      identity,
      scope: scope(),
      validate: validate,
      load: (_, _) async => CacheResponse(
        status: 200,
        headers: {'cache-control': 'max-age=7200', 'age': '2000'},
        body: '{}',
      ),
    );
    expect(result.entry!.expiresAt, DateTime.utc(9999));
  });

  test(
    'malformed freshness headers cannot invalidate validated data',
    () async {
      for (final directive in ['max-age=bad', 'max-age=60,max-age=600']) {
        await cache.invalidate(cache.keyFor(identity));
        final result = await cache.get(
          identity,
          scope: scope(),
          validate: validate,
          load: (_, _) async => CacheResponse(
            status: 200,
            headers: {
              'cache-control': directive,
              'date': 'invalid',
              'expires': 'invalid',
            },
            body: '{}',
          ),
        );
        expect(result.phase, CachePhase.fresh);
      }
    },
  );

  test('one subscriber deadline does not expire the shared refresh', () async {
    final response = Completer<CacheResponse>();
    final started = Completer<void>();
    Future<CacheResponse> blocked(Map<String, String> _, RequestScope s) {
      if (!started.isCompleted) started.complete();
      return response.future;
    }

    final short = RequestScope(
      requestId: 'short',
      generation: 1,
      deadline: DateTime.now().toUtc().add(const Duration(milliseconds: 100)),
      cancellation: CancellationSignal(),
    );
    final a = cache.get(
      identity,
      scope: short,
      load: blocked,
      validate: validate,
    );
    final error = expectLater(a, throwsA(isA<CatalogException>()));
    await started.future;
    final b = cache.get(
      identity,
      scope: scope('long'),
      load: blocked,
      validate: validate,
    );
    await error;
    response.complete(CacheResponse(status: 200, headers: {}, body: '{}'));
    expect((await b).phase, CachePhase.fresh);
  });
}
