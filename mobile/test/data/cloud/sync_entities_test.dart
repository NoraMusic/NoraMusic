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
}
