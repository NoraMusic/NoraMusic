import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/features/player/application/audio_playback_service.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';

import '../../support/catalog_test_doubles.dart';

/// A playback double that lets a test finish the current track explicitly.
/// The notifier's automatic mode selection is driven by the completed event,
/// just as it is by the real audio handler.
final class _Playback implements PlaybackService, PrefetchPlaybackService {
  final states = StreamController<PlaybackState>.broadcast();
  final played = <Track>[];
  int stops = 0;

  @override
  PlaybackState currentPlaybackState = PlaybackState(
    processingState: AudioProcessingState.idle,
  );

  @override
  Stream<PlaybackState> get playbackStates => states.stream;

  @override
  MediaItem? currentMediaItem;

  @override
  Stream<MediaItem?> get mediaItems => const Stream.empty();

  @override
  Future<void> play(Track track, {AudioQuality? preferred}) async {
    played.add(track);
    currentPlaybackState = PlaybackState(
      processingState: AudioProcessingState.ready,
      playing: true,
    );
  }

  @override
  Future<PlaybackPreparation?> prepareNext(
    Track track, {
    AudioQuality? preferred,
    CancellationSignal? cancellation,
  }) async => PlaybackPreparation(originalTrack: track, resourceTrack: track);

  @override
  Future<void> playPrepared(
    Track track,
    PlaybackPreparation preparation, {
    bool startPlaying = true,
  }) async {
    preparation.release();
    await play(track);
  }

  void complete() {
    currentPlaybackState = PlaybackState(
      processingState: AudioProcessingState.completed,
    );
    states.add(currentPlaybackState);
  }

  @override
  Future<void> stop() async => stops++;

  @override
  Future<void> pause() async {}

  @override
  Future<void> resume() async {}

  @override
  Future<void> seek(Duration position) async {}

  @override
  Future<void> setSpeed(double speed) async {}

  void dispose() {
    unawaited(states.close());
  }
}

Track _track(String id) => fakeTrack(remoteSongId: id, title: '播放模式测试 $id');

Future<void> _flush() async {
  for (var i = 0; i < 4; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ProviderContainer container;
  late PlayerNotifier player;
  late _Playback playback;

  setUp(() {
    playback = _Playback();
    container = ProviderContainer(
      overrides: [
        audioPlaybackServiceProvider.overrideWithValue(playback),
        playerLyricsLoaderProvider.overrideWith(
          (ref) =>
              (_, _) async => null,
        ),
        playerCommentsLoaderProvider.overrideWith(
          (ref) =>
              (_, _, _) async => null,
        ),
      ],
    );
    container.listen(playerProvider, (_, _) {});
    player = container.read(playerProvider.notifier);
  });

  tearDown(() {
    container.dispose();
    playback.dispose();
  });

  test('mode cycle follows sequence, list loop, shuffle and single loop', () {
    expect(container.read(playerProvider).mode, PlaybackMode.sequence);

    player.cycleMode();
    expect(container.read(playerProvider).mode, PlaybackMode.listLoop);
    player.cycleMode();
    expect(container.read(playerProvider).mode, PlaybackMode.shuffle);
    player.cycleMode();
    expect(container.read(playerProvider).mode, PlaybackMode.singleLoop);
    player.cycleMode();
    expect(container.read(playerProvider).mode, PlaybackMode.sequence);
  });

  test('empty queue ignores next, previous and play-all requests', () {
    player.next();
    player.prev();
    player.playQueue(const []);

    final state = container.read(playerProvider);
    expect(state.queue, isEmpty);
    expect(state.currentTrack, isNull);
    expect(state.isPlaying, isFalse);
  });

  test('sequence playback stops at the end without wrapping', () async {
    final tracks = [_track('1'), _track('2')];
    await player.playCatalogQueue(tracks);

    playback.complete();
    await _flush();
    expect(playback.played.map((track) => track.key), [
      tracks[0].key,
      tracks[1].key,
    ]);

    playback.complete();
    await _flush();
    final state = container.read(playerProvider);
    expect(state.catalogTrack?.key, tracks[1].key);
    expect(state.isPlaying, isFalse);
    expect(playback.played, hasLength(2));
    expect(playback.stops, 1);
  });

  test('list loop wraps from the last track to the first', () async {
    final tracks = [_track('1'), _track('2')];
    player.cycleMode();
    await player.playCatalogQueue(tracks);

    playback.complete();
    await _flush();
    expect(playback.played.last.key, tracks[1].key);

    playback.complete();
    await _flush();
    expect(playback.played.last.key, tracks[0].key);
    expect(container.read(playerProvider).isPlaying, isTrue);
  });

  test(
    'shuffle does not choose the current track immediately after completion',
    () async {
      final tracks = [_track('1'), _track('2'), _track('3')];
      player.cycleMode();
      player.cycleMode();
      await player.playCatalogQueue(tracks);

      final first = playback.played.last;
      playback.complete();
      await _flush();

      expect(playback.played.last.key, isNot(first.key));
      expect(
        tracks.map((track) => track.key),
        contains(playback.played.last.key),
      );
    },
  );

  test(
    'single loop repeats on completion but manual next still advances',
    () async {
      final tracks = [_track('1'), _track('2')];
      player.cycleMode();
      player.cycleMode();
      player.cycleMode();
      await player.playCatalogQueue(tracks);

      playback.complete();
      await _flush();
      expect(playback.played.last.key, tracks[0].key);
      expect(container.read(playerProvider).isPlaying, isTrue);

      player.next();
      await _flush();
      expect(playback.played.last.key, tracks[1].key);
      expect(container.read(playerProvider).catalogTrack?.key, tracks[1].key);
    },
  );

  test('single-loop manual next at a one-item tail stops cleanly', () async {
    final track = _track('only');
    player.cycleMode();
    player.cycleMode();
    player.cycleMode();
    await player.playCatalogQueue([track]);

    player.next();
    await _flush();
    expect(playback.played, hasLength(1));
    expect(container.read(playerProvider).isPlaying, isFalse);
    expect(playback.stops, 1);
  });

  test('one-item list loop remains playable while sequence stops', () async {
    final track = _track('only');
    await player.playCatalogQueue([track]);
    playback.complete();
    await _flush();
    expect(container.read(playerProvider).isPlaying, isFalse);

    player.cycleMode();
    await player.playCatalogQueue([track]);
    playback.complete();
    await _flush();
    expect(playback.played.last.key, track.key);
    expect(container.read(playerProvider).isPlaying, isTrue);
  });
}
