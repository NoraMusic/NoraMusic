import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart';
import 'package:noramusic/data/catalog/catalog_providers.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/domain/repositories/music_catalog_repository.dart';
import 'package:noramusic/domain/services/track_resolver.dart';
import 'package:noramusic/features/sources/application/source_manager_providers.dart';

/// The process-wide audio handler. It is created by [main] so Android can
/// reconnect to the same handler when the app is backgrounded.
final audioHandlerProvider = Provider<NoraAudioHandler>(
  (ref) => throw StateError('Audio handler has not been initialized'),
);

final audioPlaybackServiceProvider = Provider<PlaybackService>((ref) {
  final handler = ref.watch(audioHandlerProvider);
  final resolver = ref.watch(trackResolverProvider);
  handler.bindResolver(resolver);
  return AudioPlaybackService(
    handler,
    ref.watch(musicCatalogRepositoryProvider),
  );
});

abstract interface class PlaybackService {
  PlaybackState get currentPlaybackState;
  Stream<PlaybackState> get playbackStates;
  Future<void> play(Track track, {AudioQuality? preferred});
  Future<void> pause();
  Future<void> resume();
  Future<void> seek(Duration position);
  Future<void> stop();
  Future<void> setSpeed(double speed);
}

final class AudioPlaybackService implements PlaybackService {
  AudioPlaybackService(this.handler, this.catalog);

  final NoraAudioHandler handler;
  final MusicCatalogRepository catalog;
  CancellationSignal? _pending;
  int _generation = 0;

  @override
  PlaybackState get currentPlaybackState => handler.playbackState.value;
  @override
  Stream<PlaybackState> get playbackStates => handler.playbackState;

  @override
  Future<void> play(Track track, {AudioQuality? preferred}) async {
    _pending?.cancel();
    final generation = ++_generation;
    final cancellation = _pending = CancellationSignal();
    try {
      var playable = track;
      if (track.providerPayload == null) {
        final scope = RequestScope(
          requestId: 'playback-detail-$generation',
          generation: generation,
          deadline: DateTime.now().toUtc().add(const Duration(seconds: 12)),
          cancellation: cancellation,
        );
        playable = await catalog
            .trackDetails(track.key, scope: scope)
            .timeout(const Duration(seconds: 12));
      }
      if (cancellation.isCancelled || generation != _generation) return;
      await handler.playTrack(playable, preferred: preferred);
    } finally {
      if (generation == _generation) _pending = null;
      cancellation.cancel();
    }
  }

  @override
  Future<void> pause() => handler.pause();
  @override
  Future<void> resume() => handler.play();
  @override
  Future<void> seek(Duration position) => handler.seek(position);
  @override
  Future<void> setSpeed(double speed) => handler.setSpeed(speed);
  @override
  Future<void> stop() {
    ++_generation;
    _pending?.cancel();
    _pending = null;
    return handler.stop();
  }
}

/// just_audio adapter used by both the Flutter UI and Android media controls.
final class NoraAudioHandler extends BaseAudioHandler with QueueHandler {
  NoraAudioHandler() : _player = AudioPlayer() {
    _subscriptions.addAll([
      _player.positionStream.listen((position) {
        _position = position;
        _publishState();
      }),
      _player.durationStream.listen((duration) {
        final item = mediaItem.value;
        if (item != null && duration != null && item.duration != duration) {
          mediaItem.add(item.copyWith(duration: duration));
        }
        _publishState();
      }),
      _player.playerStateStream.listen((_) => _publishState()),
      _player.playbackEventStream.listen((_) => _publishState()),
      _player.errorStream.listen((error) {
        _playbackError = '音频加载失败（${error.code}），请重试或更换音源';
        playbackState.add(
          playbackState.value.copyWith(
            processingState: AudioProcessingState.error,
            playing: false,
            errorMessage: _playbackError,
          ),
        );
      }),
    ]);
  }

  final AudioPlayer _player;
  final _subscriptions = <StreamSubscription<Object?>>[];
  TrackResolver? _resolver;
  Duration _position = Duration.zero;
  int _operation = 0;
  String? _playbackError;
  bool _trackLoaded = false;

  void bindResolver(TrackResolver resolver) {
    _resolver = resolver;
  }

  Future<void> configureSession() async {
    final session = await AudioSession.instance;
    await session.configure(const AudioSessionConfiguration.music());
  }

  Future<void> playTrack(Track track, {AudioQuality? preferred}) async {
    final resolver = _resolver;
    if (resolver == null) {
      throw StateError('Track resolver has not been bound');
    }
    final operation = ++_operation;
    _playbackError = null;
    _trackLoaded = false;
    await _player.stop();
    if (operation != _operation) return;
    final resolved = await resolver
        .resolve(track, preferred: preferred)
        .timeout(const Duration(seconds: 15));
    if (operation != _operation) return;

    _position = Duration.zero;
    final item = MediaItem(
      id: track.key.toString(),
      title: track.title,
      artist: track.artists.map((artist) => artist.name).join(' / '),
      album: track.album?.title,
      duration: track.duration,
      artUri: track.coverUrl,
    );
    mediaItem.add(item);
    try {
      await _player
          .setAudioSource(AudioSource.uri(Uri.parse(resolved.url)))
          .timeout(const Duration(seconds: 15));
      if (operation != _operation) return;
      _trackLoaded = true;
      unawaited(
        _player.play().catchError((Object error) {
          if (operation != _operation) return;
          _playbackError = error is PlayerException
              ? '音频播放失败（${error.code}），请重试或更换音源'
              : '音频播放失败，请重试或更换音源';
          _publishState();
        }),
      );
    } catch (_) {
      if (operation == _operation) {
        await _player.stop();
        rethrow;
      }
    }
  }

  @override
  Future<void> play() => _trackLoaded ? _player.play() : Future.value();

  @override
  Future<void> pause() => _player.pause();

  @override
  Future<void> seek(Duration position) => _player.seek(position);

  @override
  Future<void> stop() async {
    ++_operation;
    _trackLoaded = false;
    await _player.stop();
    _position = Duration.zero;
    _publishState();
  }

  @override
  Future<void> setSpeed(double speed) => _player.setSpeed(speed);

  void _publishState() {
    if (_playbackError case final message?) {
      playbackState.add(
        playbackState.value.copyWith(
          processingState: AudioProcessingState.error,
          playing: false,
          errorMessage: message,
        ),
      );
      return;
    }
    final processing = switch (_player.processingState) {
      ProcessingState.idle => AudioProcessingState.idle,
      ProcessingState.loading => AudioProcessingState.loading,
      ProcessingState.buffering => AudioProcessingState.buffering,
      ProcessingState.ready => AudioProcessingState.ready,
      ProcessingState.completed => AudioProcessingState.completed,
    };
    playbackState.add(
      PlaybackState(
        controls: [
          if (_player.playing) MediaControl.pause else MediaControl.play,
          MediaControl.stop,
        ],
        systemActions: const {
          MediaAction.seek,
          MediaAction.seekForward,
          MediaAction.seekBackward,
        },
        androidCompactActionIndices: const [0],
        processingState: processing,
        playing: _player.playing,
        updatePosition: _position,
        bufferedPosition: _player.bufferedPosition,
        speed: _player.speed,
        queueIndex: 0,
      ),
    );
  }

  @override
  Future<void> onTaskRemoved() => stop();

  Future<void> dispose() async {
    for (final subscription in _subscriptions) {
      await subscription.cancel();
    }
    await _player.dispose();
  }
}
