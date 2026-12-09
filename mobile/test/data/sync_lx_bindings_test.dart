import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/data/cloud/sync_entities.dart';
import 'package:noramusic/features/library/application/library_persistence.dart';

void main() {
  const hash = '0123456789ABCDEF0123456789ABCDEF';
  const highHash = 'ABCDEF0123456789ABCDEF0123456789';
  const key = 'kg:$hash';
  final track = {
    'schemaVersion': 1,
    'key': key,
    'title': 'Sync fixture',
    'artistNames': ['Fixture artist'],
    'providerPayload': {
      'musicInfo': {
        'source': 'kg',
        'songmid': hash,
        'hash': hash,
        'playableUrl': 'https://media.example.org/private',
        'meta': {
          'albumId': 123,
          'qualitys': [
            {'type': '320k', 'hash': highHash, 'token': 'private'},
          ],
        },
      },
    },
  };

  test('syncs public LX fields for favorites and playlists', () {
    final favorites = projectSyncEntities('player-library', {
      'favorites': [key],
      'tracks': [track],
    });
    final playlists = projectSyncEntities('state', {
      'playlists': [
        {
          'id': 'fixture-list',
          'title': 'Fixture playlist',
          'origins': ['local'],
          'tracks': [track],
        },
      ],
    });
    final expected = {
      'lxBindings': {
        key: {
          'songmid': hash,
          'hash': hash,
          'albumId': 123,
          'qualityHashes': {'320k': highHash},
        },
      },
    };
    expect(favorites['favorite-lx/$key']?.payload, expected);
    expect(playlists['library-playlist-lx/fixture-list']?.payload, expected);
    final snapshot = favorites['favorite/$key']!.payload['track'] as Map;
    expect(snapshot, isNot(contains('providerPayload')));
    expect(snapshot, isNot(contains('lxBindings')));
    final restored = syncedPlayerDocument(withSyncLxBindings(favorites), {});
    final saved = restoreLibraryTrack((restored['tracks'] as List).single);
    expect(saved.providerPayload?.musicInfo['hash'], hash);
  });
}
