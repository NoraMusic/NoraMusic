import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/services/platform_request_scheduler.dart';
import 'package:noramusic/features/library/application/playlist_reference.dart';
import 'package:noramusic/infrastructure/network/catalog_http_client.dart';

import 'playlist_import_test.dart' show scope;

class _Adapter implements HttpClientAdapter {
  _Adapter(this.respond);
  final Future<ResponseBody> Function(RequestOptions) respond;
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? stream,
    Future<void>? cancelFuture,
  ) => respond(options);
  @override
  void close({bool force = false}) {}
}

class _Scheduler implements PlatformRequestScheduler {
  final calls = <Uri>[];
  @override
  Future<RequestTicket> acquire({
    required String platform,
    required Uri uri,
    required RequestScope scope,
    RequestPriority priority = RequestPriority.user,
    RequestBudgetLane lane = RequestBudgetLane.music,
  }) async {
    calls.add(uri);
    return _Ticket();
  }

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

void main() {
  late _Scheduler scheduler;
  late PlaylistReferenceResolver resolver;
  late Future<ResponseBody> Function(RequestOptions) respond;
  final clients = <CatalogHttpClient>[];
  setUp(() {
    scheduler = _Scheduler();
    resolver = PlaylistReferenceResolver((source) {
      final client = CatalogHttpClient(
        scheduler: scheduler,
        allowedHosts: PlaylistReferenceResolver.hosts[source]!,
        dio: Dio()..httpClientAdapter = _Adapter((o) => respond(o)),
      );
      clients.add(client);
      return client;
    });
  });
  tearDown(() {
    for (final client in clients) {
      client.close();
    }
    clients.clear();
  });

  test(
    'LX full links and surrounding punctuation preserve playlist identity',
    () {
      final cases = [
        ('kg', 'https://www.kugou.com/yy/special/single/987.html', '987'),
        (
          'kg',
          'https://www.kugou.com/yueku/v9/special/single/987-5-9999.html',
          '987',
        ),
        (
          'kg',
          'https://www.kugou.com/share?global_collection_id=collection_abc&chain=xyz',
          'collection_abc',
        ),
        ('kg', 'id_987', '987'),
        ('wy', '分享：https://music.163.com/playlist/123/456/。', '123'),
        (
          'tx',
          '（https://i.y.qq.com/n2/m/share/details/taoge.html?id=123）',
          '123',
        ),
        (
          'mg',
          'https://h5.nf.migu.cn/app/v4/p/share/playlist/index.html?id=123',
          '123',
        ),
      ];
      for (final (source, input, id) in cases) {
        expect(parsePlaylistReference(input, source).remoteId, id);
      }
      expect(detectPlaylistSource('https://163cn.tv/abc'), 'wy');
      expect(
        detectPlaylistSource('https://music.163.com.evil.test/abc'),
        isNull,
      );
    },
  );

  test('short URL id must not become a playlist id', () async {
    respond = (_) async => ResponseBody.fromString(
      '',
      302,
      headers: {
        'location': ['https://y.qq.com/n/ryqq/playlist/987'],
      },
    );
    final key = await resolver.resolve(
      'https://c6.y.qq.com/base/fcgi-bin/u?__=abc&id=12',
      'tx',
      scope(),
    );
    expect(key.remoteId, '987');
    expect(scheduler.calls.length, 1); // No landing page request needed.
  });

  test('relative redirects resolve within the same platform', () async {
    respond = (o) async => ResponseBody.fromString(
      '',
      302,
      headers: {
        'location': [
          o.uri.host == '163cn.tv'
              ? 'https://music.163.com/short'
              : '/playlist?id=456',
        ],
      },
    );
    expect(
      (await resolver.resolve('https://163cn.tv/abc', 'wy', scope())).remoteId,
      '456',
    );
    expect(scheduler.calls.length, 2);
  });

  test('redirects reject foreign hosts, credentials and song links', () async {
    for (final location in [
      'https://evil.test/playlist?id=1',
      'https://u:p@music.163.com/playlist?id=1',
      'https://music.163.com/song?id=1',
    ]) {
      respond = (_) async => ResponseBody.fromString(
        '',
        302,
        headers: {
          'location': [location],
        },
      );
      await expectLater(
        resolver.resolve('https://163cn.tv/abc', 'wy', scope()),
        throwsException,
      );
    }
    expect(scheduler.calls.length, 3);
  });

  test(
    'redirect cycles stop, cancellation discards late network results',
    () async {
      respond = (_) async => ResponseBody.fromString(
        '',
        302,
        headers: {
          'location': ['https://163cn.tv/abc'],
        },
      );
      await expectLater(
        resolver.resolve('https://163cn.tv/abc', 'wy', scope()),
        throwsFormatException,
      );
      expect(scheduler.calls.length, 1);
      final pending = Completer<ResponseBody>();
      respond = (_) => pending.future;
      final cancel = CancellationSignal();
      final work = resolver.resolve(
        'https://163cn.tv/abc',
        'wy',
        scope(cancel),
      );
      final assertion = expectLater(work, throwsException);
      await Future<void>.delayed(Duration.zero);
      cancel.cancel();
      await assertion;
      pending.complete(
        ResponseBody.fromString(
          '',
          302,
          headers: {
            'location': ['https://music.163.com/playlist?id=1'],
          },
        ),
      );
    },
  );

  test('Kugou codes resolve canonical collection or special id', () async {
    for (final info in [
      {'type': 4, 'global_collection_id': 'collection_abc'},
      {'type': 2, 'id': 987},
    ]) {
      respond = (o) async {
        expect(o.method, 'POST');
        expect(o.data['data'], '001234');
        return ResponseBody.fromString(
          jsonEncode({
            'status': 1,
            'err_code': 0,
            'data': {'info': info},
          }),
          200,
        );
      };
      final key = await resolver.resolve('酷狗码：001234', 'kg', scope());
      expect(key.remoteId, info['global_collection_id'] ?? '987');
    }
  });

  test('invalid share codes never fall back to a numeric playlist', () async {
    for (final envelope in [
      {
        'status': 0,
        'err_code': 0,
        'data': {
          'info': {'type': 2, 'id': 987},
        },
      },
      {
        'status': 1,
        'data': {
          'info': {'type': 2, 'id': 987},
        },
      },
      {
        'status': 1,
        'err_code': 0,
        'data': {
          'info': {'type': 1, 'id': 987},
        },
      },
    ]) {
      respond = (_) async => ResponseBody.fromString(jsonEncode(envelope), 200);
      await expectLater(
        resolver.resolve('code:123', 'kg', scope()),
        throwsFormatException,
      );
    }
    expect(scheduler.calls.length, 3);
  });

  test(
    'Kugou share page reads collection metadata without executing script',
    () async {
      respond = (_) async => ResponseBody.fromString(
        '<script>var x={"global_collection_id":"collection_test"};</script>',
        200,
      );
      expect(
        (await resolver.resolve(
          'https://www.kugou.com/share?chain=abc&id=wrong',
          'kg',
          scope(),
        )).remoteId,
        'collection_test',
      );
    },
  );
}
