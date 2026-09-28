import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/data/catalog/adapters/kw/kw_catalog_mapper.dart';
import 'package:noramusic/data/catalog/adapters/kw/kw_discovery_catalog.dart';
import 'package:noramusic/data/catalog/adapters/shared/catalog_json.dart';
import 'package:noramusic/data/catalog/adapters/shared/catalog_transport.dart';
import 'package:noramusic/data/catalog/adapters/wy/netease_catalog_adapter.dart';
import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/features/catalog/presentation/catalog_widgets.dart';
import 'package:noramusic/infrastructure/network/catalog_network_image.dart';
import 'package:noramusic/infrastructure/persistence/app_database.dart';
import 'package:noramusic/infrastructure/persistence/persistence_providers.dart';

class _Transport implements CatalogTransport {
  late Object? Function(Uri, RequestScope) respond;
  final calls = <Uri>[];

  @override
  Future<CatalogDocument> get(
    Uri uri, {
    required RequestScope scope,
    required void Function(Object?) validate,
    String resource = 'json',
    Object? Function(String)? decode,
    Map<String, String>? form,
    Map<String, Object?>? jsonBody,
  }) async {
    calls.add(uri);
    final raw = respond(uri, scope);
    final value = decode == null ? raw : decode(raw as String);
    validate(value);
    return CatalogDocument(
      value,
      DateTime.utc(2026, 9, 26),
      false,
      cacheKey: 'fixture-cache-key',
      expiresAt: DateTime.utc(2026, 9, 26, 0, 45),
      etag: 'fixture-etag',
    );
  }
}

RequestScope _scope() => RequestScope(
  requestId: 'cover-test',
  generation: 1,
  cancellation: CancellationSignal(),
  deadline: DateTime.now().toUtc().add(const Duration(seconds: 15)),
);

Map<String, Object?> _song(String id, {String? pic}) => {
  'id': id,
  'name': 'Fixture $id',
  'artist': 'Fixture artist',
  'pic': ?pic,
};

void main() {
  late _Transport transport;
  late KwDiscoveryCatalog kw;
  setUp(() {
    transport = _Transport();
    kw = KwDiscoveryCatalog(transport, KwCatalogJsonMapper());
  });

  test('Kuwo chart leaves with empty child retain their real covers', () async {
    transport.respond = (_, _) => jsonEncode({
      'child': [
        {
          'source': '5',
          'child': [
            {
              'source': '1',
              'sourceid': '93',
              'name': 'Fixture chart',
              'pic': 'http://img3.kwcdn.kuwo.cn/chart.png',
              'child': <Object?>[],
            },
          ],
        },
      ],
    });
    final result = await kw.charts(
      CatalogListRequest(source: SourceCode.kw, page: PageRequest()),
      _scope(),
    );
    expect(result.items.single.id, 'chart-93');
    expect(result.items.single.title, 'Fixture chart');
    expect(result.items.single.coverUrl!.host, 'img3.kwcdn.kuwo.cn');
    // kwcdn serves HTTP only (its HTTPS cert has an invalid altname), so the
    // cover must not be upgraded to https or it will fail to load on device.
    expect(result.items.single.coverUrl!.scheme, 'http');
  });

  test('Kuwo song list is not blocked by cover requests', () async {
    final scope = _scope();
    transport.respond = (uri, childScope) {
      expect(uri.host, 'kbangserver.kuwo.cn');
      expect(uri.queryParameters['pn'], '1');
      return jsonEncode({
        'num': 10,
        'musiclist': [
          _song('11'),
          _song('12', pic: 'http://img1.kuwo.cn/12.jpg'),
        ],
      });
    };
    final result = await kw.chartTracks(
      'chart-93',
      PageRequest(page: 2, pageSize: 2),
      scope,
    );
    expect(result.items.map((t) => t.coverUrl?.path), [null, '/12.jpg']);
    expect(result.pageInfo.page, 2);
    expect(result.pageInfo.providerRawCount, 2);
    expect(result.pageInfo.hasMore, isTrue);
    expect(transport.calls, hasLength(1));
  });

  test('Kuwo cover lookup preserves cache lifetime and cancellation', () async {
    final scope = _scope();
    transport.respond = (uri, _) {
      expect(uri.host, 'artistpicserver.kuwo.cn');
      expect(uri.queryParameters['rid'], '11');
      expect(uri.queryParameters['pictype'], '1000');
      expect(uri.queryParameters['size'], '1000');
      return 'http://img1.kwcdn.kuwo.cn/11.jpg\n';
    };
    final result = await kw.songCover('11', scope);
    expect(result.uri.scheme, 'http');
    expect(result.uri.path, '/11.jpg');
    expect(result.cacheKey, 'fixture-cache-key');
    expect(result.expiresAt, DateTime.utc(2026, 9, 26, 0, 45));
    expect(result.etag, 'fixture-etag');
  });

  test('Kuwo cancellation during cover lookup is not swallowed', () async {
    transport.respond = (uri, _) {
      if (uri.host == 'artistpicserver.kuwo.cn') {
        throw catalogFailure('Cancelled', 'Cancelled');
      }
      return jsonEncode({
        'num': 1,
        'musiclist': [_song('11')],
      });
    };
    await expectLater(
      kw.songCover('11', _scope()),
      throwsA(
        isA<CatalogException>().having(
          (error) => error.error.code,
          'code',
          'Cancelled',
        ),
      ),
    );
  });

  test('Netease maps playlist and album covers to HTTPS', () {
    final wy = NeteaseCatalogAdapter(transport);
    final playlist = wy.mapPlaylist({
      'id': 1,
      'name': 'Fixture playlist',
      'coverImgUrl': '',
      'picUrl': 'http://p2.music.126.net/playlist.jpg',
    });
    final track = wy.mapTrack({
      'id': 2,
      'name': 'Fixture song',
      'al': {
        'name': 'Fixture album',
        'picUrl': 'http://p1.music.126.net/a.jpg',
      },
      'ar': [
        {'name': 'Fixture artist'},
      ],
    });
    expect(
      playlist.coverUrl.toString(),
      'https://p2.music.126.net/playlist.jpg',
    );
    expect(track.coverUrl.toString(), 'https://p1.music.126.net/a.jpg');
  });

  testWidgets('all platform images share persistent public cache', (
    tester,
  ) async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    late CatalogNetworkImage image;
    late CatalogNetworkImage kuwo;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: Consumer(
          builder: (context, ref, _) {
            image = catalogCover(
              ref,
              Uri.parse('https://p1.music.126.net/a.jpg'),
              SourceCode('wy'),
            ) as CatalogNetworkImage;
            kuwo = catalogCover(
              ref,
              Uri.parse('http://img1.kuwo.cn/a.jpg'),
              SourceCode.kw,
            ) as CatalogNetworkImage;
            return const SizedBox();
          },
        ),
      ),
    );
    expect(image.platform, 'wy');
    expect(CatalogNetworkImage.userAgent, startsWith('Mozilla/5.0 ('));
    expect(kuwo.platform, 'kw');
    expect(identical(image.cache, kuwo.cache), isTrue);
  });
}
