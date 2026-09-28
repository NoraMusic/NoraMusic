import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/services/platform_request_scheduler.dart';
import 'package:noramusic/infrastructure/network/catalog_http_client.dart';

final class _Adapter implements HttpClientAdapter {
  _Adapter(this.respond, {this.inspectBody});
  final Future<ResponseBody> Function(RequestOptions) respond;
  final Future<void> Function(Stream<Uint8List>?)? inspectBody;
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    await inspectBody?.call(requestStream);
    return respond(options);
  }

  @override
  void close({bool force = false}) {}
}

final class _Scheduler implements PlatformRequestScheduler {
  final acquired = <Uri>[];
  final cooldowns = <(String, Uri, Duration)>[];
  final priorities = <RequestPriority>[];
  final lanes = <RequestBudgetLane>[];
  int active = 0;
  int released = 0;
  @override
  Future<RequestTicket> acquire({
    required String platform,
    required Uri uri,
    required RequestScope scope,
    RequestPriority priority = RequestPriority.user,
    RequestBudgetLane lane = RequestBudgetLane.music,
  }) async {
    acquired.add(uri);
    priorities.add(priority);
    lanes.add(lane);
    active++;
    return _Ticket(() {
      active--;
      released++;
    });
  }

  @override
  Future<void> coolDown({
    required String platform,
    required Uri uri,
    required Duration duration,
  }) async => cooldowns.add((platform, uri, duration));
}

final class _Ticket implements RequestTicket {
  _Ticket(this.done);
  final void Function() done;
  bool released = false;
  @override
  Future<void> release() async {
    if (released) return;
    released = true;
    done();
  }
}

RequestScope _scope({Duration budget = const Duration(seconds: 10)}) =>
    RequestScope(
      requestId: 'http-test',
      generation: 1,
      deadline: DateTime.now().toUtc().add(budget),
      cancellation: CancellationSignal(),
    );

void main() {
  late _Scheduler scheduler;
  late Dio dio;
  late CatalogHttpClient client;
  final uri = Uri.parse('https://catalog.example/search');
  setUp(() {
    scheduler = _Scheduler();
    dio = Dio();
    client = CatalogHttpClient(
      scheduler: scheduler,
      dio: dio,
      allowedHosts: {'catalog.example', 'redirect.example'},
      jitterMs: () => 0,
    );
  });
  tearDown(() => client.close());

  test(
    'catalog POST uses form encoding and blocks body forwarding redirects',
    () async {
      dio.httpClientAdapter = _Adapter(
        (options) async {
          expect(options.method, 'POST');
          expect(options.contentType, Headers.formUrlEncodedContentType);
          return ResponseBody.fromString('{}', 200);
        },
        inspectBody: (stream) async {
          final bytes = await stream!.expand((chunk) => chunk).toList();
          expect(Uri.splitQueryString(utf8.decode(bytes)), {
            's': '中文 & +',
            'type': '1',
          });
        },
      );
      await client.read(
        uri,
        platform: 'wy',
        scope: _scope(),
        attempts: HttpAttemptBudget(),
        form: {'s': '中文 & +', 'type': '1'},
      );
      dio.httpClientAdapter = _Adapter(
        (_) async => ResponseBody.fromString(
          '',
          307,
          headers: {
            'location': ['https://redirect.example/result'],
          },
        ),
      );
      await expectLater(
        client.read(
          uri,
          platform: 'wy',
          scope: _scope(),
          attempts: HttpAttemptBudget(),
          form: {'s': 'test'},
        ),
        throwsA(
          isA<CatalogException>().having(
            (e) => e.error.code,
            'code',
            'AccessRestricted',
          ),
        ),
      );
      expect(scheduler.active, 0);
    },
  );

  test('reads stream under ticket and disables automatic redirects', () async {
    dio.httpClientAdapter = _Adapter((options) async {
      expect(options.followRedirects, isFalse);
      expect(scheduler.active, 1);
      return ResponseBody.fromString(
        '{}',
        200,
        headers: {
          'etag': ['"v1"'],
        },
      );
    });
    final result = await client.get(
      uri,
      platform: 'kw',
      scope: _scope(),
      attempts: HttpAttemptBudget(),
    );
    expect(result.body, '{}');
    expect(result.headers['etag'], '"v1"');
    expect(scheduler.active, 0);
    expect(scheduler.released, 1);
  });

  test(
    'transient timeout retries within a bounded attempt and retains priority',
    () async {
      var calls = 0;
      dio.httpClientAdapter = _Adapter((options) async {
        expect(options.receiveTimeout, const Duration(seconds: 4));
        expect(options.sendTimeout, const Duration(seconds: 4));
        if (++calls == 1) {
          throw DioException(
            requestOptions: options,
            type: DioExceptionType.receiveTimeout,
          );
        }
        return ResponseBody.fromString('{}', 200);
      });
      final scope = RequestScope(
        requestId: 'cover',
        generation: 0,
        cancellation: CancellationSignal(),
        deadline: DateTime.now().toUtc().add(const Duration(seconds: 10)),
        priority: RequestPriority.metadata,
      );
      final result = await client.get(
        uri,
        platform: 'kw',
        scope: scope,
        attempts: HttpAttemptBudget(),
      );
      expect(result.body, '{}');
      expect(calls, 2);
      expect(scheduler.priorities, everyElement(RequestPriority.metadata));
      expect(scheduler.lanes, everyElement(RequestBudgetLane.background));
      expect(scheduler.active, 0);
    },
  );

  test('cancellation during retry delay prevents the next attempt', () async {
    final failed = Completer<void>();
    dio.httpClientAdapter = _Adapter((_) async {
      if (!failed.isCompleted) failed.complete();
      return ResponseBody.fromString('', 503);
    });
    final scope = _scope();
    final result = client.get(
      uri,
      platform: 'kw',
      scope: scope,
      attempts: HttpAttemptBudget(),
    );
    final rejected = expectLater(
      result,
      throwsA(
        isA<CatalogException>().having(
          (e) => e.error.code,
          'code',
          'Cancelled',
        ),
      ),
    );
    await failed.future;
    await Future<void>.delayed(const Duration(milliseconds: 10));
    scope.cancellation.cancel();
    await rejected;
    expect(scheduler.acquired, hasLength(1));
    expect(scheduler.active, 0);
  });

  test(
    'redirect re-acquires destination host; unsafe destination is blocked',
    () async {
      var count = 0;
      dio.httpClientAdapter = _Adapter((options) async {
        if (count++ == 0) {
          return ResponseBody.fromString(
            '',
            302,
            headers: {
              'location': ['https://redirect.example/result'],
            },
          );
        }
        return ResponseBody.fromString('{}', 200);
      });
      await client.get(
        uri,
        platform: 'kw',
        scope: _scope(),
        attempts: HttpAttemptBudget(),
      );
      expect(scheduler.acquired.map((u) => u.host), [
        'catalog.example',
        'redirect.example',
      ]);
      expect(scheduler.released, 2);
      dio.httpClientAdapter = _Adapter(
        (_) async => ResponseBody.fromString(
          '',
          302,
          headers: {
            'location': ['http://127.0.0.1/private'],
          },
        ),
      );
      await expectLater(
        client.get(
          uri,
          platform: 'kw',
          scope: _scope(),
          attempts: HttpAttemptBudget(),
        ),
        throwsA(
          isA<CatalogException>().having(
            (e) => e.error.code,
            'code',
            'AccessRestricted',
          ),
        ),
      );
      expect(scheduler.active, 0);
    },
  );

  test('401/403 never retry', () async {
    for (final status in [401, 403]) {
      var calls = 0;
      dio.httpClientAdapter = _Adapter((_) async {
        calls++;
        return ResponseBody.fromString('', status);
      });
      await expectLater(
        client.get(
          uri,
          platform: 'kw',
          scope: _scope(),
          attempts: HttpAttemptBudget(),
        ),
        throwsA(isA<CatalogException>()),
      );
      expect(calls, 1);
      expect(scheduler.active, 0);
    }
  });

  test('429 freezes attributable platform and host; short deadline fails immediately', () async {
    dio.httpClientAdapter = _Adapter(
      (_) async => ResponseBody.fromString('', 429),
    );
    await expectLater(
      client.get(
        uri,
        platform: 'kw',
        scope: _scope(),
        attempts: HttpAttemptBudget(),
      ),
      throwsA(
        isA<CatalogException>().having(
          (e) => e.error.code,
          'code',
          'RateLimited',
        ),
      ),
    );
    expect(scheduler.cooldowns.single, (
      'kw',
      uri,
      const Duration(seconds: 60),
    ));
    expect(scheduler.active, 0);
  });

  test('read retries share three-attempt budget across calls', () async {
    var calls = 0;
    dio.httpClientAdapter = _Adapter((_) async {
      calls++;
      return ResponseBody.fromString('', 503);
    });
    final budget = HttpAttemptBudget();
    await expectLater(
      client.get(uri, platform: 'kw', scope: _scope(), attempts: budget),
      throwsA(isA<CatalogException>()),
    );
    expect(calls, 3);
    expect(scheduler.released, 3);
    await expectLater(
      client.get(uri, platform: 'kw', scope: _scope(), attempts: budget),
      throwsA(isA<CatalogException>()),
    );
    expect(calls, 3);
  });

  test('cancelling or expiring a response discards late result and releases ticket', () async {
    for (final cancel in [true, false]) {
      final started = Completer<void>();
      final response = Completer<ResponseBody>();
      dio.httpClientAdapter = _Adapter((_) {
        started.complete();
        return response.future;
      });
      final scope = _scope(budget: Duration(milliseconds: cancel ? 1000 : 30));
      final result = client.get(
        uri,
        platform: 'kw',
        scope: scope,
        attempts: HttpAttemptBudget(),
      );
      final error = expectLater(result, throwsA(isA<CatalogException>()));
      await started.future;
      if (cancel) scope.cancellation.cancel();
      await error;
      expect(scheduler.active, 0);
      response.complete(ResponseBody.fromString('{}', 200));
      await Future<void>.delayed(Duration.zero);
    }
  });

  test('Retry-After seconds, date and malformed fallback', () {
    final now = DateTime.utc(2026, 9, 26, 12);
    expect(CatalogHttpClient.retryAfter('3', now), const Duration(seconds: 3));
    expect(
      CatalogHttpClient.retryAfter('Sat, 26 Sep 2026 12:00:05 GMT', now),
      const Duration(seconds: 5),
    );
    expect(
      CatalogHttpClient.retryAfter('invalid', now),
      const Duration(seconds: 60),
    );
  });
}
