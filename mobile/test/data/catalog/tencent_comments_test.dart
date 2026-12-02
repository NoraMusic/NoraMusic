import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/data/catalog/adapters/shared/catalog_transport.dart';
import 'package:noramusic/data/catalog/adapters/tx/tencent_catalog_adapter.dart';
import 'package:noramusic/domain/models/comments.dart';
import 'package:noramusic/domain/models/provider_payload.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';

const _mid = '001ExampleMid';
const _id = 12345;
final _date = DateTime.utc(2026);

void main() {
  for (final sort in CommentSort.values) {
    test('QQ ${sort.name} comments resolve a saved song MID', () async {
      for (final track in [_track(), _track(payloadId: _mid)]) {
        final transport = _CommentTransport();
        final result = await TencentCatalogAdapter(transport)
            .getComments(track, sort: sort, scope: _scope());

        expect(transport.resources, ['trackDetails', 'comments-${sort.name}']);
        expect(result.trackKey, track.key);
        expect(result.sort, sort);
        expect(result.items.single.text, '好听');
      }
    });
  }

  test('QQ comments reuse an available numeric song ID', () async {
    for (final track in [_track(payloadId: _id), _track(remoteId: '$_id')]) {
      final transport = _CommentTransport();
      final result = await TencentCatalogAdapter(transport)
          .getComments(track, sort: CommentSort.hot, scope: _scope());

      expect(transport.resources, ['comments-hot']);
      expect(result.items.single.text, '好听');
    }
  });
}

Track _track({String remoteId = _mid, Object? payloadId}) {
  final key = SongKey(sourceCode: SourceCode('tx'), remoteSongId: remoteId);
  return Track(
    key: key,
    title: '测试歌曲',
    artists: const [ArtistRef(name: '歌手')],
    sourceLabel: 'QQ',
    providerPayload: payloadId == null
        ? null
        : ProviderPayload(
            key: key,
            fetchedAt: _date,
            completeness: PayloadCompleteness.partial,
            musicInfo: {
              'source': 'tx',
              'songmid': remoteId,
              'name': '测试歌曲',
              'singer': '歌手',
              'meta': {'songId': payloadId},
            },
          ),
    createdAt: _date,
    updatedAt: _date,
  );
}

RequestScope _scope() => RequestScope(
  requestId: 'qq-comments-test',
  generation: 0,
  deadline: DateTime.now().toUtc().add(const Duration(seconds: 12)),
  cancellation: CancellationSignal(),
);

class _CommentTransport implements CatalogTransport {
  final resources = <String>[];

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
    resources.add(resource);
    final Map<String, Object?> response;
    switch (resource) {
      case 'trackDetails':
        expect(uri.queryParameters['songmid'], _mid);
        response = const {
          'code': 0,
          'data': [
            {
              'id': _id,
              'mid': _mid,
              'title': '测试歌曲',
              'singer': [
                {'name': '歌手'},
              ],
              'album': <String, dynamic>{},
            },
          ],
        };
      case 'comments-hot':
        final request = jsonBody!['req'] as Map;
        expect(request['param']['BizId'], '$_id');
        response = const {
          'code': 0,
          'req': {
            'code': 0,
            'data': {
              'CommentList': {
                'Total': 1,
                'Comments': [
                  {'SeqNo': '1', 'CmId': '2', 'Content': '好听'},
                ],
              },
            },
          },
        };
      case 'comments-newest':
        expect(form!['topid'], '$_id');
        response = const {
          'code': 0,
          'comment': {
            'commenttotal': 1,
            'commentlist': [
              {'commentid': '1', 'rootcommentcontent': '好听'},
            ],
          },
        };
      default:
        fail('Unexpected catalog resource $resource');
    }
    validate(response);
    return CatalogDocument(response, _date, false);
  }
}
