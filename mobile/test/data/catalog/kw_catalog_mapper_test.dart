import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/data/catalog/adapters/kw/kw_catalog_mapper.dart';
import 'package:noramusic/data/catalog/adapters/kw/kw_catalog_transport.dart';
import 'package:noramusic/data/catalog/adapters/kw/kw_json.dart';
import 'package:noramusic/domain/models/app_error.dart';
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
}
