import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/data/catalog/adapters/kw/kw_catalog_mapper.dart';
import 'package:noramusic/data/catalog/adapters/kw/kw_catalog_transport.dart';
import 'package:noramusic/data/catalog/adapters/kw/kw_json.dart';
import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/models/comments.dart';
import 'package:noramusic/domain/models/track.dart';

Map<String, dynamic> song({String id = '123'}) => {
  'MUSICRID': 'MUSIC_$id',
  'SONGNAME': 'Test &amp; Sound',
  'ARTIST': 'Test Artist',
  'ALBUM': 'Test Album',
  'ALBUMID': '456',
  'DURATION': '210',
  'N_MINFO': 'bitrate:128,format:mp3;bitrate:2000,format:flac',
  'web_albumpic_short': 'synthetic.jpg',
};

KwCatalogResponse response(Map<String, dynamic> body) =>
    KwCatalogResponse(statusCode: 200, body: body);

void main() {
  final mapper = KwCatalogJsonMapper();
  final schemaError = throwsA(
    isA<CatalogException>().having(
      (e) => e.error.code,
      'code',
      ErrorCodes.catalogSchemaChanged,
    ),
  );

  test('single quoted strings preserve punctuation and escaped characters', () {
    expect(
      decodeKwObject(
        r'''{'title':'It\'s "music"','path':'a\\b','x':'\u4e2d'}''',
      ),
      {'title': 'It\'s "music"', 'path': r'a\b', 'x': '中'},
    );
    expect(decodeKwObject('{"title":"It\'s music"}')['title'], "It's music");
    for (final invalid in [
      '<html>blocked</html>',
      "{'a':1}; run()",
      "{'a':'x}",
      '[]',
      "{'a':undefined}",
      "{'a':'bad\\q'}",
    ]) {
      expect(() => decodeKwObject(invalid), throwsFormatException);
    }
  });

  test('entity decoding is bounded and never evaluates markup', () {
    expect(kwText('&quot;x&quot; &amp; &#20013; &#x6587;'), '"x" & 中 文');
    expect(kwText('&#xD800; &#99999999;'), '\uFFFD \uFFFD');
    expect(kwText({'name': 'bad'}), '');
  });

  test('search maps identity, seconds, metadata and safe quality hints', () {
    final page = mapper.mapSearch(
      response({
        'TOTAL': '1',
        'SHOW': '1',
        'abslist': [song()],
      }),
    );
    final track = page.items.single;
    expect(track.key.remoteSongId, '123');
    expect(track.title, 'Test & Sound');
    expect(track.duration, const Duration(seconds: 210));
    expect(track.album!.remoteId, '456');
    expect(track.qualityHints, [AudioQuality.standard, AudioQuality.lossless]);
    expect(track.coverUrl!.scheme, 'https');
    expect(track.providerPayload, isNotNull);
    expect(page.providerRawCount, 1);
    expect(page.total, 1);
  });

  test('playlist search maps routable IDs, covers and totals', () {
    final page = mapper.mapPlaylistSearch(
      response({
        'TOTAL': '2',
        'SHOW': '2',
        'abslist': [
          {
            'playlistid': '3722650674',
            'name': '民谣',
            'pic': 'http://img1.kuwo.cn/cover.jpg',
            'intro': '民谣合集',
          },
          {'playlistid': '3722650675', 'name': '民谣精选'},
        ],
      }),
    );
    expect(page.items.first.id, 'digest-8__3722650674');
    expect(page.items.first.coverUrl!.scheme, 'http');
    expect(page.items.first.description, '民谣合集');
    expect(page.total, 2);
    expect(page.providerRawCount, 2);
  });

  test('playlist search distinguishes empty results from malformed data', () {
    expect(mapper.mapPlaylistSearch(response({'TOTAL': '0'})).items, isEmpty);
    expect(
      () => mapper.mapPlaylistSearch(response({'TOTAL': '1', 'SHOW': '1'})),
      schemaError,
    );
  });

  test('partial corruption warns, duplicates retain raw pagination count', () {
    final page = mapper.mapSearch(
      response({
        'TOTAL': '3',
        'SHOW': '3',
        'abslist': [
          song(),
          song(),
          {'name': 'broken'},
        ],
      }),
    );
    expect(page.items, hasLength(1));
    expect(page.providerRawCount, 3);
    expect(page.warnings, hasLength(1));
    expect(
      () => mapper.mapSearch(
        response({
          'TOTAL': '1',
          'SHOW': '1',
          'abslist': [{}],
        }),
      ),
      schemaError,
    );
  });

  test('only a real zero total is an empty success', () {
    expect(mapper.mapSearch(response({'TOTAL': '0'})).items, isEmpty);
    for (final body in [
      <String, dynamic>{},
      {'TOTAL': '-1'},
      {'TOTAL': '10', 'SHOW': '0', 'abslist': []},
      {'TOTAL': '10', 'SHOW': '1'},
    ]) {
      expect(() => mapper.mapSearch(response(body)), schemaError);
    }
  });

  test('recommendations and playlists preserve remote IDs', () {
    final page = mapper.mapRecommendedPlaylists(
      response({
        'code': 200,
        'data': {
          'total': 1,
          'data': [
            {'id': '777', 'digest': '8', 'name': 'Test list'},
          ],
        },
      }),
    );
    expect(page.items.single.id, 'digest-8__777');
    final body = response({
      'result': 'ok',
      'id': '777',
      'title': 'Test list',
      'info': 'Line one<br>Line two<BR />Line three',
      'total': '1',
      'musiclist': [song()],
    });
    expect(mapper.mapPlaylist(body).id, 'digest-8__777');
    expect(
      mapper.mapPlaylist(body).description,
      'Line one\nLine two\nLine three',
    );
    expect(mapper.mapPlaylistTracks(body).items.single.key.remoteSongId, '123');
  });

  test('invalid duration or cover does not invent a replacement', () {
    final row = song()
      ..['DURATION'] = 'NaN'
      ..remove('web_albumpic_short')
      ..['albumpic'] = 'file:///private/image';
    final track = mapper
        .mapSearch(
          response({
            'TOTAL': '1',
            'SHOW': '1',
            'abslist': [row],
          }),
        )
        .items
        .single;
    expect(track.duration, isNull);
    expect(track.coverUrl, isNull);
  });

  test('empty primary artwork does not hide a valid short album cover', () {
    final row = song()..['albumpic'] = '';
    final track = mapper
        .mapSearch(
          response({
            'TOTAL': '1',
            'SHOW': '1',
            'abslist': [row],
          }),
        )
        .items
        .single;
    expect(
      track.coverUrl.toString(),
      'https://img1.kuwo.cn/star/albumcover/synthetic.jpg',
    );
  });

  test('details access restrictions remain explicit failures', () {
    expect(
      () => mapper.mapTrack(response({'success': false, 'message': 'denied'})),
      throwsA(
        isA<CatalogException>().having(
          (e) => e.error.code,
          'code',
          ErrorCodes.accessRestricted,
        ),
      ),
    );
  });

  test('timed lyrics preserve real text, repeated tags and milliseconds', () {
    final lines = mapper.mapLyrics(
      response({
        'lrc':
            '[ti:Synthetic]\n[offset:-100]\n'
            '[00:12.25]<1,2>Later &amp; line\n'
            '[00:01.000][00:03.5]Repeated line\n',
      }),
    );
    expect(lines.map((line) => line.start.inMilliseconds), [900, 3400, 12150]);
    expect(lines.map((line) => line.text), [
      'Repeated line',
      'Repeated line',
      'Later & line',
    ]);
    expect(mapper.mapLyrics(response({'lrc': ''})), isEmpty);
    expect(
      () => mapper.mapLyrics(response({'lrc': '<html>blocked</html>'})),
      schemaError,
    );
  });

  test('hot comments are selected even with a present empty normal array', () {
    final body = response({
      'code': '200',
      'comments': [],
      'comments_counts': 300,
      'hot_comments_counts': 1,
      'hot_comments': [
        {
          'id': 'synthetic-hot',
          'msg': 'Hot test comment',
          'u_name': 'Test user',
          'like_num': '12',
          'time': '1700000000',
          'child_comments': [
            {'id': 'reply', 'msg': 'Reply text', 'u_name': 'Reply user'},
          ],
        },
      ],
    });
    final hot = mapper.mapComments(body, sort: CommentSort.hot);
    expect(hot.items.single.text, 'Hot test comment');
    expect(hot.items.single.likes, 12);
    expect(hot.items.single.replies.single.text, 'Reply text');
    expect(hot.total, 300);
    expect(mapper.mapComments(body, sort: CommentSort.newest).items, isEmpty);
  });

  test('newest comments do not silently substitute hot data', () {
    final body = response({
      'code': 200,
      'comments': [
        {'id': 'new', 'msg': 'Newest test comment', 'u_name': 'New user'},
      ],
      'hot_comments': [],
      'comments_counts': '3',
    });
    expect(
      mapper.mapComments(body, sort: CommentSort.newest).items.single.id,
      'new',
    );
    expect(mapper.mapComments(body, sort: CommentSort.hot).items, isEmpty);
    expect(() => mapper.mapComments(response({'code': '200'})), schemaError);
    expect(
      () => mapper.mapComments(
        response({
          'code': 200,
          'hot_comments': [{}],
        }),
      ),
      schemaError,
    );
  });
}
