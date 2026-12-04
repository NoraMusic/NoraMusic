import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:drift/native.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/data/cloud/cloud_repository.dart';
import 'package:noramusic/data/cloud/cloud_store.dart';
import 'package:noramusic/features/library/application/library_persistence.dart';
import 'package:noramusic/features/player/application/audio_playback_service.dart';
import 'package:noramusic/features/player/application/audio_cache_providers.dart';
import 'package:noramusic/features/player/application/playback_session_store.dart';
import 'package:noramusic/features/player/application/playback_session_backup.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';
import 'package:noramusic/features/player/domain/playback_queue_item.dart';

import 'playback_test_support.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
  final songs = [song('one'), song('two'), song('three')];
  late LibraryPersistence persistence;
  late FakeCloud cloud;
  late FakePlayback audio;
  late ProviderContainer container;

  setUp(() async {
    persistence = LibraryPersistence();
    cloud = FakeCloud();
    await cloud.ready;
    audio = _IdleUntilLoadedPlayback();
    container = ProviderContainer(
      overrides: [
        libraryPersistenceProvider.overrideWithValue(persistence),
        cloudRepositoryProvider.overrideWithValue(cloud),
        audioPlaybackServiceProvider.overrideWithValue(audio),
        audioFileCacheProvider.overrideWithValue(FakeLyricsCache()),
      ],
    );
  });
  tearDown(() async {
    container.dispose();
    persistence.dispose();
    cloud.dispose();
    await cloud.store.close();
  });

  test('restores queue, exact current song and mode while remaining paused by default', () async {
    await persistence.write(
      PlaybackSessionStore.documentId,
      session(songs).toJson(),
    );
    final state = container.read(playerProvider);
    expect(state.queue.map((e) => e.id), songs.map((e) => e.key.toString()));
    expect(state.currentIndex, 1);
    expect(state.catalogTrack!.key, songs[1].key);
    expect(state.mode, PlaybackMode.shuffle);
    await container.read(playerProvider.notifier).initializePlaybackSession();
    expect(audio.played, isEmpty);
    expect(container.read(playerProvider).isPlaying, isFalse);
  });

  test('remembers playback mode even when the queue is empty', () async {
    container.read(playerProvider.notifier).setMode(PlaybackMode.shuffle);
    await persistence.flush();
    final record = container.read(playbackSessionStoreProvider).session!;
    expect(record.mode, PlaybackMode.shuffle);
    expect(record.queue, isEmpty);
  });

  test(
    'remote library updates preserve active playback and the saved session',
    () async {
      await persistence.write(
        PlaybackSessionStore.documentId,
        session(songs).toJson(),
      );
      final player = container.read(playerProvider.notifier);
      await player.initializePlaybackSession();
      player.playQueuedTrack(songs[1].key.toString());
      await Future<void>.delayed(Duration.zero);
      final before = container.read(playerProvider);
      final saved = container.read(playbackSessionStoreProvider).session;
      final changes = <LibraryChange>[];
      final subscription = persistence.changes.stream.listen(changes.add);
      final favorite = song('remote-favorite');
      final document = <String, dynamic>{
        'favorites': [favorite.key.toString()],
        'tracks': [storeLibraryTrack(favorite)],
        'artists': ['远端歌手'],
        'collections': ['远端合集'],
        'playlists': ['远端歌单'],
        'recent': [storeLibraryTrack(favorite)],
      };

      await player.applyRemoteLibrary(document);
      await player.applyRemoteLibrary(document);

      final after = container.read(playerProvider);
      expect(after.favorites, {favorite.key.toString()});
      expect(after.followedArtists, {'远端歌手'});
      expect(after.savedCollections, {'远端合集'});
      expect(after.createdPlaylists, ['远端歌单']);
      expect(after.recentTracks.single.key, favorite.key);
      expect(after.queue, same(before.queue));
      expect(after.currentTrack, same(before.currentTrack));
      expect(after.catalogTracks, same(before.catalogTracks));
      expect(after.mode, before.mode);
      expect(after.isPlaying, isTrue);
      expect(after.progress, before.progress);
      expect(audio.played, hasLength(1));
      expect(container.read(playbackSessionStoreProvider).session, same(saved));
      expect(changes, isEmpty);
      await subscription.cancel();
    },
  );

  for (final mode in PlaybackMode.values) {
    test('startup plays saved song once in ${mode.name} mode', () async {
      await persistence.write(
        PlaybackSessionStore.documentId,
        session(songs, mode: mode).toJson(),
      );
      await persistence.write('playback-settings', {'autoPlayOnStartup': true});
      final player = container.read(playerProvider.notifier);
      await player.initializePlaybackSession();
      await Future<void>.delayed(Duration.zero);
      await player.initializePlaybackSession();
      expect(audio.played.map((e) => e.key), [songs[1].key]);
      expect(container.read(playerProvider).mode, mode);
      expect(container.read(playerProvider).currentIndex, 1);
    });
  }

  test('simultaneous external Play commands load the saved song once', () async {
    await persistence.write(PlaybackSessionStore.documentId, session(songs).toJson());
    await persistence.write('playback-settings', {'autoPlayOnStartup': true});
    final player = container.read(playerProvider.notifier);

    final responses = await Future.wait([
      player.resumeFromExternal(),
      player.resumeFromExternal(canStart: () async => true),
    ]);
    await player.initializePlaybackSession();

    expect(responses, [true, true]);
    expect(audio.played.map((track) => track.key), [songs[1].key]);
    expect(container.read(playerProvider).mode, PlaybackMode.shuffle);
  });

  test('an external request with a lost output leaves the queue paused', () async {
    await persistence.write(PlaybackSessionStore.documentId, session(songs).toJson());
    final player = container.read(playerProvider.notifier);

    expect(await player.resumeFromExternal(canStart: () async => false), isFalse);
    expect(audio.played, isEmpty);
    expect(container.read(playerProvider).catalogTrack?.key, songs[1].key);
    expect(container.read(playerProvider).isPlaying, isFalse);
  });

  test(
    'writes queue changes immediately and survives a fresh database instance',
    () async {
      final database = CloudStore(NativeDatabase.memory());
      final durable = LibraryPersistence(database);
      final c = ProviderContainer(
        overrides: [libraryPersistenceProvider.overrideWithValue(durable)],
      );
      final player = c.read(playerProvider.notifier);
      player.playQueue([
        for (final s in songs) PlaybackQueueItem(track: s),
      ], startTrack: PlaybackQueueItem(track: songs[1]));
      player.setMode(PlaybackMode.singleLoop);
      await durable.flush();
      c.dispose();
      final reloaded = LibraryPersistence(database);
      await reloaded.initialize();
      final restored = PlaybackSessionStore(reloaded);
      expect(restored.session!.currentId, songs[1].key.toString());
      expect(restored.session!.mode, PlaybackMode.singleLoop);
      expect(restored.session!.queue.length, 3);
      restored.dispose();
      reloaded.dispose();
    },
  );

  test(
    'room playback and background checkpoints preserve personal record',
    () async {
      final saved = session(songs);
      await persistence.write(PlaybackSessionStore.documentId, saved.toJson());
      final player = container.read(playerProvider.notifier);
      player.attachRoom('room');
      await player.playCatalogTrack(song('room-song'), roomId: 'room');
      player.savePlaybackSession();
      player.detachRoom('room');
      player.savePlaybackSession();
      final record = container.read(playbackSessionStoreProvider).session!;
      expect(record.queue.map((e) => e.id), saved.queue.map((e) => e.id));
      expect(record.currentId, saved.currentId);
    },
  );

  test('delayed cloud recovery cannot replace user playback', () async {
    await cloud.login();
    final backup = container.read(playbackSessionBackupProvider);
    final id = await backup.deviceId();
    cloud.entities['alice:$id'] = {
      'entityType': PlaybackSessionBackup.entityType,
      'entityId': id,
      'payload': session(songs).toCloudJson(id),
    };
    cloud.gate = Completer<void>();
    final player = container.read(playerProvider.notifier);
    final restoring = player.initializePlaybackSession();
    await Future<void>.delayed(Duration.zero);
    player.playTrack(PlaybackQueueItem(track: song('chosen')));
    cloud.gate!.complete();
    await restoring;
    expect(container.read(playerProvider).currentTrack!.title, '歌曲chosen');
  });

  test(
    'malformed record does not block startup or erase the music library',
    () async {
      await persistence.write(PlaybackSessionStore.documentId, {
        'schemaVersion': 999,
      });
      await persistence.write('player-library', {
        'favorites': ['kw:favorite'],
      });
      expect(container.read(playerProvider).favorites, {'kw:favorite'});
      expect(container.read(playerProvider).queue, isEmpty);
    },
  );
}

class _IdleUntilLoadedPlayback extends FakePlayback {
  @override
  PlaybackState get currentPlaybackState =>
      played.isEmpty ? PlaybackState() : super.currentPlaybackState;
}
