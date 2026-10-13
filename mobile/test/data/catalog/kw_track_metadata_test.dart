import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/data/catalog/adapters/kw/kw_catalog_adapter.dart';
import 'package:noramusic/data/catalog/adapters/kw/kw_catalog_mapper.dart';
import 'package:noramusic/data/catalog/adapters/kw/kw_catalog_transport.dart';
import 'package:noramusic/data/catalog/adapters/kw/kw_json.dart';
import 'package:noramusic/data/together/room_protocol.dart';
import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/song_key.dart';

class TrackTransport implements KwCatalogTransport {
  TrackTransport(this.body);
  final Map<String, dynamic> body;
  KwCatalogRequest? request;

  @override
  Future<KwCatalogResponse> send(
    KwCatalogRequest request, {
    required RequestScope scope,
  }) async {
    this.request = request;
    return KwCatalogResponse(statusCode: 200, body: body);
  }
}

RequestScope scope() => RequestScope(
  requestId: 'kw-duration-test',
  generation: 0,
  cancellation: CancellationSignal(),
  deadline: DateTime.now().toUtc().add(const Duration(seconds: 15)),
);

void main() {
  final mapper = KwCatalogJsonMapper();

  test('chart song_duration wins over the changing chart duration', () {
    for (final metric in ['3', '6', '34', '37']) {
      final tracks = mapper
          .mapPlaylistTracks(
            KwCatalogResponse(
              statusCode: 200,
              body: {
                'result': 'ok',
                'total': '2',
                'musiclist': [
                  {
                    'id': '638810254',
                    'name': '她',
                    'artist': '刘宇宁',
                    'duration': metric,
                    'song_duration': '221',
                  },
                  {
                    'id': '654042277',
                    'name': '照亮 (Live版)',
                    'artist': '刘宇宁',
                    'duration': metric,
                    'song_duration': '233',
                  },
                ],
              },
            ),
          )
          .items;
      expect(tracks[0].duration, const Duration(seconds: 221));
      expect(tracks[1].duration, const Duration(seconds: 233));
      expect(RoomTrack.fromTrack(tracks[0]).toJson()['durationMs'], 221000);
    }
  });

  test('ordinary playlist duration remains supported', () {
    final track = mapper
        .mapPlaylistTracks(
          const KwCatalogResponse(
            statusCode: 200,
            body: {
              'result': 'ok',
              'total': '1',
              'musiclist': [
                {
                  'id': '4125660',
                  'name': '金玉良缘',
                  'artist': '李琦',
                  'duration': '220',
                },
              ],
            },
          ),
        )
        .items
        .single;
    expect(track.duration, const Duration(seconds: 220));
  });

  test(
    'details query uses the stable ID and decodes the public response',
    () async {
      final transport = TrackTransport(
        decodeKwObject(
          "{'abslist':[{'MUSICRID':'MUSIC_638810254','SONGNAME':'她',"
          "'ARTIST':'刘宇宁','DURATION':'221'}],'pn':'0','rn':'1','total':'1'}",
        ),
      );
      final adapter = KwCatalogAdapter(transport: transport, mapper: mapper);
      final key = SongKey(sourceCode: SourceCode.kw, remoteSongId: '638810254');
      final track = await adapter.getTrack(key, scope: scope());
      expect(transport.request!.endpoint, KwCatalogEndpoint.trackDetails);
      expect(transport.request!.queryParameters['rid'], 'MUSIC_638810254');
      expect(transport.request!.queryParameters['ft'], 'music');
      expect(track.key, key);
      expect(track.duration, const Duration(seconds: 221));
    },
  );

  test('details reject empty, ambiguous and wrong-ID results', () async {
    const row = {
      'MUSICRID': 'MUSIC_4125660',
      'SONGNAME': '金玉良缘',
      'ARTIST': '李琦',
    };
    for (final rows in <List<Map<String, String>>>[
      [],
      [row, row],
      [row],
    ]) {
      final adapter = KwCatalogAdapter(
        transport: TrackTransport({'abslist': rows}),
        mapper: mapper,
      );
      await expectLater(
        adapter.getTrack(
          SongKey(sourceCode: SourceCode.kw, remoteSongId: '638810254'),
          scope: scope(),
        ),
        throwsA(isA<CatalogException>()),
      );
    }
  });
}
