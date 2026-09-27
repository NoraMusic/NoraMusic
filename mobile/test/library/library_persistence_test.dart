import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/data/cloud/cloud_store.dart';
import 'package:noramusic/domain/models/shared_track_snapshot.dart';
import 'package:noramusic/domain/models/provider_payload.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/features/library/application/library_persistence.dart';
import 'package:noramusic/features/library/presentation/library_page.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';

import '../support/catalog_test_doubles.dart';

class FailingStore extends CloudStore {
  FailingStore() : super(NativeDatabase.memory());
  bool fail = true;
  @override
  Future<void> put(String bucket, String id, Map<String, dynamic> value) async {
    if (fail) throw StateError('Disk write failed');
    await super.put(bucket, id, value);
  }
}

void main() {
  test('local metadata survives while shared snapshots stay public', () {
    final old = SharedTrackSnapshot.fromTrack(fakeTrack()).toJson();
    final track = restoreLibraryTrack(old);
    expect(track.providerPayload!.musicInfo['meta']['songId'], '100001');
    expect(track.providerPayload!.completeness, PayloadCompleteness.partial);
    final restored = restoreLibraryTrack(storeLibraryTrack(track));
    expect(
      restored.providerPayload!.musicInfo,
      track.providerPayload!.musicInfo,
    );
    expect(
      SharedTrackSnapshot.fromTrack(restored)
          .toJson()
          .containsKey('providerPayload'),
      isFalse,
    );
    final other = restoreLibraryTrack(
      SharedTrackSnapshot.fromTrack(fakeTrack(source: SourceCode('tx'))).toJson(),
    );
    expect(other.providerPayload, isNull);
  });

  test('unsafe persisted payload remains rejected', () {
    final json = storeLibraryTrack(
      restoreLibraryTrack(SharedTrackSnapshot.fromTrack(fakeTrack()).toJson()),
    );
    (json['providerPayload'] as Map)['musicInfo'] = {
      'source': 'kw',
      'songmid': '100001',
      'name': 'Test',
      'singer': 'Artist',
      'meta': {},
      'token': 'synthetic',
    };
    expect(() => restoreLibraryTrack(json), throwsFormatException);
  });

  test(
    'playlist edits, library collections and downloads survive database reopen',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'nora-library-test',
      );
      final file = File('${directory.path}/library.sqlite');
      final track = fakeTrack();
      final snapshot = SharedTrackSnapshot.fromTrack(track).toJson();
      var persistence = LibraryPersistence(CloudStore(NativeDatabase(file)));
      await persistence.initialize();
      var container = ProviderContainer(
        overrides: [libraryPersistenceProvider.overrideWithValue(persistence)],
      );
      var library = container.read(libraryProvider.notifier);
      library.createPlaylist('Persisted playlist');
      final playlistId = library.playlists.single.id;
      library.addTrack(playlistId, track);
      expect(library.addTrack(playlistId, track), isFalse);
      container.read(playerProvider.notifier)
        ..toggleFollow('Artist')
        ..toggleCollection('collection');
      // Seed a successfully played track and an in-flight download at process exit.
      await persistence.write('player-library', {
        ...persistence.read('player-library')!,
        'favorites': ['${track.key}'],
        'tracks': [snapshot],
        'recent': [snapshot],
      });
      persistence.save(
        LibraryDocument(
          playlists: persistence.load().playlists,
          downloads: [
            StoredDownload(
              id: 'in-flight',
              track: track,
              status: 'resolving',
              message: 'Resolving',
            ),
            StoredDownload(
              id: 'done',
              track: track,
              status: 'completed',
              message: 'Done',
              path: 'track.mp3',
            ),
          ],
        ),
      );
      await persistence.flush();
      container.dispose();
      await persistence.store!.close();
      persistence.dispose();

      persistence = LibraryPersistence(CloudStore(NativeDatabase(file)));
      await persistence.initialize();
      container = ProviderContainer(
        overrides: [libraryPersistenceProvider.overrideWithValue(persistence)],
      );
      library = container.read(libraryProvider.notifier);
      expect(library.playlists.single.tracks.single.key, track.key);
      expect(
        library
            .playlists
            .single
            .tracks
            .single
            .providerPayload!
            .musicInfo['songmid'],
        track.key.remoteSongId,
      );
      expect(library.downloads.first.status, DownloadTaskStatus.failed);
      expect(library.downloads.first.message, contains('已中断'));
      expect(library.downloads.last.path, 'track.mp3');
      final player = container.read(playerProvider);
      expect(player.favorites, {'${track.key}'});
      expect(player.favoriteCatalogTracks['${track.key}']!.title, track.title);
      expect(player.followedArtists, {'Artist'});
      expect(player.savedCollections, {'collection'});
      expect(player.recentTracks.single.key, track.key);
      expect(player.queue, isEmpty);
      library.removePlaylist(playlistId);
      container.read(playerProvider.notifier).toggleFollow('Artist');
      await persistence.flush();
      container.dispose();
      await persistence.store!.close();
      persistence.dispose();

      final last = LibraryPersistence(CloudStore(NativeDatabase(file)));
      await last.initialize();
      expect(last.load().playlists, isEmpty);
      expect(last.read('player-library')!['artists'], isEmpty);
      await last.store!.close();
      last.dispose();
      await directory.delete(recursive: true);
    },
  );

  test(
    'failed writes are visible and retry saves the latest snapshot',
    () async {
      final store = FailingStore();
      final persistence = LibraryPersistence(store);
      await persistence.initialize();
      await expectLater(persistence.write('value', {'n': 1}), throwsStateError);
      await expectLater(persistence.write('value', {'n': 2}), throwsStateError);
      expect(persistence.error.value, isNotNull);
      store.fail = false;
      await persistence.retry();
      expect(persistence.error.value, isNull);
      expect((await store.get(LibraryPersistence.bucket, 'value'))!['value'], {
        'n': 2,
      });
      persistence.dispose();
    },
  );

  test(
    'malformed library fails hydration instead of being silently emptied',
    () async {
      final store = CloudStore(NativeDatabase.memory());
      await store.put(LibraryPersistence.bucket, LibraryPersistence.id, {
        'key': LibraryPersistence.id,
        'value': {
          'version': 1,
          'playlists': [42],
        },
      });
      final persistence = LibraryPersistence(store);
      await expectLater(persistence.initialize(), throwsA(isA<TypeError>()));
      persistence.dispose();
    },
  );
}
