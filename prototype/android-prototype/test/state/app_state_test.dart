import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/data/mock_data.dart';
import 'package:noramusic/data/models.dart';
import 'package:noramusic/data/real_data.dart';
import 'package:noramusic/state/app_state.dart';

void main() {
  late AppState state;
  setUp(() => state = AppState());
  tearDown(() => state.dispose());

  group('Playback context', () {
    test('play all replaces the queue and advances inside its source', () {
      final pl = REAL_PLAYLISTS.first;
      final songs = resolveSongs(pl.songIds);
      state.playSong(SONGS.first);
      state.playQueue(songs, contextId: pl.id, contextTitle: pl.name);
      expect(state.queue, songs.map((s) => s.id).toList());
      expect(state.playbackContext.id, pl.id);
      expect(state.playbackContext.title, pl.name);
      state.next();
      expect(state.currentSong, songs[1]);
      expect(state.queueIndex, 1);
    });

    test('selected row and queue selection retain the context', () {
      state.playQueue(SONGS.take(4), startIndex: 2, contextId: 'test');
      expect(state.currentSong, SONGS[2]);
      state.playQueuedSong(SONGS[1].id);
      state.next();
      expect(state.currentSong, SONGS[2]);
      expect(state.playbackContext.id, 'test');
      expect(state.queue.length, 4);
      expect(() => state.queue.clear(), throwsUnsupportedError);
    });

    test('empty context is a no-op, standalone selection replaces it', () {
      state.playQueue(SONGS.take(3));
      state.playQueue([]);
      expect(state.queue.length, 3);
      state.playSong(REAL_SONGS.first);
      expect(state.queue, [REAL_SONGS.first.id]);
      expect(state.currentSong, REAL_SONGS.first);
    });

    testWidgets('sequential auto-advances then stops at the end', (
      tester,
    ) async {
      state.playQueue(SONGS.take(2));
      state.seekTo(1);
      await tester.pump(const Duration(seconds: 1));
      expect(state.currentSong, SONGS[1]);
      expect(state.playing, isTrue);
      state.seekTo(1);
      await tester.pump(const Duration(seconds: 1));
      expect(state.currentSong, SONGS[1]);
      expect(state.progress, SONGS[1].duration);
      expect(state.playing, isFalse);
      state.togglePlay();
      expect(state.progress, 0);
      state.togglePlay();
    });

    testWidgets(
      'repeat one repeats automatically but manual next changes track',
      (tester) async {
        state.setPlaybackMode(PlaybackMode.repeatOne);
        state.playQueue(SONGS.take(2));
        state.seekTo(1);
        await tester.pump(const Duration(seconds: 1));
        expect(state.currentSong, SONGS[0]);
        expect(state.progress, 0);
        state.next();
        expect(state.currentSong, SONGS[1]);
        state.prev();
        expect(state.currentSong, SONGS[0]);
        state.togglePlay();
      },
    );

    testWidgets('repeat all wraps after the last track', (tester) async {
      state.setPlaybackMode(PlaybackMode.repeatAll);
      state.playQueue(SONGS.take(2), startIndex: 1);
      state.seekTo(1);
      await tester.pump(const Duration(seconds: 1));
      expect(state.currentSong, SONGS.first);
      expect(state.playing, isTrue);
      state.prev();
      expect(state.currentSong, SONGS[1]);
      state.togglePlay();
    });

    testWidgets('shuffle never immediately repeats when alternatives exist', (
      tester,
    ) async {
      state.setPlaybackMode(PlaybackMode.shuffle);
      state.playQueue(SONGS.take(3));
      for (var i = 0; i < 20; i++) {
        final before = state.currentSong;
        state.seekTo(1);
        await tester.pump(const Duration(seconds: 1));
        expect(state.currentSong, isNot(before));
        expect(state.queue, contains(state.currentSong!.id));
      }
      state.togglePlay();
    });

    test('sequential previous at the first track does not stop playback', () {
      state.playQueue(SONGS.take(2));
      state.seekTo(.5);
      state.prev();
      expect(state.currentSong, SONGS.first);
      expect(state.playing, isTrue);
      expect(state.progress, SONGS.first.duration / 2);
    });

    test('removing tracks maintains current index and empty queue stops', () {
      state.playQueue(SONGS.take(3), startIndex: 1);
      state.removeFromQueue(SONGS.first.id);
      expect(state.queueIndex, 0);
      expect(state.currentSong, SONGS[1]);
      state.removeFromQueue(SONGS[1].id);
      expect(state.currentSong, SONGS[2]);
      state.removeFromQueue(SONGS[2].id);
      expect(state.queue, isEmpty);
      expect(state.queueIndex, -1);
      expect(state.currentSong, isNull);
      expect(state.playing, isFalse);
    });

    test('clear other tracks retains active song, progress and pause', () {
      state.playQueue(SONGS.take(3), startIndex: 1);
      state.seekTo(.5);
      state.togglePlay();
      state.clearQueueKeepingCurrent();
      expect(state.queue, [SONGS[1].id]);
      expect(state.progress, SONGS[1].duration / 2);
      expect(state.playing, isFalse);
    });

    test(
      'play next reorders without duplicates or changing the active song',
      () {
        state.playQueue(SONGS.take(4), startIndex: 1);
        state.playNext(SONGS[0]);
        expect(state.currentSong, SONGS[1]);
        expect(state.queue.toSet().length, 4);
        state.next();
        expect(state.currentSong, SONGS[0]);
        expect(state.playNext(SONGS[0]), isFalse);
      },
    );

    test('enqueue before playback is retained when pressing play', () {
      state.enqueueSong(REAL_SONGS.first);
      state.enqueueSong(REAL_SONGS[1]);
      state.togglePlay();
      expect(state.queue.length, 2);
      expect(state.currentSong, REAL_SONGS.first);
    });

    testWidgets(
      'explicit play next takes priority over shuffle and repeat one',
      (tester) async {
        for (final mode in [PlaybackMode.shuffle, PlaybackMode.repeatOne]) {
          state.setPlaybackMode(mode);
          state.playQueue(SONGS.take(4));
          state.playNext(SONGS[3]);
          state.seekTo(1);
          await tester.pump(const Duration(seconds: 1));
          expect(state.currentSong, SONGS[3]);
        }
        state.togglePlay();
      },
    );

    testWidgets(
      'explicit play next takes priority over shuffle and repeat one',
      (tester) async {
        for (final mode in [PlaybackMode.shuffle, PlaybackMode.repeatOne]) {
          state.setPlaybackMode(mode);
          state.playQueue(SONGS.take(4));
          state.playNext(SONGS[3]);
          state.seekTo(1);
          await tester.pump(const Duration(seconds: 1));
          expect(state.currentSong, SONGS[3]);
        }
        state.togglePlay();
      },
    );

    testWidgets('paused playback stays paused and seek is bounded', (
      tester,
    ) async {
      state.playSong(SONGS.first);
      state.seekTo(2);
      expect(state.progress, SONGS.first.duration);
      state.seekTo(-1);
      expect(state.progress, 0);
      state.togglePlay();
      await tester.pump(const Duration(seconds: 5));
      expect(state.progress, 0);
    });
  });

  group('Library and identity', () {
    test('same remote ID from different sources has different identity', () {
      final source = SONGS.first;
      final other = Song(
        id: source.remoteId,
        title: source.title,
        artist: source.artist,
        album: source.album,
        duration: source.duration,
        source: 'tx',
        cover: source.cover,
      );
      expect(other.id, isNot(source.id));
      expect(findSong(source.remoteId), same(source));
      expect(findSong(source.id), same(source));
      expect(allSongs.map((s) => s.id).toSet().length, allSongs.length);
      expect(coverAssetOf(source), MOCK_COVER_ASSETS[source.remoteId]);
    });

    test('all mutable song references use source-qualified IDs', () {
      expect(state.favorites.every((id) => id.contains(':')), isTrue);
      expect(state.dlTasks.every((task) => task.songId.contains(':')), isTrue);
      for (final pl in state.userPl) {
        expect(pl.songIds.every((id) => id.contains(':')), isTrue);
        expect(pl.count, pl.songIds.length);
      }
    });

    test(
      'private playlist edit, create, delete never mutate discover fixtures',
      () {
        final names = REAL_PLAYLISTS.map((p) => p.name).toList();
        final fallbackName = USER_PL_FALLBACK.first.name;
        state.userPl[0] = state.userPl.first.copyWith(name: 'Edited');
        state.userPl.add(state.userPl.first.copyWith(name: 'New'));
        state.userPl.clear();
        expect(REAL_PLAYLISTS.map((p) => p.name).toList(), names);
        expect(USER_PL_FALLBACK.first.name, fallbackName);
      },
    );

    test(
      'add to playlist preserves prior tracks and deduplicates legacy IDs',
      () {
        final pl = state.userPl.first;
        final original = List<String>.of(pl.songIds);
        final song = REAL_SONGS.first;
        state.addSongsToPlaylist(pl.id, [song.id, song.remoteId, 'bad-id']);
        final updated = state.userPl.first;
        expect(updated.songIds, [...original, song.id]);
        expect(updated.count, updated.songIds.length);
      },
    );

    test('favorite and download actions use the same song identity', () {
      final song = REAL_SONGS.first;
      state.toggleFav(song.remoteId);
      expect(state.isFav(song.id), isTrue);
      state.removeFavorites([song.id]);
      expect(state.isFav(song.id), isFalse);
      state.addDownloads([song.id, song.remoteId]);
      expect(state.dlTasks.where((t) => t.songId == song.id).length, 1);
      state.dlTasks.last.status = DlStatus.done;
      expect(state.isDownloaded(song.remoteId), isTrue);
    });

    test('collection favorites persist until explicitly removed', () {
      final pl = REAL_PLAYLISTS.first;
      state.toggleCollection(pl);
      expect(state.savedCollections[pl.id]!.songIds, songIdsOf(pl.songIds));
      state.toggleCollection(pl);
      expect(state.savedCollections, isEmpty);
    });

    test('no-match playlist search is empty even after source filtering', () {
      expect(searchPlaylists(REAL_PLAYLISTS, 'no_such_playlist_123'), isEmpty);
      expect(
        searchPlaylists(
          REAL_PLAYLISTS,
          '',
          source: 'tx',
        ).every((p) => p.src == 'tx'),
        isTrue,
      );
    });

    test('artist album and track identity agree', () {
      final albums = albumsForArtist('陈奕迅');
      expect(albums, isNotEmpty);
      for (final album in albums) {
        final tracks = albumTracks(album);
        expect(album.artist, '陈奕迅');
        expect(tracks, isNotEmpty);
        expect(
          tracks.every(
            (s) =>
                s.artist == album.artist &&
                s.album == album.name &&
                s.source == album.source,
          ),
          isTrue,
        );
      }
    });
  });

  group('Room sessions', () {
    const room = RoomSession(
      name: '测试房间',
      code: '123456',
      type: 'duo',
      needApproval: true,
      allowInvite: false,
    );

    test('created room carries name code type and normalized permissions', () {
      state.enterRoom(room);
      expect(state.currentRoom!.name, room.name);
      expect(state.currentRoom!.code, room.code);
      expect(state.currentRoom!.type, 'duo');
      expect(state.currentRoom!.needApproval, isFalse);
      expect(state.currentRoom!.allowInvite, isFalse);
      expect(state.recentRooms.first.code, room.code);
    });

    test('leaving and joining again preserves the selected room', () {
      state.enterRoom(room);
      state.leaveRoom();
      expect(state.currentRoom, isNull);
      expect(state.joinRoom(room.code), isTrue);
      expect(state.currentRoom!.name, room.name);
      expect(state.currentRoom!.type, room.type);
      expect(state.joinRoom('000000'), isFalse);
      expect(state.currentRoom!.code, room.code);
    });

    test('settings update active room and recent history together', () {
      state.enterRoom(room);
      state.updateRoom(name: '改名', needApproval: false, allowInvite: true);
      expect(state.currentRoom!.name, '改名');
      expect(state.rooms[room.code]!.allowInvite, isTrue);
      expect(state.recentRooms.first.name, '改名');
      state.leaveRoom(dissolve: true);
      expect(state.joinRoom(room.code), isFalse);
      expect(state.recentRooms.any((r) => r.code == room.code), isFalse);
    });

    test('removing recent history does not remove joinable rooms', () {
      state.enterRoom(room);
      state.clearRecentRooms();
      expect(state.recentRooms, isEmpty);
      expect(state.joinRoom(room.code), isTrue);
      expect(state.recentRooms.length, 1);
    });

    test('members cannot overwrite or dissolve a room', () {
      state.joinRoom(ROOMS.first.code);
      final before = state.currentRoom!;
      state.updateRoom(
        name: 'Not allowed',
        needApproval: false,
        allowInvite: false,
      );
      expect(state.currentRoom, same(before));
      state.leaveRoom(dissolve: true);
      expect(state.rooms, contains(ROOMS.first.code));
    });

    test('new invitation codes are six digits and not already in use', () {
      final code = state.newRoomCode();
      expect(RegExp(r'^\d{6}$').hasMatch(code), isTrue);
      expect(state.rooms.containsKey(code), isFalse);
    });
  });
}
