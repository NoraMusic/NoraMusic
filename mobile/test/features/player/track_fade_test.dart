import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/domain/repositories/music_catalog_repository.dart';
import 'package:noramusic/domain/services/track_resolver.dart';
import 'package:noramusic/features/player/application/audio_playback_service.dart';

import 'playback_test_support.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _RecordingPlayer player;
  late NoraAudioHandler handler;
  late _RecordingResolver resolver;
  late AudioPlaybackService playback;
  late AudioQuality quality;
  setUp(() {
    player = _RecordingPlayer();
    resolver = _RecordingResolver();
    handler = NoraAudioHandler(player: player)..bindResolver(resolver);
    quality = AudioQuality.high;
    playback = AudioPlaybackService(
      handler,
      _Catalog(),
      resolver: resolver,
      preferredQuality: () => quality,
    );
    addTearDown(() async {
      playback.dispose();
      await handler.dispose();
    });
  });

  test(
    'fades between tracks and waits for buffering before fading in',
    () async {
      handler.setTrackFadesEnabled(true);
      await playback.setVolume(0.6);
      await playback.play(song('first'));
      expect(player.calls.last, ('play first', 0.6));
      player.calls.clear();

      player.bufferNextTrack = true;
      await playback.play(song('second'));
      final stop = player.calls.indexWhere((call) => call.$1 == 'stop');
      final outgoing = player.calls.take(stop).map((call) => call.$2);
      expect(outgoing.first, allOf(lessThan(0.6), greaterThan(0)));
      expect(outgoing.last, 0);
      expect(player.calls.last, ('play second', 0));

      await Future<void>.delayed(const Duration(milliseconds: 400));
      expect(player.volume, 0);
      final restored = player.whenVolume((volume) => volume == 0.6);
      player.ready();
      await restored;
      expect(
        player.calls.skipWhile((call) => call.$1 != 'play second'),
        contains(
          predicate<(String, double)>((call) => call.$2 > 0 && call.$2 < 0.6),
        ),
      );

      handler.setTrackFadesEnabled(false);
      player.calls.clear();
      await playback.play(song('third'));
      expect(
        player.calls,
        isNot(
          contains(predicate<(String, double)>((call) => call.$1 == 'volume')),
        ),
      );
      expect(player.calls.last, ('play third', 0.6));
    },
  );

  test('a newer skip and pause cancel pending volume changes', () async {
    handler.setTrackFadesEnabled(true);
    await playback.setVolume(0.6);
    await playback.play(song('first'));

    final fadingOut = player.whenVolume((volume) => volume < 0.6);
    final skipped = playback.play(song('second'));
    await fadingOut;
    await playback.play(song('third'));
    await skipped;
    expect(player.calls.where((call) => call.$1 == 'play second'), isEmpty);
    expect(player.calls, contains(('play third', 0)));

    await playback.pause();
    expect(player.volume, 0.6);
    final pausedCalls = player.calls.length;
    await Future<void>.delayed(const Duration(milliseconds: 40));
    expect(player.calls, hasLength(pausedCalls));
    await playback.resume();
    expect(player.calls.last, ('play third', 0.6));
  });

  test(
    'a changed playback quality ceiling replaces the prefetched URL',
    () async {
      final track = song('quality');
      final prepared = (await playback.prepareNext(track))!;
      quality = AudioQuality.standard;
      await playback.playPrepared(track, prepared);
      expect(resolver.requested, [AudioQuality.high, AudioQuality.standard]);
    },
  );
}

final class _Catalog implements MusicCatalogRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final class _RecordingResolver implements PlaybackUrlResolver {
  final requested = <AudioQuality?>[];

  @override
  bool get requiresProviderPayload => false;

  @override
  Future<ResolvedTrackUrl> resolve(
    Track track, {
    AudioQuality? preferred,
    CancellationSignal? cancellation,
  }) async {
    requested.add(preferred);
    return ResolvedTrackUrl(
      key: track.key,
      url: 'https://example.invalid/${track.key.remoteSongId}',
      quality: TrackResolver.qualityStrings[preferred]!,
      platform: SourceCode.kw,
      fromCache: false,
      runtimeGeneration: 0,
    );
  }
}

final class _RecordingPlayer extends AudioPlayer {
  _RecordingPlayer() : super(handleInterruptions: false);

  final calls = <(String, double)>[];
  final _states = StreamController<PlayerState>.broadcast();
  final _volumes = StreamController<double>.broadcast();
  var _state = PlayerState(false, ProcessingState.idle);
  var _volume = 1.0;
  var _trackName = '';
  bool bufferNextTrack = false;

  @override
  Stream<PlayerState> get playerStateStream => _states.stream;
  @override
  bool get playing => _state.playing;
  @override
  ProcessingState get processingState => _state.processingState;
  @override
  double get volume => _volume;

  Future<double> whenVolume(bool Function(double) matches) =>
      _volumes.stream.firstWhere(matches).timeout(const Duration(seconds: 2));

  void _publish(bool playing, ProcessingState processing) {
    _state = PlayerState(playing, processing);
    _states.add(_state);
  }

  void ready() => _publish(true, ProcessingState.ready);

  @override
  Future<Duration?> setAudioSource(
    AudioSource audioSource, {
    bool preload = true,
    int? initialIndex,
    Duration? initialPosition,
  }) async {
    _trackName = (audioSource as UriAudioSource).uri.pathSegments.last;
    _publish(false, ProcessingState.ready);
    return null;
  }

  @override
  Future<void> play() async {
    calls.add(('play $_trackName', volume));
    _publish(
      true,
      bufferNextTrack ? ProcessingState.buffering : ProcessingState.ready,
    );
    bufferNextTrack = false;
  }

  @override
  Future<void> stop() async {
    calls.add(('stop', volume));
    _publish(false, ProcessingState.idle);
  }

  @override
  Future<void> pause() async => _publish(false, processingState);

  @override
  Future<void> setVolume(double value) async {
    _volume = value;
    calls.add(('volume', value));
    _volumes.add(value);
  }

  @override
  Future<void> dispose() async {
    await super.dispose();
    await _states.close();
    await _volumes.close();
  }
}
