import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/routing/route_ids.dart';
import 'package:noramusic/routing/share_deep_link.dart';

void main() {
  test('catalog identities retain the source and encoded remote ID', () {
    final path = RouteIds.trackInfo('kw', 'track/with:space here');
    expect(path, '/song/kw%3Atrack%252Fwith%253Aspace%2520here/info');
    expect(RouteIds.validCatalogId('kw:track%2Fwith%3Aspace%20here'), isTrue);
    expect(RouteIds.validCatalogId('kw:track%'), isFalse);
    expect(RouteIds.validCatalogId('artist name'), isFalse);
    expect(RouteIds.validCatalogId('KW:42'), isFalse);
    expect(RouteIds.validCatalogId('kw:'), isFalse);
  });

  test('playlist and server identities do not accept display names', () {
    expect(
      RouteIds.validPlaylistId('68b5d0f0-7d97-48d8-a825-6262e2580c98'),
      isTrue,
    );
    expect(RouteIds.validPlaylistId('kw:playlist-42'), isTrue);
    expect(RouteIds.validPlaylistId('Morning Mix'), isFalse);
    expect(RouteIds.validServerId('room-42'), isTrue);
    expect(RouteIds.validServerId('../room'), isFalse);
    expect(() => RouteIds.room('../room'), throwsArgumentError);
    expect(
      RouteIds.search('A & B', sourceCode: 'kw'),
      '/search?q=A+%26+B&source=kw',
    );
  });

  test(
    'share link parser retains the server base path and rejects bad links',
    () {
      final target = ShareDeepLink.parse(
        Uri.parse('https://music.example/noramusic/share/share-42'),
        expectedServerBase: Uri.parse('https://music.example/noramusic/'),
      );
      expect(target, isNotNull);
      expect(target!.serverBase.toString(), 'https://music.example/noramusic');
      expect(target.shareId, 'share-42');

      expect(
        ShareDeepLink.parse(
          Uri.parse('http://music.example/noramusic/share/share-42'),
        ),
        isNull,
      );
      expect(
        ShareDeepLink.parse(
          Uri.parse('https://other.example/noramusic/share/share-42'),
          expectedServerBase: Uri.parse('https://music.example/noramusic/'),
        ),
        isNull,
      );
      expect(
        ShareDeepLink.parse(
          Uri.parse('https://music.example/other/share/share-42'),
          expectedServerBase: Uri.parse('https://music.example/noramusic/'),
        ),
        isNull,
      );
      expect(
        ShareDeepLink.parse(
          Uri.parse('https://music.example/noramusic/share/bad%2Fid'),
        ),
        isNull,
      );
    },
  );
}
