import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/data/catalog/adapters/kg/kugou_catalog_adapter.dart';
import 'package:noramusic/data/catalog/adapters/mg/migu_catalog_adapter.dart';
import 'package:noramusic/data/catalog/adapters/tx/tencent_catalog_adapter.dart';
import 'package:noramusic/data/catalog/adapters/wy/netease_catalog_adapter.dart';
import 'package:noramusic/data/catalog/adapters/shared/catalog_json.dart';
import 'package:noramusic/data/catalog/adapters/shared/catalog_transport.dart';
import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/services/music_platform_strategy.dart';

class _Transport implements CatalogTransport {
  final calls = <Uri>[];
  final forms = <Map<String, String>?>[];
  final bodies = <Map<String, Object?>?>[];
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
    forms.add(form);
    bodies.add(jsonBody);
    var data = respond(uri);
    if (decode != null) data = decode(data as String);
    validate(data);
    return CatalogDocument(data, DateTime.utc(2026, 9, 26), false);
  }
}

RequestScope scope() => RequestScope(
  requestId: 'test',
  generation: 1,
  cancellation: CancellationSignal(),
  deadline: DateTime.now().toUtc().add(const Duration(seconds: 15)),
);

Map<String, dynamic> wyTrack(String id) => {
  'id': id,
  'name': 'Synthetic $id',
  'duration': 201000,
  'album': {
    'id': 55,
    'name': 'Test album',
    'picUrl': 'https://p1.music.126.net/test.jpg',
  },
  'artists': [
    {'id': 7, 'name': 'Artist'},
  ],
};
Map<String, dynamic> mgTrack(String id) => {
  'songId': id,
  'copyrightId': 'copyright-$id',
  'songName': 'Synthetic $id',
  'duration': 201,
  'albumId': '55',
  'album': 'Test album',
  'img1': '/test.webp',
  'singerList': [
    {'id': '7', 'name': 'Artist'},
  ],
  'audioFormats': [
    {'formatType': 'SQ'},
  ],
};
Map<String, dynamic> mgSearchTrack(String id) => {
  'id': id,
  'copyrightId': 'copyright-$id',
  'name': 'Synthetic $id',
  'singers': [
    {'id': '7', 'name': 'Artist'},
  ],
  'albums': [
    {'id': '55', 'name': 'Album'},
  ],
  'imgItems': [
    {'img': 'https://d.musicapp.migu.cn/test.webp'},
  ],
  'lyricUrl': 'https://d.musicapp.migu.cn/test.lrc',
  'newRateFormats': [
    {'formatType': 'SQ', 'size': '5000'},
  ],
};
Map<String, dynamic> txTrack(String mid) => {
  'songmid': mid,
  'songid': 88,
  'songname': 'Synthetic $mid',
  'interval': 201,
  'albummid': 'album-mid',
  'albumname': 'Test album',
  'singer': [
    {'mid': 'artist-mid', 'name': 'Artist'},
  ],
  'strMediaMid': 'media-mid',
  'size320': 5000,
};
Map<String, dynamic> txDetailTrack(String mid) => {
  'mid': mid,
  'id': 88,
  'title': 'Synthetic detail $mid',
  'interval': 201,
  'album': {'mid': 'album-mid', 'name': 'Test album'},
  'singer': [
    {'mid': 'artist-mid', 'name': 'Artist'},
  ],
  'file': {'media_mid': 'media-mid', 'size_320mp3': 5000},
};
Map<String, dynamic> kgTrack(String hash) => {
  'FileHash': hash,
  'SongName': 'Synthetic',
  'Duration': 201,
  'AlbumID': '55',
  'AlbumName': 'Test album',
  'Image': 'http://imge.kugou.com/{size}/test.jpg',
  'Singers': [
    {'id': 7, 'name': 'Artist'},
  ],
};
const hash1 = '0123456789ABCDEF0123456789ABCDEF';
const hash2 = '1123456789ABCDEF0123456789ABCDEF';

void main() {
  late _Transport transport;
  setUp(() => transport = _Transport());

  test('Netease skips numeric image IDs and invalid primary covers', () {
    final adapter = NeteaseCatalogAdapter(transport);
    final track = adapter.mapTrack({
      ...wyTrack('11'),
      'album': {
        'id': 55,
        'name': 'Album',
        'picUrl': '',
        'pic': '123456',
        'blurPicUrl': '//p1.music.126.net/fallback.jpg',
      },
    });
    expect(track.coverUrl.toString(), 'https://p1.music.126.net/fallback.jpg');
    final playlist = adapter.mapPlaylist({
      'id': '11',
      'name': 'Playlist',
      'coverImgUrl': 'not-a-url',
      'picUrl': {'url': '//p1.music.126.net/playlist.jpg'},
    });
    expect(
      playlist.coverUrl.toString(),
      'https://p1.music.126.net/playlist.jpg',
    );
  });

  test('Kugou empty first image does not mask alternate artwork', () {
    final track = KugouCatalogAdapter(transport).mapTrack({
      ...kgTrack(hash1),
      'Image': '',
      'imgurl': '0',
      'trans_param': {'union_cover': '//imge.kugou.com/{size}/fallback.jpg'},
    });
    expect(
      track.coverUrl.toString(),
      'https://imge.kugou.com/400/fallback.jpg',
    );
  });

  test('Migu protocol-relative image is not appended to its default host', () {
    final track = MiguCatalogAdapter(transport)
        .mapTrack({...mgTrack('11'), 'img1': '//img.test/album.jpg'});
    expect(track.coverUrl.toString(), 'https://img.test/album.jpg');
  });

  test('Migu empty image allows an alternate provider image', () {
    final track = MiguCatalogAdapter(transport)
        .mapTrack({...mgTrack('11'), 'img1': '', 'imageUrl': '/alternate.jpg'});
    expect(
      track.coverUrl.toString(),
      'https://d.musicapp.migu.cn/alternate.jpg',
    );
  });

  test(
    'Migu search checks alternate image entries instead of only the first',
    () async {
      transport.respond = (_) => {
        'code': '000000',
        'songResultData': {
          'totalCount': '1',
          'resultList': [
            {
              ...mgSearchTrack('1'),
              'imgItems': [
                {'img': ''},
                {'img': '//img.test/alternate.jpg'},
              ],
            },
          ],
        },
      };
      final result = await MiguCatalogAdapter(transport).search(
        SearchRequest(query: 'fixture', source: SourceCode('mg')),
        scope: scope(),
      );
      expect(
        result.tracks.single.coverUrl.toString(),
        'https://img.test/alternate.jpg',
      );
    },
  );

  test(
    'Netease search advances offset, maps ms and does not fabricate cover',
    () async {
      final adapter = NeteaseCatalogAdapter(transport);
      transport.respond = (_) => {
        'code': 200,
        'result': {
          'songCount': 100,
          'songs': [wyTrack('11')],
        },
      };
      final result = await adapter.search(
        SearchRequest(
          query: 'test',
          source: SourceCode('wy'),
          page: 3,
          pageSize: 15,
        ),
        scope: scope(),
      );
      expect(transport.calls.single.path, '/api/search/get/web');
      expect(transport.forms.single!['offset'], '30');
      expect(result.tracks.single.duration, const Duration(seconds: 201));
      expect(result.tracks.single.key.sourceCode, SourceCode('wy'));
      expect(result.pageInfo.hasMore, isTrue);
    },
  );

  test('Netease search fills missing covers with one detail request', () async {
    final adapter = NeteaseCatalogAdapter(transport);
    transport.respond = (uri) {
      if (uri.path.contains('song/detail')) {
        expect(jsonDecode(uri.queryParameters['ids']!), ['11', '12']);
        return {
          'code': 200,
          'songs': [wyTrack('11'), wyTrack('12')],
        };
      }
      return {
        'code': 200,
        'result': {
          'songCount': 2,
          'songs': [
            for (final id in ['11', '12'])
              {
                ...wyTrack(id),
                'album': {'id': 55, 'name': 'Test album', 'picId': 123},
              },
          ],
        },
      };
    };
    final result = await adapter.search(
      SearchRequest(query: 'test', source: SourceCode('wy')),
      scope: scope(),
    );
    expect(transport.calls.map((uri) => uri.path), [
      '/api/search/get/web',
      '/api/song/detail',
    ]);
    expect(
      result.tracks.map((track) => track.coverUrl.toString()),
      everyElement('https://p1.music.126.net/test.jpg'),
    );
  });

  test('Netease playlist search maps results and advances offset', () async {
    final adapter = NeteaseCatalogAdapter(transport);
    transport.respond = (_) => {
      'code': 200,
      'result': {
        'playlistCount': 45,
        'playlists': [
          {
            'id': 2770902965,
            'name': '民谣排行榜',
            'coverImgUrl': 'http://p1.music.126.net/cover.jpg',
            'description': '民谣歌单',
          },
        ],
      },
    };
    final result = await adapter.search(
      SearchRequest(
        query: '民谣',
        source: SourceCode('wy'),
        type: SearchType.playlist,
        page: 2,
      ),
      scope: scope(),
    );
    expect(transport.forms.single!['type'], '1000');
    expect(transport.forms.single!['offset'], '20');
    expect(result.playlists.single.id, '2770902965');
    expect(result.playlists.single.coverUrl!.scheme, 'https');
    expect(result.tracks, isEmpty);
    expect(result.pageInfo.hasMore, isTrue);
  });

  test('Netease playlist search accepts a real empty page', () async {
    transport.respond = (_) => {
      'code': 200,
      'result': {'playlistCount': 0},
    };
    final result = await NeteaseCatalogAdapter(transport).search(
      SearchRequest(
        query: '没有匹配',
        source: SourceCode('wy'),
        type: SearchType.playlist,
      ),
      scope: scope(),
    );
    expect(result.playlists, isEmpty);
    expect(result.pageInfo.hasMore, isFalse);
  });

  test('Netease search keeps tracks when cover detail fails', () async {
    final adapter = NeteaseCatalogAdapter(transport);
    transport.respond = (uri) {
      if (uri.path.contains('song/detail')) {
        throw catalogFailure(ErrorCodes.catalogUnavailable, 'unavailable');
      }
      return {
        'code': 200,
        'result': {
          'songCount': 1,
          'songs': [
            {
              ...wyTrack('11'),
              'album': {'id': 55, 'name': 'Test album'},
            },
          ],
        },
      };
    };
    final result = await adapter.search(
      SearchRequest(query: 'test', source: SourceCode('wy')),
      scope: scope(),
    );
    expect(result.tracks.single.key.remoteSongId, '11');
    expect(result.tracks.single.coverUrl, isNull);
  });

  test(
    'Netease playlist batches exact IDs beyond initial detail subset',
    () async {
      final adapter = NeteaseCatalogAdapter(transport);
      transport.respond = (uri) {
        if (uri.path.contains('playlist')) {
          return {
            'code': 200,
            'playlist': {
              'id': '700',
              'name': 'Synthetic playlist',
              'trackCount': 3,
              'trackIds': [
                {'id': 11},
                {'id': 12},
                {'id': 13},
              ],
              'tracks': [wyTrack('11')],
            },
          };
        }
        expect(jsonDecode(uri.queryParameters['ids']!), ['13']);
        return {
          'code': 200,
          'songs': [wyTrack('13')],
        };
      };
      final page = await adapter.getPlaylistTracks(
        CatalogEntityKey(
          source: SourceCode('wy'),
          remoteId: '700',
          kind: CatalogEntityKind.playlist,
        ),
        PageRequest(page: 2, pageSize: 2),
        scope: scope(),
      );
      expect(page.items.single.key.remoteSongId, '13');
      expect(page.pageInfo.total, 3);
      expect(page.pageInfo.hasMore, isFalse);
      expect(transport.calls, hasLength(2));
    },
  );

  test(
    'Netease missing IDs fail as restricted, never full empty playlist',
    () async {
      transport.respond = (_) => {
        'code': 200,
        'playlist': {
          'id': '700',
          'name': 'Test',
          'trackCount': 2,
          'trackIds': [
            {'id': 11},
          ],
        },
      };
      await expectLater(
        NeteaseCatalogAdapter(transport).getPlaylist(
          CatalogEntityKey(
            source: SourceCode('wy'),
            remoteId: '700',
            kind: CatalogEntityKind.playlist,
          ),
          scope: scope(),
        ),
        throwsA(
          isA<CatalogException>().having(
            (e) => e.error.code,
            'code',
            ErrorCodes.accessRestricted,
          ),
        ),
      );
    },
  );

  test('Migu fixed page never truncates the provider 20 rows', () async {
    transport.respond = (_) => {
      'code': '000000',
      'songResultData': {
        'totalCount': '80',
        'result': List.generate(20, (i) => mgSearchTrack('${i + 1}')),
      },
    };
    final result = await MiguCatalogAdapter(transport).search(
      SearchRequest(
        query: 'test',
        source: SourceCode('mg'),
        page: 2,
        pageSize: 5,
      ),
      scope: scope(),
    );
    expect(transport.calls.single.queryParameters['pageNo'], '2');
    expect(transport.calls.single.queryParameters['pageSize'], '20');
    expect(result.tracks, hasLength(20));
    expect(result.pageInfo.pageSize, 20);
    expect(result.pageInfo.hasMore, isTrue);
    expect(result.tracks.first.duration, isNull);
    expect(
      result.tracks.first.providerPayload!.musicInfo['meta']['copyrightId'],
      'copyright-1',
    );
    expect(result.tracks.first.coverUrl!.host, 'd.musicapp.migu.cn');
  });

  test('Migu playlist total survives duplicate row deduplication', () async {
    transport.respond = (_) => {
      'code': '000000',
      'data': {
        'totalCount': 40,
        'songList': [mgTrack('11'), mgTrack('11')],
      },
    };
    final page = await MiguCatalogAdapter(transport).getPlaylistTracks(
      CatalogEntityKey(
        source: SourceCode('mg'),
        remoteId: '700',
        kind: CatalogEntityKind.playlist,
      ),
      PageRequest(),
      scope: scope(),
    );
    expect(transport.calls.single.host, 'app.c.nf.migu.cn');
    expect(page.items, hasLength(1));
    expect(page.pageInfo.total, 40);
    expect(page.pageInfo.hasMore, isTrue);
  });

  test(
    'Migu playlist caps provider page size before calculating hasMore',
    () async {
      transport.respond = (uri) {
        expect(uri.queryParameters['pageSize'], '50');
        return {
          'code': '000000',
          'data': {
            'totalCount': 197,
            'songList': [for (var i = 0; i < 50; i++) mgTrack('$i')],
          },
        };
      };
      final page = await MiguCatalogAdapter(transport).getPlaylistTracks(
        CatalogEntityKey(
          source: SourceCode('mg'),
          remoteId: '700',
          kind: CatalogEntityKind.playlist,
        ),
        PageRequest(pageSize: 100),
        scope: scope(),
      );
      expect(page.pageInfo.pageSize, 50);
      expect(page.pageInfo.providerRawCount, 50);
      expect(page.pageInfo.hasMore, isTrue);
    },
  );

  test('Migu playlist metadata and tracks use their public hosts', () async {
    transport.respond = (uri) => uri.host == 'c.musicapp.migu.cn'
        ? {
            'code': '000000',
            'data': {
              'musicListId': '700',
              'title': 'Synthetic playlist',
              'summary': 'Fixture',
            },
          }
        : {
            'code': '000000',
            'data': {
              'totalCount': 1,
              'songList': [mgTrack('11')],
            },
          };
    final adapter = MiguCatalogAdapter(transport);
    await adapter.getPlaylist(
      CatalogEntityKey(
        source: SourceCode('mg'),
        remoteId: '700',
        kind: CatalogEntityKind.playlist,
      ),
      scope: scope(),
    );
    await adapter.getPlaylistTracks(
      CatalogEntityKey(
        source: SourceCode('mg'),
        remoteId: '700',
        kind: CatalogEntityKind.playlist,
      ),
      PageRequest(),
      scope: scope(),
    );
    expect(transport.calls.map((uri) => uri.host), [
      'c.musicapp.migu.cn',
      'app.c.nf.migu.cn',
    ]);
  });

  test(
    'Migu curated recommendations filter non-playlist homepage items',
    () async {
      transport.respond = (_) => {
        'code': '000000',
        'data': {
          'contents': [
            {
              'contents': [
                {'view': 'Banner', 'txt': 'Not a playlist'},
                {
                  'view': 'ZJ-SongList-Item',
                  'resId': '700',
                  'txt': 'Real fixture',
                },
              ],
            },
          ],
        },
      };
      final result = await MiguCatalogAdapter(transport).recommendedPlaylists(
        CatalogListRequest(source: SourceCode('mg'), page: PageRequest()),
        scope: scope(),
      );
      expect(result.items.single.id, '700');
      expect(result.pageInfo.hasMore, isFalse);
    },
  );

  test(
    'Tencent uses song mid, media mid and second duration independently',
    () async {
      transport.respond = (_) => {
        'code': 0,
        'data': {
          'song': {
            'curpage': 3,
            'totalnum': 90,
            'list': [txTrack('song-mid')],
          },
        },
      };
      final result = await TencentCatalogAdapter(transport).search(
        SearchRequest(query: 'test', source: SourceCode('tx'), page: 3),
        scope: scope(),
      );
      expect(transport.calls.single.queryParameters['p'], '3');
      expect(result.tracks.single.key.remoteSongId, 'song-mid');
      expect(
        result.tracks.single.providerPayload!.musicInfo['meta']['strMediaMid'],
        'media-mid',
      );
      expect(result.tracks.single.duration, const Duration(seconds: 201));
    },
  );

  test('Tencent recommendation inclusive range and UTF-8 parameters', () async {
    transport.respond = (_) => {
      'code': 0,
      'data': {
        'sum': 100,
        'sin': 20,
        'list': [
          {'dissid': '700', 'dissname': 'Fixture'},
        ],
      },
    };
    await TencentCatalogAdapter(transport).recommendedPlaylists(
      CatalogListRequest(source: SourceCode('tx'), page: PageRequest(page: 2)),
      scope: scope(),
    );
    expect(transport.calls.single.queryParameters['sin'], '20');
    expect(transport.calls.single.queryParameters['ein'], '39');
    expect(transport.calls.single.queryParameters['outCharset'], 'utf-8');
  });

  test(
    'Tencent playlist import uses the current nested playlist endpoint',
    () async {
      transport.respond = (_) => {
        'code': 0,
        'data': {
          'cdlist': [
            {
              'disstid': '700',
              'dissname': 'Synthetic playlist',
              'desc': 'Fixture',
              'logo': 'https://img.example/cover.jpg',
              'total_song_num': 1,
              'songlist': [txTrack('song-mid')],
            },
          ],
        },
      };
      final adapter = TencentCatalogAdapter(transport);
      final key = CatalogEntityKey(
        source: SourceCode('tx'),
        remoteId: '700',
        kind: CatalogEntityKind.playlist,
      );
      await adapter.getPlaylist(key, scope: scope());
      final page = await adapter.getPlaylistTracks(
        key,
        PageRequest(),
        scope: scope(),
      );
      expect(transport.calls.map((uri) => uri.path), [
        '/v8/fcg-bin/fcg_v8_playlist_cp.fcg',
        '/v8/fcg-bin/fcg_v8_playlist_cp.fcg',
      ]);
      expect(
        transport.calls.every((uri) => uri.queryParameters['id'] == '700'),
        isTrue,
      );
      expect(page.items.single.key.remoteSongId, 'song-mid');
    },
  );

  test('Tencent playlist accepts detail-shaped song rows', () async {
    transport.respond = (_) => {
      'code': 0,
      'data': {
        'cdlist': [
          {
            'disstid': '701',
            'dissname': 'Detail-shaped playlist',
            'desc': 'Fixture',
            'logo': 'https://img.example/cover.jpg',
            'total_song_num': 1,
            'songlist': [txDetailTrack('detail-song-mid')],
          },
        ],
      },
    };
    final adapter = TencentCatalogAdapter(transport);
    final key = CatalogEntityKey(
      source: SourceCode('tx'),
      remoteId: '701',
      kind: CatalogEntityKind.playlist,
    );
    final page = await adapter.getPlaylistTracks(
      key,
      PageRequest(),
      scope: scope(),
    );
    expect(page.items.single.key.remoteSongId, 'detail-song-mid');
    expect(page.items.single.title, 'Synthetic detail detail-song-mid');
    expect(page.items.single.album?.remoteId, 'album-mid');
  });

  test('Tencent nonzero privacy subcode remains AccessRestricted', () async {
    transport.respond = (_) => {
      'code': 0,
      'subcode': 4000,
      'msg': 'check privacy error!',
    };
    await expectLater(
      TencentCatalogAdapter(transport).getPlaylist(
        CatalogEntityKey(
          source: SourceCode('tx'),
          remoteId: '700',
          kind: CatalogEntityKind.playlist,
        ),
        scope: scope(),
      ),
      throwsA(
        isA<CatalogException>().having(
          (e) => e.error.code,
          'code',
          ErrorCodes.accessRestricted,
        ),
      ),
    );
  });

  test(
    'Kugou maps stable hash and HTTPS image without carrying private fields',
    () async {
      transport.respond = (_) => {
        'status': 1,
        'error_code': 0,
        'data': {
          'page': 2,
          'total': 50,
          'lists': [kgTrack(hash1), kgTrack(hash2)],
        },
      };
      final result = await KugouCatalogAdapter(transport).search(
        SearchRequest(query: 'test', source: SourceCode('kg'), page: 2),
        scope: scope(),
      );
      expect(result.tracks.first.key.remoteSongId, hash1);
      expect(
        result.tracks.first.coverUrl.toString(),
        'https://imge.kugou.com/400/test.jpg',
      );
      expect(result.tracks.first.duration, const Duration(seconds: 201));
      expect(result.pageInfo.hasMore, isTrue);
    },
  );

  test('Kugou fixed recommendation page retains all 30 rows', () async {
    transport.respond = (_) => {
      'plist': {
        'list': {
          'total': 60,
          'info': List.generate(
            30,
            (i) => {'specialid': i + 1, 'specialname': 'List $i'},
          ),
        },
      },
    };
    final result = await KugouCatalogAdapter(transport).recommendedPlaylists(
      CatalogListRequest(source: SourceCode('kg'), page: PageRequest()),
      scope: scope(),
    );
    expect(result.items, hasLength(30));
    expect(result.pageInfo.pageSize, 30);
    expect(result.pageInfo.hasMore, isTrue);
  });

  test(
    'Kugou playlist uses server pages and maps filename-only rows',
    () async {
      final songs = [
        {
          'hash': hash1,
          'filename': 'Artist - Synthetic - Live',
          'duration': 201,
          'album_id': 55,
        },
      ];
      transport.respond = (uri) => {
        'status': 1,
        'errcode': 0,
        'data': uri.path.endsWith('/info')
            ? {
                'specialid': 700,
                'specialname': 'Synthetic playlist',
                'songcount': 21,
                'global_specialid': 'collection_test',
              }
            : {'total': 21, 'info': songs},
      };
      final result = await KugouCatalogAdapter(transport).getPlaylistTracks(
        CatalogEntityKey(
          source: SourceCode('kg'),
          remoteId: '700',
          kind: CatalogEntityKind.playlist,
        ),
        PageRequest(page: 2),
        scope: scope(),
      );
      expect(result.items.single.duration, const Duration(seconds: 201));
      expect(result.items.single.title, 'Synthetic - Live');
      expect(result.items.single.artists.single.name, 'Artist');
      expect(result.warnings, isEmpty);
      expect(result.pageInfo.total, 21);
      expect(result.pageInfo.hasMore, isFalse);
      expect(transport.calls.last.path, '/api/v5/special/song_v2');
      expect(transport.calls.last.queryParameters['page'], '2');
      expect(transport.calls.last.queryParameters['pagesize'], '20');
      expect(
        transport.calls.last.queryParameters['global_specialid'],
        'collection_test',
      );
      expect(transport.calls.last.queryParameters['signature'], isNotEmpty);
    },
  );

  test(
    'Kugou truncated server page is retryable, never a complete subset',
    () async {
      transport.respond = (uri) => {
        'status': 1,
        'errcode': 0,
        'data': uri.path.endsWith('/info')
            ? {
                'specialid': 700,
                'specialname': 'Fixture',
                'songcount': 40,
                'global_specialid': 'collection_test',
              }
            : {'total': 40, 'info': []},
      };
      await expectLater(
        KugouCatalogAdapter(transport).getPlaylistTracks(
          CatalogEntityKey(
            source: SourceCode('kg'),
            remoteId: '700',
            kind: CatalogEntityKind.playlist,
          ),
          PageRequest(),
          scope: scope(),
        ),
        throwsA(
          isA<CatalogException>()
              .having((e) => e.error.code, 'code', ErrorCodes.paginationStalled)
              .having((e) => e.error.retryable, 'retryable', isTrue),
        ),
      );
    },
  );

  test(
    'Kugou gcid resolves collection before loading the requested page',
    () async {
      transport.respond = (uri) => {
        'status': 1,
        'errcode': 0,
        'data': switch (uri.path) {
          '/v1/songlist/batch_decode' => {
            'list': [
              {'global_collection_id': 'collection_test'},
            ],
          },
          '/api/v5/special/info_v2' => {
            'specialname': 'Fixture',
            'songcount': 1,
          },
          _ => {
            'total': 1,
            'info': [
              {'hash': hash1, 'filename': 'Artist - Synthetic'},
            ],
          },
        },
      };
      final result = await KugouCatalogAdapter(transport).getPlaylistTracks(
        CatalogEntityKey(
          source: SourceCode('kg'),
          remoteId: 'gcid_test',
          kind: CatalogEntityKind.playlist,
        ),
        PageRequest(),
        scope: scope(),
      );
      expect(result.items, hasLength(1));
      expect(result.pageInfo.hasMore, isFalse);
      expect(transport.bodies.first!['data'], [
        {'id': 'gcid_test', 'id_type': 2},
      ]);
    },
  );

  test(
    'Tencent chart uses offset pagination beyond the old 300 row cap',
    () async {
      transport.respond = (uri) {
        if (uri.path.endsWith('top.html')) {
          return '<i data-tid="top/26" data-date="2026-09-27">';
        }
        final request = transport.bodies.last!;
        final param = (request['toplist'] as Map)['param'] as Map;
        final offset = param['offset'] as int;
        expect(param['num'], 20);
        expect(param.containsKey('begin'), isFalse);
        return {
          'code': 0,
          'toplist': {
            'code': 0,
            'data': {
              'data': {'totalNum': 325},
              'songInfoList': List.generate(
                offset == 320 ? 5 : 20,
                (i) => {
                  'mid': 'mid-${offset + i}',
                  'id': offset + i,
                  'title': 'Synthetic ${offset + i}',
                  'album': <String, dynamic>{},
                  'singer': [
                    {'name': 'Artist'},
                  ],
                },
              ),
            },
          },
        };
      };
      final adapter = TencentCatalogAdapter(transport);
      final key = CatalogEntityKey(
        source: SourceCode('tx'),
        remoteId: 'chart-26',
        kind: CatalogEntityKind.playlist,
      );
      final page = await adapter.getPlaylistTracks(
        key,
        PageRequest(page: 16),
        scope: scope(),
      );
      expect(page.items.first.key.remoteSongId, 'mid-300');
      expect(page.pageInfo.total, 325);
      expect(page.pageInfo.hasMore, isTrue);
      final last = await adapter.getPlaylistTracks(
        key,
        PageRequest(page: 17),
        scope: scope(),
      );
      expect(last.items, hasLength(5));
      expect(last.pageInfo.hasMore, isFalse);
    },
  );

  test(
    'Migu requests all chart contents and rejects a truncated snapshot',
    () async {
      transport.respond = (uri) {
        expect(uri.queryParameters['needAll'], '1');
        return {
          'code': '000000',
          'columnInfo': {'contentsCount': 50, 'contents': []},
        };
      };
      await expectLater(
        MiguCatalogAdapter(transport).getPlaylistTracks(
          CatalogEntityKey(
            source: SourceCode('mg'),
            remoteId: 'chart-1',
            kind: CatalogEntityKind.playlist,
          ),
          PageRequest(),
          scope: scope(),
        ),
        throwsA(
          isA<CatalogException>().having(
            (e) => e.error.code,
            'code',
            ErrorCodes.paginationStalled,
          ),
        ),
      );
    },
  );

  test('literal extractor respects escaped strings and fails non-JSON', () {
    expect(assignedJson(r'var data=[{"title":"a ] \" b"}], x=2;', 'data'), [
      {'title': 'a ] " b'},
    ]);
    expect(
      () => assignedJson('var data=[run()];', 'data'),
      throwsFormatException,
    );
    expect(
      () => assignedJson('no script', 'data'),
      throwsA(isA<CatalogException>()),
    );
  });

  test(
    'Kugou groups preserve quality hashes and raw pagination count',
    () async {
      transport.respond = (_) => {
        'status': 1,
        'error_code': 0,
        'data': {
          'page': 1,
          'total': 2,
          'lists': [
            {
              ...kgTrack(hash1),
              'HQFileHash': hash2,
              'HQFileSize': 5000,
              'Grp': [kgTrack(hash2)],
            },
          ],
        },
      };
      final page = await KugouCatalogAdapter(transport).search(
        SearchRequest(query: 'test', source: SourceCode('kg'), pageSize: 1),
        scope: scope(),
      );
      expect(page.tracks, hasLength(2));
      expect(page.pageInfo.providerRawCount, 1);
      expect(page.pageInfo.hasMore, isTrue);
      expect(
        page
            .tracks
            .first
            .providerPayload!
            .musicInfo['meta']['_qualitys']['320k'],
        {'type': '320k', 'hash': hash2, 'size': 5000},
      );
    },
  );

  test(
    'Migu resultList snapshot flattens nested arrays and keeps safe lyrics',
    () async {
      transport.respond = (_) => {
        'code': '000000',
        'songResultData': {
          'totalCount': '2',
          'resultList': [
            [mgSearchTrack('1')],
            [mgSearchTrack('2')],
          ],
        },
      };
      final page = await MiguCatalogAdapter(transport).search(
        SearchRequest(query: 'test', source: SourceCode('mg')),
        scope: scope(),
      );
      expect(page.tracks, hasLength(2));
      expect(page.pageInfo.hasMore, isFalse);
      expect(
        page.tracks.first.providerPayload!.musicInfo['meta']['lrcUrl'],
        'https://d.musicapp.migu.cn/test.lrc',
      );
      expect(
        page
            .tracks
            .first
            .providerPayload!
            .musicInfo['meta']['_qualitys']['flac'],
        {'type': 'flac', 'size': '5000'},
      );
    },
  );

  test('numeric payload IDs keep type while SongKey stays a string', () {
    final wy = NeteaseCatalogAdapter(transport).mapTrack({
      'id': 88,
      'name': 'Synthetic',
      'dt': 123456,
      'al': {'id': 55, 'name': 'Album'},
      'ar': [
        {'id': 7, 'name': 'Artist'},
      ],
    });
    final tx = TencentCatalogAdapter(transport).mapTrack(txTrack('mid'));
    expect(wy.key.remoteSongId, '88');
    expect(wy.duration, const Duration(milliseconds: 123456));
    expect(wy.providerPayload!.musicInfo['meta']['songId'], 88);
    expect(tx.providerPayload!.musicInfo['meta']['songId'], 88);
  });

  test('wrong source and unsupported types never hit any transport', () async {
    final adapters = <MusicPlatformStrategy>[
      KugouCatalogAdapter(transport),
      TencentCatalogAdapter(transport),
      NeteaseCatalogAdapter(transport),
      MiguCatalogAdapter(transport),
    ];
    for (final adapter in adapters) {
      await expectLater(
        adapter.search(
          SearchRequest(query: 'test', source: SourceCode.kw),
          scope: scope(),
        ),
        throwsFormatException,
      );
      await expectLater(
        adapter.search(
          SearchRequest(
            query: 'test',
            source: adapter.code,
            type: SearchType.artist,
          ),
          scope: scope(),
        ),
        throwsA(isA<CatalogException>()),
      );
    }
    expect(transport.calls, isEmpty);
  });
}
