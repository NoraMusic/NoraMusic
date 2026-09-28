import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/data/catalog/adapters/kg/kugou_catalog_adapter.dart';
import 'package:noramusic/data/catalog/adapters/mg/migu_catalog_adapter.dart';
import 'package:noramusic/data/catalog/adapters/shared/catalog_transport.dart';
import 'package:noramusic/data/catalog/adapters/tx/tencent_catalog_adapter.dart';
import 'package:noramusic/data/catalog/adapters/wy/netease_catalog_adapter.dart';
import 'package:noramusic/domain/models/comments.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/song_key.dart';

final class _Transport implements CatalogTransport {
  final calls = <Uri>[];
  final forms = <Map<String, String>?>[];
  final jsonBodies = <Map<String, Object?>?>[];
  late Object? Function(Uri uri) respond;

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
    jsonBodies.add(jsonBody);
    var value = respond(uri);
    if (decode != null) value = decode(value as String);
    validate(value);
    return CatalogDocument(value, DateTime.utc(2026, 9, 25), false);
  }
}

RequestScope _scope() => RequestScope(
  requestId: 'metadata-test',
  generation: 1,
  deadline: DateTime.utc(2026, 9, 25, 12).add(const Duration(minutes: 1)),
  cancellation: CancellationSignal(),
);

Map<String, dynamic> _trackRow(SourceCode source) => switch (source.value) {
  'kg' => {
    'FileHash': '0123456789ABCDEF0123456789ABCDEF',
    'SongName': '酷狗测试曲',
    'Duration': 201,
    'Singers': [
      {'id': 1, 'name': '作者'},
    ],
  },
  'tx' => {
    'songmid': 'tx-mid',
    'songid': 88,
    'songname': 'QQ 测试曲',
    'interval': 201,
    'albummid': 'album-mid',
    'albumname': '专辑',
    'singer': [
      {'mid': 'artist-mid', 'name': '作者'},
    ],
  },
  'wy' => {
    'id': 33894312,
    'name': '网易测试曲',
    'dt': 201000,
    'album': {'id': 1, 'name': '专辑'},
    'artists': [
      {'id': 2, 'name': '作者'},
    ],
  },
  'mg' => {
    'songId': 'mg-song',
    'copyrightId': 'mg-copyright',
    'songName': '咪咕测试曲',
    'duration': 201,
    'album': '专辑',
    'albumId': '1',
    'singerList': [
      {'id': '2', 'name': '作者'},
    ],
    'lrcUrl': 'https://d.musicapp.migu.cn/test.lrc',
  },
  _ => throw StateError('unsupported test source'),
};

void main() {
  test('all registered sources advertise real lyrics and comments', () {
    final transports = List.generate(4, (_) => _Transport());
    final adapters = [
      KugouCatalogAdapter(transports[0]),
      TencentCatalogAdapter(transports[1]),
      NeteaseCatalogAdapter(transports[2]),
      MiguCatalogAdapter(transports[3]),
    ];
    for (final adapter in adapters) {
      expect(adapter.capabilities.lyrics, isTrue);
      expect(adapter.capabilities.comments, isTrue);
    }
  });

  test('Kugou resolves an LRC candidate and comments', () async {
    final transport = _Transport();
    transport.respond = (uri) {
      if (uri.path == '/search') {
        return {
          'errcode': 200,
          'candidates': [
            {'id': '1', 'accesskey': 'key'},
          ],
        };
      }
      if (uri.path == '/download') {
        return {
          'error_code': 0,
          'content': base64Encode(utf8.encode('[00:01.00]歌词')),
        };
      }
      return {
        'err_code': 0,
        'count': 1,
        'list': [
          {
            'id': 'comment-1',
            'user_name': '用户',
            'content': '评论',
            'addtime': '2026-09-25',
            'like': {'likenum': 3},
          },
        ],
      };
    };
    final adapter = KugouCatalogAdapter(transport);
    final track = adapter.mapTrack(_trackRow(SourceCode('kg')));
    final lyrics = await adapter.getLyrics(track, scope: _scope());
    final comments = await adapter.getComments(
      track,
      sort: CommentSort.hot,
      scope: _scope(),
    );
    expect(lyrics!.lines.single.text, '歌词');
    expect(comments.items.single.text, '评论');
    expect(comments.total, 1);
  });

  test('Tencent decodes Base64 lyrics and maps hot comments', () async {
    final transport = _Transport();
    transport.respond = (uri) {
      if (uri.host == 'c.y.qq.com' && uri.path.contains('/lyric/fcgi-bin')) {
        return {
          'retcode': 0,
          'code': 0,
          'lyric': base64Encode(utf8.encode('[00:02.00]QQ 歌词')),
          'trans': base64Encode(utf8.encode('[00:02.00]译文')),
        };
      }
      return {
        'code': 0,
        'req': {
          'code': 0,
          'data': {
            'CommentList': {
              'Total': 1,
              'Comments': [
                {
                  'SeqNo': '1',
                  'CmId': '2',
                  'Nick': '用户',
                  'Content': '热门评论',
                  'PubTime': 1727000000,
                  'PraiseNum': 4,
                  'SubComments': [],
                },
              ],
            },
          },
        },
      };
    };
    final adapter = TencentCatalogAdapter(transport);
    final track = adapter.mapTrack(_trackRow(SourceCode('tx')));
    final lyrics = await adapter.getLyrics(track, scope: _scope());
    final comments = await adapter.getComments(
      track,
      sort: CommentSort.hot,
      scope: _scope(),
    );
    expect(lyrics!.translatedLines.single.text, '译文');
    expect(comments.items.single.likes, 4);
    expect(transport.jsonBodies, contains(isNotNull));
  });

  test('Netease maps direct lyrics and newest comments', () async {
    final transport = _Transport();
    transport.respond = (uri) {
      if (uri.path.endsWith('/song/lyric')) {
        return {
          'code': 200,
          'lrc': {'lyric': '[00:03.00]网易歌词'},
          'tlyric': {'lyric': '[00:03.00]翻译'},
        };
      }
      return {
        'code': 200,
        'total': 1,
        'comments': [
          {
            'commentId': 3,
            'content': '网易评论',
            'time': 1727000000000,
            'likedCount': 5,
            'user': {'nickname': '用户'},
            'beReplied': [],
          },
        ],
      };
    };
    final adapter = NeteaseCatalogAdapter(transport);
    final track = adapter.mapTrack(_trackRow(SourceCode('wy')));
    final lyrics = await adapter.getLyrics(track, scope: _scope());
    final comments = await adapter.getComments(
      track,
      sort: CommentSort.newest,
      scope: _scope(),
    );
    expect(lyrics!.lines.single.text, '网易歌词');
    expect(lyrics.translatedLines.single.text, '翻译');
    expect(comments.items.single.userName, '用户');
  });

  test('Migu loads lyric URL and hot comments', () async {
    final transport = _Transport();
    transport.respond = (uri) {
      if (uri.host == 'd.musicapp.migu.cn') return '[00:04.00]咪咕歌词';
      return {
        'code': '000000',
        'data': {
          'cfgHotCount': '1',
          'hotComments': [
            {
              'commentId': '1',
              'commentInfo': '咪咕评论',
              'commentTime': '2026-09-25 12:00',
              'user': {'nickName': '用户'},
              'opNumItem': {'thumbNum': 6},
              'replyComments': [],
            },
          ],
        },
      };
    };
    final adapter = MiguCatalogAdapter(transport);
    final track = adapter.mapTrack(_trackRow(SourceCode('mg')));
    final lyrics = await adapter.getLyrics(track, scope: _scope());
    final comments = await adapter.getComments(
      track,
      sort: CommentSort.hot,
      scope: _scope(),
    );
    expect(lyrics!.lines.single.text, '咪咕歌词');
    expect(comments.items.single.likes, 6);
    expect(comments.total, 1);
  });
}
