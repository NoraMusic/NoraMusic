import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/data/cloud/sync_entities.dart';

Map<String, dynamic> track(String id) => {
  'schemaVersion': 1,
  'key': 'wy:$id',
  'title': '歌曲$id',
  'artistNames': const ['歌手'],
};

void main() {
  test('projects player data into independently mergeable entities', () {
    final entities = projectSyncEntities('player-library', {
      'favorites': ['wy:1'],
      'tracks': [track('1')],
      'artists': ['歌手'],
      'collections': const [],
      'playlists': const [],
      'recent': [track('1')],
    });

    expect(entities.keys, containsAll(<String>{'favorite/wy:1', 'recent/wy:1'}));
    expect(entities['favorite/wy:1']!.payload['track'], isA<Map>());
  });

  test('remote tombstones remove a favorite while retaining other local fields', () {
    final local = {
      'favorites': ['wy:1'],
      'tracks': [track('1')],
      'artists': ['歌手'],
      'collections': const [],
      'playlists': const [],
      'recent': const [],
    };
    final merged = syncedPlayerDocument([
      const SyncEntity('favorite', 'wy:1', {'deleted': true}),
      const SyncEntity('player.artists', 'artist', {'value': '歌手'}),
    ], local);

    expect(merged['favorites'], isEmpty);
    expect(merged['artists'], ['歌手']);
  });

  test('projects listening history with a device-scoped entity id', () {
    final first = projectSyncEntities(
      'listening-history',
      {
        'entries': [
          {
            'track': track('1'),
            'day': '2026-10-13',
            'milliseconds': 120000,
            'plays': 2,
            'lastPlayed': '2026-10-13T08:00:00.000Z',
          },
        ],
      },
      deviceId: 'device-a',
    );
    final second = projectSyncEntities(
      'listening-history',
      {
        'entries': [
          {
            'track': track('1'),
            'day': '2026-10-13',
            'milliseconds': 120000,
            'plays': 2,
            'lastPlayed': '2026-10-13T08:00:00.000Z',
          },
        ],
      },
      deviceId: 'device-b',
    );

    expect(first, hasLength(1));
    expect(first.values.single.type, 'listening');
    expect(first.values.single.payload['deviceId'], 'device-a');
    expect(first.keys.single, isNot(second.keys.single));
  });

  test('requires a device id for listening history projection', () {
    expect(
      () => projectSyncEntities('listening-history', {
        'entries': [
          {
            'track': track('1'),
            'day': '2026-10-13',
            'milliseconds': 1000,
            'plays': 1,
            'lastPlayed': '2026-10-13T08:00:00.000Z',
          },
        ],
      }),
      throwsFormatException,
    );
  });
}
