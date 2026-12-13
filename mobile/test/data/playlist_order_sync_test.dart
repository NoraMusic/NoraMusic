import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/data/cloud/sync_entities.dart';
import 'package:noramusic/features/library/application/library_persistence.dart';
import 'package:noramusic/features/library/presentation/library_page.dart';

void main() {
  test('newest created playlist appears first and reorder emits only playlist-order diff', () async {
    final persistence = LibraryPersistence();
    final container = ProviderContainer(
      overrides: [
        libraryPersistenceProvider.overrideWithValue(persistence),
      ],
    );
    addTearDown(container.dispose);

    final notifier = container.read(libraryProvider.notifier);
    expect(notifier.createPlaylist('旧歌单'), isTrue);
    expect(notifier.createPlaylist('中歌单'), isTrue);
    expect(notifier.createPlaylist('新歌单'), isTrue);
    await persistence.flush();

    expect(
      notifier.playlists.map((p) => p.title).toList(),
      ['新歌单', '中歌单', '旧歌单'],
    );

    final beforeDoc = persistence.read(LibraryPersistence.id)!;
    final beforeEntities = projectSyncEntities('state', beforeDoc);

    // Drag index 2 ('旧歌单') to index 0
    notifier.reorderPlaylists(2, 0);
    await persistence.flush();

    expect(
      notifier.playlists.map((p) => p.title).toList(),
      ['旧歌单', '新歌单', '中歌单'],
    );

    final afterDoc = persistence.read(LibraryPersistence.id)!;
    final afterEntities = projectSyncEntities('state', afterDoc);

    final changedKeys = <String>[
      for (final key in {...beforeEntities.keys, ...afterEntities.keys})
        if (!sameSyncPayload(beforeEntities[key]?.payload, afterEntities[key]?.payload))
          key,
    ];
    // Only the single playlist-order/default entity changed; individual playlists untouched!
    expect(changedKeys, ['playlist-order/default']);
    expect(
      afterEntities['playlist-order/default']?.payload['ids'],
      notifier.playlists.map((p) => p.id).toList(),
    );

    // Pin '中歌单' to top
    final targetId = notifier.playlists.last.id;
    notifier.pinPlaylistToTop(targetId);
    await persistence.flush();
    expect(
      notifier.playlists.map((p) => p.title).toList(),
      ['中歌单', '旧歌单', '新歌单'],
    );
  });

  test('applyRemoteDocument applies newer remote playlist-order and prepends newly synced playlists', () async {
    final persistence = LibraryPersistence();
    final container = ProviderContainer(
      overrides: [
        libraryPersistenceProvider.overrideWithValue(persistence),
      ],
    );
    addTearDown(container.dispose);

    final notifier = container.read(libraryProvider.notifier);
    await notifier.applyRemoteDocument({
      'version': 1,
      'playlists': [
        {'id': 'pl-a', 'title': 'A', 'origins': ['local'], 'tracks': [], 'createdAtMs': 1000},
        {'id': 'pl-b', 'title': 'B', 'origins': ['local'], 'tracks': [], 'createdAtMs': 2000},
        {'id': 'pl-c', 'title': 'C', 'origins': ['local'], 'tracks': [], 'createdAtMs': 3000},
      ],
      'playlistOrder': {
        'ids': ['pl-a', 'pl-b'],
        'updatedAtMs': 2500,
      },
    });

    // pl-c is newly synced and not in remoteOrder yet -> prepended first; followed by pl-a, pl-b
    expect(
      notifier.playlists.map((p) => p.id).toList(),
      ['pl-c', 'pl-a', 'pl-b'],
    );
  });
}
