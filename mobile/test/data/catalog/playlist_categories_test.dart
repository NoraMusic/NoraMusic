import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/data/catalog/adapters/kg/kugou_catalog_adapter.dart';
import 'package:noramusic/data/catalog/adapters/kw/kw_catalog_mapper.dart';
import 'package:noramusic/data/catalog/adapters/kw/kw_discovery_catalog.dart';
import 'package:noramusic/data/catalog/adapters/mg/migu_catalog_adapter.dart';
import 'package:noramusic/data/catalog/adapters/tx/tencent_catalog_adapter.dart';
import 'package:noramusic/data/catalog/adapters/wy/netease_catalog_adapter.dart';
import 'package:noramusic/data/catalog/adapters/shared/catalog_transport.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/song_key.dart';

class CategoryTransport implements CatalogTransport {
  final calls = <Uri>[];
  late Object? Function(Uri) respond;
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
    final data = respond(uri);
    validate(data);
    return CatalogDocument(data, DateTime.utc(2026, 9, 27), false);
  }
}

RequestScope scope() => RequestScope(
  requestId: 'categories-test',
  generation: 1,
  cancellation: CancellationSignal(),
  deadline: DateTime.now().toUtc().add(const Duration(seconds: 15)),
);

CatalogListRequest request(String source, String category, {int page = 1}) =>
    CatalogListRequest(
      source: SourceCode(source),
      category: category,
      page: PageRequest(page: page, pageSize: 8),
    );

void main() {
  test(
    'Kuwo retains digest, merges hot tags and routes collection categories',
    () async {
      final transport = CategoryTransport()
        ..respond = (uri) {
          if (uri.path == '/er.s') {
            return [
              {
                'list': [
                  {
                    'type': 'songlist',
                    'digest': '8',
                    'id': '77',
                    'name': 'Collection',
                  },
                  {
                    'type': 'artist',
                    'digest': '4',
                    'id': '66',
                    'name': 'Artist',
                  },
                ],
              },
            ];
          }
          return {
            'code': 200,
            'data': [
              {
                'name': 'Themes',
                'data': [
                  {'id': '12', 'name': 'Provider Category', 'digest': '43'},
                  {'id': '44', 'name': 'Unknown', 'digest': '99'},
                ],
              },
            ],
          };
        };
      final adapter = KwDiscoveryCatalog(transport, KwCatalogJsonMapper());
      final categories = await adapter.categories(scope());
      expect(categories.single.id, '12-43');
      expect(categories.single.hot, isTrue);
      final result = await adapter.recommended(
        request('kw', categories.single.id),
        scope(),
      );
      expect(result.items.single.id, 'digest-8__77');
      expect(result.pageInfo.hasMore, isFalse);
      expect(transport.calls.last.queryParameters['type'], 'get_pc_qz_data');
      expect(transport.calls.last.queryParameters['id'], '12');
    },
  );

  test('Kuwo ordinary tags use raw ID instead of display name', () async {
    final transport = CategoryTransport()
      ..respond = (_) => {
        'code': 200,
        'data': {'total': 0, 'data': []},
      };
    final adapter = KwDiscoveryCatalog(transport, KwCatalogJsonMapper());
    await adapter.recommended(request('kw', '173-10000'), scope());
    expect(transport.calls.single.path, endsWith('getTagPlayList'));
    expect(transport.calls.single.queryParameters['id'], '173');
  });

  test(
    'Kugou category IDs, hot tags and provider pagination are preserved',
    () async {
      final transport = CategoryTransport()
        ..respond = (uri) {
          if (uri.queryParameters['is_ajax'] == '1') {
            return {
              'status': 1,
              'special_db': [
                {'specialid': 11, 'specialname': 'Playlist'},
              ],
            };
          }
          return {
            'status': 1,
            'data': {
              'params': {'total': 41, 'pagesize': 20},
              'hotTag': {
                'status': 1,
                'data': {
                  '0': {'special_id': '12'},
                },
              },
              'tagids': {
                'Themes': {
                  'data': [
                    {'id': 12, 'name': 'Classic'},
                  ],
                },
              },
            },
          };
        };
      final adapter = KugouCatalogAdapter(transport);
      final tags = await adapter.playlistCategories(scope: scope());
      expect(tags.single.id, '12');
      expect(tags.single.hot, isTrue);
      final result = await adapter.recommendedPlaylists(
        request('kg', tags.single.id, page: 2),
        scope: scope(),
      );
      expect(result.items.single.title, 'Playlist');
      expect(result.pageInfo.pageSize, 20);
      expect(result.pageInfo.hasMore, isTrue);
      expect(transport.calls.last.queryParameters['c'], '12');
      expect(transport.calls.last.queryParameters['p'], '2');
    },
  );

  test('QQ groups use category IDs and request the chosen ID', () async {
    final transport = CategoryTransport()
      ..respond = (uri) {
        if ((jsonDecode(uri.queryParameters['data']!) as Map).containsKey(
          'tags',
        )) {
          return {
            'code': 0,
            'tags': {
              'code': 0,
              'data': {
                'v_group': [
                  {
                    'group_name': '热门',
                    'v_item': [
                      {'id': 3317, 'name': 'Official'},
                    ],
                  },
                ],
              },
            },
          };
        }
        return {
          'code': 0,
          'playlist': {
            'code': 0,
            'data': {
              'content': {
                'total_cnt': 1,
                'v_item': [
                  {
                    'basic': {
                      'tid': '55',
                      'title': 'Real category list',
                    'cover': <String, dynamic>{},
                    },
                  },
                ],
              },
            },
          },
        };
      };
    final adapter = TencentCatalogAdapter(transport);
    final tags = await adapter.playlistCategories(scope: scope());
    final body =
        jsonDecode(transport.calls.single.queryParameters['data']!) as Map;
    expect(body['tags']['method'], 'get_all_categories');
    expect(tags.single.hot, isTrue);
    final result = await adapter.recommendedPlaylists(
      request('tx', tags.single.id),
      scope: scope(),
    );
    expect(result.items.single.id, '55');
    final listBody =
        jsonDecode(transport.calls.last.queryParameters['data']!) as Map;
    expect(listBody['playlist']['method'], 'get_category_content');
    expect(listBody['playlist']['param']['category_id'], 3317);
  });

  test(
    'Netease uses returned category name as its provider identifier',
    () async {
      final transport = CategoryTransport()
        ..respond = (uri) => uri.path.endsWith('catalogue')
            ? {
                'code': 200,
                'categories': {'2': 'Scenes'},
                'sub': [
                  {'name': 'Study', 'category': 2, 'hot': true},
                ],
              }
            : {'code': 200, 'total': 0, 'playlists': []};
      final adapter = NeteaseCatalogAdapter(transport);
      final tags = await adapter.playlistCategories(scope: scope());
      expect(tags.single.group, 'Scenes');
      await adapter.recommendedPlaylists(
        request('wy', tags.single.id),
        scope: scope(),
      );
      expect(transport.calls.last.queryParameters['cat'], 'Study');
    },
  );

  test('Migu categories and nested list responses honor nextPageUrl', () async {
    final transport = CategoryTransport()
      ..respond = (uri) {
        if (uri.path.contains('taglist')) {
          return {
            'code': '000000',
            'data': [
              {
                'content': [
                  {
                    'texts': ['Pop', '100'],
                  },
                ],
                'header': {'title': 'Hot'},
              },
            ],
          };
        }
        return {
          'code': '000000',
          'data': {
            'nextPageUrl': '',
            'contentItemList': [
              {},
              {
                'itemList': [
                  {
                    'title': 'Playlist',
                    'logEvent': {'contentId': '22'},
                  },
                ],
              },
            ],
          },
        };
      };
    final adapter = MiguCatalogAdapter(transport);
    final tags = await adapter.playlistCategories(scope: scope());
    expect(tags.single.hot, isTrue);
    final result = await adapter.recommendedPlaylists(
      request('mg', tags.single.id),
      scope: scope(),
    );
    expect(result.items.single.id, '22');
    expect(result.pageInfo.hasMore, isFalse);
    expect(result.pageInfo.total, isNull);
    expect(transport.calls.last.queryParameters['tagId'], '100');
  });
}
