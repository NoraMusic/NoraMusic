import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/core/logging/app_logger_provider.dart';
import 'package:noramusic/core/services/service_support.dart';
import 'package:noramusic/data/services/system_repository.dart';
import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/models/comments.dart';
import 'package:noramusic/domain/models/lyrics.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/services/source_switch_coordinator.dart';
import 'package:noramusic/features/settings/presentation/settings_state.dart';
import 'package:noramusic/features/library/application/library_persistence.dart';
import 'package:noramusic/features/library/application/local_music.dart';
import 'package:noramusic/features/library/application/listening_history.dart';
import 'package:noramusic/features/player/domain/playback_queue_item.dart';
import 'package:noramusic/features/player/application/audio_playback_service.dart';
import 'package:noramusic/features/player/application/audio_cache_providers.dart';
import 'package:noramusic/features/player/application/remote_playback_output.dart';
import 'package:noramusic/features/player/application/playback_prefetch_coordinator.dart';
import 'package:just_audio/just_audio.dart';

enum PlaybackMode { sequence, listLoop, shuffle, singleLoop }

final class PlayerState {
  const PlayerState({
    this.currentTrack,
    this.catalogTrack,
    this.resourceTrack,
    this.catalogTracks = const {},
    this.queue = const [],
    this.isPlaying = false,
    this.isLoading = false,
    this.playbackError,
    this.lyrics,
    this.lyricsLoading = false,
    this.lyricsError,
    this.comments,
    this.commentsLoading = false,
    this.commentsError,
    this.commentsSort = CommentSort.hot,
    this.progress = 0,
    this.playbackPosition,
    this.playbackDuration,
    this.mode = PlaybackMode.sequence,
    this.rate = 1.0,
    this.volume = 1.0,
    this.favorites = const {},
    this.favoriteCatalogTracks = const {},
    this.followedArtists = const {},
    this.savedCollections = const {},
    this.createdPlaylists = const [],
    this.recentTracks = const [],
  });

  final PlaybackQueueItem? currentTrack;
  final Track? catalogTrack;
  final Track? resourceTrack;

  final Map<String, Track> catalogTracks;
  List<Track> get catalogQueue => [
    for (final item in queue)
      if (item.id != currentTrack?.id && catalogTracks[item.id] != null)
        catalogTracks[item.id]!,
  ];
  final List<PlaybackQueueItem> queue;
  final bool isPlaying;
  final bool isLoading;
  final String? playbackError;
  final LyricsDocument? lyrics;
  final bool lyricsLoading;
  final String? lyricsError;
  final CommentsDocument? comments;
  final bool commentsLoading;
  final String? commentsError;
  final CommentSort commentsSort;
  final int progress;

  /// Precise playback position used by timeline-sensitive surfaces such as lyrics.
  final Duration? playbackPosition;
  final Duration? playbackDuration;

  /// The loaded resource owns the timeline, not the catalog's full-track hint.
  Duration? get duration {
    final value =
        playbackDuration ??
        (catalogTrack != null
            ? catalogTrack!.duration
            : currentTrack?.duration);
    return value != null && value > Duration.zero ? value : null;
  }

  final PlaybackMode mode;
  final double rate;
  final double volume;
  final Set<String> favorites;
  final Map<String, Track> favoriteCatalogTracks;
  final Set<String> followedArtists;
  final Set<String> savedCollections;
  final List<String> createdPlaylists;
  final List<Track> recentTracks;

  PlayerState copyWith({
    PlaybackQueueItem? currentTrack,
    bool clearCurrentTrack = false,
    Track? catalogTrack,
    Track? resourceTrack,
    bool clearResourceTrack = false,
    bool clearCatalogTrack = false,
    Map<String, Track>? catalogTracks,
    List<PlaybackQueueItem>? queue,
    bool? isPlaying,
    bool? isLoading,
    String? playbackError,
    bool clearPlaybackError = false,
    LyricsDocument? lyrics,
    bool? lyricsLoading,
    String? lyricsError,
    bool clearLyrics = false,
    CommentsDocument? comments,
    bool? commentsLoading,
    String? commentsError,
    bool clearComments = false,
    CommentSort? commentsSort,
    int? progress,
    Duration? playbackPosition,
    Duration? playbackDuration,
    bool clearPlaybackDuration = false,
    PlaybackMode? mode,
    double? rate,
    double? volume,
    Set<String>? favorites,
    Map<String, Track>? favoriteCatalogTracks,
    Set<String>? followedArtists,
    Set<String>? savedCollections,
    List<String>? createdPlaylists,
    List<Track>? recentTracks,
  }) => PlayerState(
    currentTrack: clearCurrentTrack ? null : currentTrack ?? this.currentTrack,
    catalogTrack: clearCatalogTrack
        ? null
        : (catalogTrack ?? this.catalogTrack),
    resourceTrack: clearResourceTrack
        ? null
        : resourceTrack ?? this.resourceTrack,
    catalogTracks: catalogTracks ?? this.catalogTracks,
    queue: queue ?? this.queue,
    isPlaying: isPlaying ?? this.isPlaying,
    isLoading: isLoading ?? this.isLoading,
    playbackError: clearPlaybackError
        ? null
        : (playbackError ?? this.playbackError),
    lyrics: clearLyrics ? null : (lyrics ?? this.lyrics),
    lyricsLoading: lyricsLoading ?? this.lyricsLoading,
    lyricsError: clearLyrics ? null : (lyricsError ?? this.lyricsError),
    comments: clearComments ? null : (comments ?? this.comments),
    commentsLoading: commentsLoading ?? this.commentsLoading,
    commentsError: clearComments ? null : (commentsError ?? this.commentsError),
    commentsSort: commentsSort ?? this.commentsSort,
    progress: progress ?? this.progress,
    playbackPosition: playbackPosition ?? this.playbackPosition,
    playbackDuration: clearPlaybackDuration
        ? null
        : playbackDuration ?? this.playbackDuration,
    mode: mode ?? this.mode,
    rate: rate ?? this.rate,
    volume: volume ?? this.volume,
    favorites: favorites ?? this.favorites,
    favoriteCatalogTracks: favoriteCatalogTracks ?? this.favoriteCatalogTracks,
    followedArtists: followedArtists ?? this.followedArtists,
    savedCollections: savedCollections ?? this.savedCollections,
    createdPlaylists: createdPlaylists ?? this.createdPlaylists,
    recentTracks: recentTracks ?? this.recentTracks,
  );

  bool get hasCurrentTrack => currentTrack != null;

  int get currentIndex {
    final current = currentTrack;
    if (current == null) return -1;
    return queue.indexWhere((t) => t.id == current.id);
  }
}

class PlayerNotifier extends Notifier<PlayerState> {
  String? _roomId;
  bool _offlineOnly = false;
  Future<void> Function(String, Duration?)? _roomControl;
  RemotePlaybackOutput? _remoteOutput;
  bool get canCast => _roomId == null;
  bool get isRemotePlayback => _remoteOutput != null;

  Future<void> attachRemoteOutput(RemotePlaybackOutput output) async {
    if (!canCast) throw StateError('请先退出一起听再投屏');
    ++_playGeneration;
    _pendingCatalogGeneration = null;
    _ensurePrefetch().invalidate();
    _stopListening();
    _remoteOutput = output;
    try {
      final phone = ref.read(audioPlaybackServiceProvider);
      await phone.stop().timeout(const Duration(seconds: 5));
      await phone.pause().timeout(const Duration(seconds: 5));
    } catch (_) {
      if (identical(_remoteOutput, output)) _remoteOutput = null;
      rethrow;
    }
    if (ref.mounted && identical(_remoteOutput, output)) {
      _userPaused = false;
      state = state.copyWith(
        isPlaying: true,
        isLoading: false,
        rate: 1,
        clearPlaybackError: true,
      );
    }
  }

  void detachRemoteOutput(
    RemotePlaybackOutput output, {
    bool updateState = true,
  }) {
    if (!identical(_remoteOutput, output)) return;
    _remoteOutput = null;
    ++_playGeneration;
    _pendingCatalogGeneration = null;
    if (updateState && ref.mounted) {
      state = state.copyWith(isPlaying: false, isLoading: false);
    }
  }

  void updateRemotePlayback(
    RemotePlaybackOutput output, {
    required bool playing,
    Duration? position,
    Duration? duration,
    bool completed = false,
  }) {
    if (!ref.mounted ||
        !identical(_remoteOutput, output) ||
        _pendingCatalogGeneration != null ||
        state.playbackError != null) {
      return;
    }
    state = state.copyWith(
      isPlaying: playing,
      isLoading: false,
      progress: position?.inSeconds,
      playbackPosition: position,
      playbackDuration: duration != null && duration > Duration.zero
          ? duration
          : null,
    );
    if (completed && _completedGeneration != _playGeneration) {
      _completedGeneration = _playGeneration;
      _autoNext();
    }
  }

  void attachRoom(
    String id, {
    Future<void> Function(String, Duration?)? control,
  }) {
    if (_remoteOutput != null) throw StateError('请先退出投屏再加入一起听');
    _ensurePrefetch().invalidate();
    _roomId = id;
    _roomControl = control;
  }

  void detachRoom(String id) {
    if (_roomId != id) return;
    _roomId = null;
    _roomControl = null;
    if (!ref.mounted) return;
    if (_audioSubscription != null || _engineSubscription != null) {
      final service = ref.read(audioPlaybackServiceProvider);
      if (service is RoomAudioService) {
        (service as RoomAudioService).bindRoomControl(null);
      }
    }
    if (_pendingCatalogGeneration != null) {
      scheduleMicrotask(() {
        if (ref.mounted && _roomId == null) _leaveCatalogPlayback();
      });
    }
  }

  Future<void> stopRoomPlayback(String id) async {
    if (_roomId != id || state.catalogTrack == null) return;
    ++_playGeneration;
    _ensurePrefetch().invalidate();
    _pendingCatalogGeneration = null;
    await ref.read(audioPlaybackServiceProvider).stop();
    if (ref.mounted && _roomId == id) {
      state = state.copyWith(isPlaying: false, isLoading: false);
    }
  }

  Future<void> playRoomTrack(String id, Track track) async {
    if (_roomId != id) return;
    await playCatalogTrack(track, roomId: id);
  }

  Future<void> cancelRoomResolution(String id) async {
    if (!ref.mounted || _roomId != id || _pendingCatalogGeneration == null) {
      return;
    }
    ++_playGeneration;
    _pendingCatalogGeneration = null;
    await ref
        .read(audioPlaybackServiceProvider)
        .stop()
        .timeout(const Duration(seconds: 5));
  }

  void _sendRoomControl(String type, [Duration? position]) {
    final control = _roomControl;
    if (control == null) return;
    unawaited(
      control(type, position).catchError((Object error) {
        if (ref.mounted && _roomId != null) {
          ref.read(appLoggerProvider).record('room.control', error);
        }
      }),
    );
  }

  Future<void> applyRoomControl(
    String id,
    Duration position,
    bool playing,
  ) async {
    if (_roomId != id) return;
    final service = ref.read(audioPlaybackServiceProvider);
    final duration = state.duration;
    if (duration != null && position > duration) position = duration;
    await service.seek(position).timeout(const Duration(seconds: 5));
    if (_roomId != id) return;
    if (playing) {
      unawaited(service.resume().catchError((Object _) {}));
    } else {
      await service.pause().timeout(const Duration(seconds: 5));
    }
  }

  Timer? _timer;
  StreamSubscription<PlaybackState>? _audioSubscription;
  StreamSubscription<MediaItem?>? _mediaSubscription;
  StreamSubscription<PlaybackResourceEvent>? _resourceSubscription;
  StreamSubscription<PlaybackEngineEvent>? _engineSubscription;
  CancellationSignal? _lyricsCancellation;
  CancellationSignal? _commentsCancellation;
  int _playGeneration = 0;
  int? _pendingCatalogGeneration;
  int? _completedGeneration;
  int? _recordedGeneration;
  int? _failedGeneration;
  final _failedQueueKeys = <String>{};
  Duration? _lastAudiblePosition;
  bool _userPaused = false;
  PlaybackPrefetchCoordinator? _prefetch;
  var _prefetchDisposeHookRegistered = false;
  var _queueRevision = 0;

  PlaybackPrefetchCoordinator _ensurePrefetch() {
    final existing = _prefetch;
    if (existing != null) return existing;
    final created = PlaybackPrefetchCoordinator(
      prepare: (track, cancellation) async {
        final service = ref.read(audioPlaybackServiceProvider);
        if (service is! PrefetchPlaybackService) return null;
        return (service as PrefetchPlaybackService).prepareNext(
          track,
          cancellation: cancellation,
        );
      },
    );
    _prefetch = created;
    if (!_prefetchDisposeHookRegistered) {
      _prefetchDisposeHookRegistered = true;
      ref.onDispose(created.invalidate);
    }
    return created;
  }

  void _stopListening() {
    ref
        .read(listeningHistoryProvider.notifier)
        .update(session: _playGeneration, audible: false);
  }

  @override
  PlayerState build() {
    _ensurePrefetch();
    ref.read(listeningHistoryProvider);
    ref.onDispose(() {
      _timer?.cancel();
      _audioSubscription?.cancel();
      _mediaSubscription?.cancel();
      _resourceSubscription?.cancel();
      _engineSubscription?.cancel();
      _lyricsCancellation?.cancel();
      _commentsCancellation?.cancel();
    });
    _tick();
    final saved = ref.read(libraryPersistenceProvider).read('player-library');
    if (saved == null) return const PlayerState();
    return PlayerState(
      favorites: (saved['favorites'] as List? ?? []).cast<String>().toSet(),
      favoriteCatalogTracks: {
        for (final value in saved['tracks'] as List? ?? [])
          (value['key'] as String): restoreLibraryTrack(
            Map<String, dynamic>.from(value as Map),
          ),
      },
      followedArtists: (saved['artists'] as List? ?? []).cast<String>().toSet(),
      savedCollections: (saved['collections'] as List? ?? [])
          .cast<String>()
          .toSet(),
      createdPlaylists: (saved['playlists'] as List? ?? []).cast<String>(),
      recentTracks: [
        for (final value in saved['recent'] as List? ?? [])
          restoreLibraryTrack(Map<String, dynamic>.from(value as Map)),
      ],
    );
  }

  void _saveLibrary() {
    ref.read(libraryPersistenceProvider).savePlayer({
      'favorites': state.favorites.toList(),
      'tracks': state.favoriteCatalogTracks.values
          .map(storeLibraryTrack)
          .toList(),
      'artists': state.followedArtists.toList(),
      'collections': state.savedCollections.toList(),
      'playlists': state.createdPlaylists,
      'recent': state.recentTracks.map(storeLibraryTrack).toList(),
    });
  }

  void _tick() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!state.isPlaying ||
          state.currentTrack == null ||
          state.catalogTrack != null) {
        return;
      }
      final next = state.progress + 1;
      final max = state.currentTrack!.duration.inSeconds;
      if (next >= max) {
        _autoNext();
      } else {
        state = state.copyWith(
          progress: next,
          playbackPosition: Duration(seconds: next),
        );
      }
    });
  }

  void _queueChanged() {
    _queueRevision++;
    _ensurePrefetch().invalidate();
  }

  PrefetchPlaybackMode _prefetchMode(PlaybackMode mode) => switch (mode) {
    PlaybackMode.sequence => PrefetchPlaybackMode.sequence,
    PlaybackMode.listLoop => PrefetchPlaybackMode.listLoop,
    PlaybackMode.shuffle => PrefetchPlaybackMode.shuffle,
    PlaybackMode.singleLoop => PrefetchPlaybackMode.singleLoop,
  };

  void _maybePrefetch() {
    if (!ref.mounted ||
        _roomId != null ||
        _remoteOutput != null ||
        !state.isPlaying ||
        _offlineOnly) {
      return;
    }
    final current = state.catalogTrack;
    if (current == null || state.mode == PlaybackMode.singleLoop) return;
    final tracks = state.queue
        .map((item) => state.catalogTracks[item.id])
        .whereType<Track>()
        .toList();
    _ensurePrefetch().sync(
      queue: tracks,
      current: current,
      mode: _prefetchMode(state.mode),
      queueRevision: _queueRevision,
    );
    unawaited(_ensurePrefetch().warm());
  }

  /// Prepares catalog tracks before the user starts playback.
  ///
  /// This resolves the short-lived playback URL and checks the complete local
  /// cache, but it never starts the audio engine or publishes partial audio as
  /// an offline cache.
  void primeCatalogTracks(Iterable<Track> tracks) {
    if (!ref.mounted || _roomId != null || state.catalogTrack != null) return;
    final candidates = tracks.take(_ensurePrefetch().maxCandidates).toList();
    if (candidates.isEmpty) return;
    _ensurePrefetch().prime(tracks: candidates, queueRevision: _queueRevision);
    unawaited(_ensurePrefetch().warm());
  }

  void _autoNext() {
    if (_roomId != null) return;
    if (state.catalogTrack != null && state.mode != PlaybackMode.singleLoop) {
      final claimed = _ensurePrefetch().claimNext(
        skipFailed: ref.read(settingsProvider).skipOnPlaybackFailure,
      );
      if (claimed != null) {
        final (track, preparation) = claimed;
        unawaited(
          playCatalogTrack(
            track,
            continuingFailureChain: true,
            prepared: preparation,
            offlineOnly: _offlineOnly,
          ),
        );
        return;
      }
    }
    switch (state.mode) {
      case PlaybackMode.singleLoop:
        if (state.catalogTrack case final track?) {
          unawaited(playCatalogTrack(track, offlineOnly: _offlineOnly));
        } else {
          state = state.copyWith(progress: 0, playbackPosition: Duration.zero);
        }
      case PlaybackMode.listLoop:
        next(loop: true);
      case PlaybackMode.shuffle:
        _playRandom();
      case PlaybackMode.sequence:
        next();
    }
  }

  void _playRandom() {
    if (state.queue.isEmpty) return;
    final currentId = state.currentTrack?.id;
    final candidates = state.queue.length > 1
        ? state.queue.where((item) => item.id != currentId).toList()
        : state.queue;
    if (candidates.isEmpty) return;
    final nextIndex = Random().nextInt(candidates.length);
    playQueuedTrack(candidates[nextIndex].id);
  }

  void _replayCurrent() {
    final current = state.catalogTrack;
    if (current != null) {
      unawaited(playCatalogTrack(current));
      return;
    }
    if (state.currentTrack != null) {
      state = state.copyWith(
        isPlaying: true,
        progress: 0,
        playbackPosition: Duration.zero,
      );
    }
  }

  void playTrack(PlaybackQueueItem track, {List<PlaybackQueueItem>? queue}) {
    if (_roomId != null) return;
    _offlineOnly = false;
    _leaveCatalogPlayback();
    _queueChanged();
    state = state.copyWith(
      currentTrack: track,
      queue: queue ?? [track],
      catalogTracks: const {},
      isPlaying: true,
      progress: 0,
      playbackPosition: Duration.zero,
      clearPlaybackDuration: true,
      clearLyrics: true,
      clearComments: true,
    );
  }

  /// Play a catalog track after resolving its provider payload to a real URL.
  Future<void> playCatalogTrack(
    Track track, {
    String? roomId,
    bool continuingFailureChain = false,
    PlaybackPreparation? prepared,
    bool offlineOnly = false,
  }) async {
    if (_roomId != null && _roomId != roomId) return;
    if (_pendingCatalogGeneration != null &&
        state.catalogTrack?.key == track.key) {
      return;
    }
    _stopListening();
    _offlineOnly = offlineOnly;
    if (!continuingFailureChain) {
      _failedQueueKeys.clear();
      if (!_ensurePrefetch().hasPlanFor(
        current: track,
        queueRevision: _queueRevision,
      )) {
        _ensurePrefetch().invalidate();
      }
    }
    _userPaused = false;
    _lastAudiblePosition = null;
    final generation = ++_playGeneration;
    _pendingCatalogGeneration = generation;
    final mock = _catalogQueueItem(track);
    if (!state.queue.any((item) => item.id == mock.id)) _queueRevision++;
    state = state.copyWith(
      currentTrack: mock,
      catalogTrack: track,
      clearResourceTrack: true,
      catalogTracks: {...state.catalogTracks, mock.id: track},
      queue: state.queue.any((item) => item.id == mock.id)
          ? state.queue
          : [...state.queue, mock],
      isPlaying: false,
      isLoading: true,
      clearPlaybackError: true,
      progress: 0,
      playbackPosition: Duration.zero,
      clearPlaybackDuration: true,
      clearLyrics: true,
    );
    if (!track.requiresSourceMatching) {
      unawaited(_loadLyrics(track, generation));
    }
    if (!_offlineOnly &&
        track.key.sourceCode != SourceCode.local &&
        !track.requiresSourceMatching) {
      unawaited(_loadComments(track, generation, sort: CommentSort.hot));
    }
    final remote = _remoteOutput;
    if (remote != null && !offlineOnly) {
      prepared?.release();
      try {
        await remote.playTrack(track);
        if (ref.mounted &&
            generation == _playGeneration &&
            identical(_remoteOutput, remote)) {
          state = state.copyWith(isPlaying: true, isLoading: false);
        }
      } catch (error) {
        if (ref.mounted && generation == _playGeneration) {
          state = state.copyWith(
            isPlaying: false,
            isLoading: false,
            playbackError: failureText(error),
          );
        }
      } finally {
        if (_pendingCatalogGeneration == generation) {
          _pendingCatalogGeneration = null;
        }
      }
      return;
    }
    PlaybackService? service;
    try {
      final playback = ref.read(audioPlaybackServiceProvider);
      service = playback;
      if (playback is ResourcePlaybackService) {
        final resources = playback as ResourcePlaybackService;
        resources.bindLocalControl(_acceptLocalControl);
        resources.setFavorite(state.favorites.contains(track.key.toString()));
        _engineSubscription ??= resources.engineEvents.listen((event) {
          if (event.originalKey == state.catalogTrack?.key &&
              event.generation == resources.playbackGeneration &&
              event.operation == resources.resourceOperation) {
            _acceptPlaybackSnapshot(event.state);
          }
        });
      } else {
        _audioSubscription ??= playback.playbackStates.listen(
          _acceptPlaybackSnapshot,
        );
      }
      _mediaSubscription ??= playback.mediaItems.listen(_acceptMediaItem);
      if (playback is ResourcePlaybackService) {
        _resourceSubscription ??= (playback as ResourcePlaybackService)
            .resourceEvents
            .listen(_acceptResource);
      }
      // Android 13+ hides foreground-service notifications until the app
      // has notification permission. Ask only while the activity is visible
      // and only as part of an explicit playback action.
      if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
        await const SystemRepository().ensureNotificationPermission();
      }
      if (roomId != null && playback is RoomAudioService) {
        final roomAudio = playback as RoomAudioService;
        roomAudio.bindRoomControl(_roomControl);
        await roomAudio
            .prepareRoomTrack(track)
            .timeout(const Duration(seconds: 32));
      } else {
        if (!offlineOnly &&
            prepared != null &&
            playback is PrefetchPlaybackService) {
          await (playback as PrefetchPlaybackService)
              .playPrepared(track, prepared)
              .timeout(const Duration(seconds: 35));
        } else {
          prepared?.release();
          await playback
              .play(track, offlineOnly: offlineOnly)
              .timeout(
                SourceSwitchCoordinator.maxResolutionBudget +
                    const Duration(seconds: 35),
              );
        }
      }
      if (ref.mounted && generation == _playGeneration) {
        _pendingCatalogGeneration = null;
        _acceptMediaItem(playback.currentMediaItem);
        _acceptPlaybackSnapshot(playback.currentPlaybackState);
      }
    } catch (error) {
      if (ref.mounted && generation == _playGeneration) {
        await _finishPlaybackFailure(error, generation, service);
      }
    } finally {
      if (_pendingCatalogGeneration == generation) {
        _pendingCatalogGeneration = null;
      }
    }
  }

  void _acceptResource(PlaybackResourceEvent event) {
    final playback = ref.read(audioPlaybackServiceProvider);
    if (!ref.mounted ||
        _remoteOutput != null ||
        state.catalogTrack?.key != event.originalKey ||
        playback is! ResourcePlaybackService ||
        event.generation !=
            (playback as ResourcePlaybackService).playbackGeneration ||
        _userPaused) {
      return;
    }
    final previous = state.resourceTrack;
    state = state.copyWith(resourceTrack: event.track);
    final original = state.catalogTrack!;
    if (previous?.key == event.track.key ||
        (previous == null &&
            original.key == event.track.key &&
            !original.requiresSourceMatching)) {
      return;
    }
    unawaited(_loadLyrics(original, _playGeneration));
    unawaited(_loadComments(original, _playGeneration, sort: CommentSort.hot));
  }

  Future<void> _recoverPlaybackFailure(
    Object error,
    int generation,
    Duration position,
  ) async {
    if (!ref.mounted ||
        _remoteOutput != null ||
        generation != _playGeneration ||
        _failedGeneration == generation ||
        _userPaused) {
      return;
    }
    _failedGeneration = generation;
    _pendingCatalogGeneration = generation;
    _stopListening();
    _lastAudiblePosition = null;
    state = state.copyWith(isLoading: true, isPlaying: false);
    final playback = ref.read(audioPlaybackServiceProvider);
    try {
      if (_roomId != null || playback is! ResourcePlaybackService) throw error;
      await (playback as ResourcePlaybackService).recover(error, position);
      if (!ref.mounted || generation != _playGeneration) return;
      _pendingCatalogGeneration = null;
      _failedGeneration = null;
      state = state.copyWith(clearPlaybackError: true);
      _acceptMediaItem(playback.currentMediaItem);
      _acceptPlaybackSnapshot(playback.currentPlaybackState);
    } catch (failure) {
      await _finishPlaybackFailure(failure, generation, playback);
    }
  }

  Future<void> _finishPlaybackFailure(
    Object error,
    int generation,
    PlaybackService? service,
  ) async {
    if (!ref.mounted || generation != _playGeneration || _userPaused) {
      return;
    }
    if (isResolutionCancelled(error)) {
      _pendingCatalogGeneration = null;
      state = state.copyWith(isLoading: false, isPlaying: false);
      return;
    }
    _stopListening();
    _pendingCatalogGeneration = generation;
    ref.read(appLoggerProvider).record(playbackFailurePhase(error), error);
    state = state.copyWith(
      isPlaying: false,
      isLoading: false,
      playbackError: playbackFailureMessage(error),
    );
    try {
      await service?.stop().timeout(const Duration(seconds: 3));
    } catch (stopError) {
      if (ref.mounted) {
        ref.read(appLoggerProvider).record('playback.stop', stopError);
      }
    }
    if (!ref.mounted || generation != _playGeneration || _userPaused) return;
    _pendingCatalogGeneration = null;
    if (_roomId != null || !ref.read(settingsProvider).skipOnPlaybackFailure) {
      return;
    }
    final current = state.currentTrack;
    if (current == null) return;
    _failedQueueKeys.add(current.id);
    final preparedNext = _offlineOnly
        ? null
        : _ensurePrefetch().claimNext(skipFailed: true);
    if (preparedNext != null) {
      final (track, preparation) = preparedNext;
      await playCatalogTrack(
        track,
        continuingFailureChain: true,
        prepared: preparation,
        offlineOnly: _offlineOnly,
      );
      return;
    }
    final index = state.currentIndex;
    final ordered = [
      ...state.queue.skip(index < 0 ? 0 : index + 1),
      if (state.mode == PlaybackMode.listLoop)
        ...state.queue.take(index < 0 ? 0 : index),
    ];
    for (final item in ordered) {
      if (_failedQueueKeys.contains(item.id)) continue;
      final track = state.catalogTracks[item.id];
      if (track == null) continue;
      await playCatalogTrack(
        track,
        continuingFailureChain: true,
        offlineOnly: _offlineOnly,
      );
      return;
    }
    state = state.copyWith(
      isLoading: false,
      isPlaying: false,
      playbackError: '当前队列没有可继续播放的歌曲',
    );
  }

  void _acceptMediaItem(MediaItem? item) {
    if (!ref.mounted ||
        _remoteOutput != null ||
        _pendingCatalogGeneration != null ||
        state.playbackError != null ||
        state.catalogTrack == null ||
        item?.id != state.catalogTrack!.key.toString()) {
      return;
    }
    final playback = ref.read(audioPlaybackServiceProvider);
    if (playback is ResourcePlaybackService &&
        item?.extras?['playbackGeneration'] !=
            (playback as ResourcePlaybackService).playbackGeneration) {
      return;
    }
    final duration = item?.duration;
    if (duration == null ||
        duration <= Duration.zero ||
        duration == state.playbackDuration) {
      return;
    }
    state = state.copyWith(playbackDuration: duration);
  }

  void _acceptPlaybackSnapshot(PlaybackState snapshot) {
    if (!ref.mounted ||
        _remoteOutput != null ||
        state.catalogTrack == null ||
        _pendingCatalogGeneration != null ||
        state.playbackError != null ||
        _userPaused) {
      return;
    }
    // Resolving and failed attempts own their state until an explicit retry.
    // just_audio can emit idle/position events after stop has completed.
    final processing = snapshot.processingState;
    final audible =
        snapshot.playing && processing == AudioProcessingState.ready;
    if (audible) {
      final previous = _lastAudiblePosition;
      if (previous != null &&
          snapshot.updatePosition - previous >= const Duration(seconds: 1)) {
        _failedQueueKeys.clear();
      }
      if (previous == null ||
          snapshot.updatePosition < previous ||
          snapshot.updatePosition - previous >= const Duration(seconds: 1)) {
        _lastAudiblePosition = snapshot.updatePosition;
      }
    }
    ref
        .read(listeningHistoryProvider.notifier)
        .update(
          track: state.catalogTrack,
          session: _playGeneration,
          audible: audible,
        );
    if (audible && _recordedGeneration != _playGeneration) {
      _recordedGeneration = _playGeneration;
      final track = state.catalogTrack!;
      state = state.copyWith(
        recentTracks: [
          track,
          ...state.recentTracks.where((item) => item.key != track.key),
        ].take(200).toList(),
      );
      _saveLibrary();
    }
    if (processing == AudioProcessingState.error) {
      unawaited(
        _recoverPlaybackFailure(
          PlaybackEngineFailure(snapshot.errorMessage ?? '音频加载失败，请重试'),
          _playGeneration,
          state.playbackPosition ?? Duration(seconds: state.progress),
        ),
      );
      return;
    }
    if (processing == AudioProcessingState.completed) {
      if (_roomId != null) {
        state = state.copyWith(
          isPlaying: false,
          progress: snapshot.updatePosition.inSeconds,
          playbackPosition: snapshot.updatePosition,
        );
        return;
      }
      if (_completedGeneration == _playGeneration) return;
      _completedGeneration = _playGeneration;
      _autoNext();
      return;
    }
    state = state.copyWith(
      isPlaying:
          snapshot.playing &&
          processing != AudioProcessingState.idle &&
          processing != AudioProcessingState.error &&
          processing != AudioProcessingState.completed,
      isLoading:
          processing == AudioProcessingState.loading ||
          processing == AudioProcessingState.buffering,
      playbackError: processing == AudioProcessingState.error
          ? snapshot.errorMessage ?? '音频加载失败，请重试'
          : null,
      progress: snapshot.updatePosition.inSeconds,
      playbackPosition: snapshot.updatePosition,
    );
    if (audible) _maybePrefetch();
  }

  void _leaveCatalogPlayback() {
    _ensurePrefetch().invalidate();
    _stopListening();
    ++_playGeneration;
    _pendingCatalogGeneration = null;
    _lyricsCancellation?.cancel();
    _lyricsCancellation = null;
    _commentsCancellation?.cancel();
    _commentsCancellation = null;
    if (state.catalogTrack != null) {
      unawaited(ref.read(audioPlaybackServiceProvider).stop());
      state = state.copyWith(
        clearCatalogTrack: true,
        clearResourceTrack: true,
        clearPlaybackDuration: true,
        playbackPosition: Duration.zero,
        clearPlaybackError: true,
        isLoading: false,
        clearLyrics: true,
        clearComments: true,
      );
    }
  }

  Future<void> retryLyrics() async {
    final track = state.catalogTrack;
    if (track == null || state.lyricsLoading) return;
    await _loadLyrics(track, _playGeneration, forceRefresh: true);
  }

  Future<void> loadComments({
    CommentSort? sort,
    bool forceRefresh = false,
  }) async {
    final track = state.catalogTrack;
    final selectedSort = sort ?? state.commentsSort;
    if (track == null ||
        (state.commentsLoading && selectedSort == state.commentsSort)) {
      return;
    }
    await _loadComments(
      track,
      _playGeneration,
      sort: selectedSort,
      forceRefresh: forceRefresh,
    );
  }

  Future<void> _loadLyrics(
    Track track,
    int generation, {
    bool forceRefresh = false,
  }) async {
    _lyricsCancellation?.cancel();
    final cancellation = _lyricsCancellation = CancellationSignal();
    state = state.copyWith(lyricsLoading: true, clearLyrics: true);
    final scope = RequestScope(
      requestId: 'player-lyrics-$generation',
      generation: generation,
      deadline: DateTime.now().toUtc().add(const Duration(seconds: 12)),
      cancellation: cancellation,
      forceRefresh: forceRefresh,
    );
    try {
      final lyrics = await (() async {
        final local = await _loadLocalLyrics(track, cancellation);
        if (local != null || track.key.sourceCode == SourceCode.local) {
          return local;
        }
        if (_offlineOnly) return null;
        if (cancellation.isCancelled) return null;
        // A completed download may have been created before metadata finished
        // or may be missing its embedded lyrics. Keep the catalog loader as a
        // fallback so downloaded playback still shows lyrics when available.
        if (cancellation.isCancelled) return null;
        return ref.read(playerLyricsLoaderProvider)(
          state.resourceTrack ?? track,
          scope,
        );
      })().timeout(const Duration(seconds: 12));
      if (track.key.sourceCode != SourceCode.local &&
          ref.read(settingsProvider).autoCache) {
        final resourceCover = state.catalogTrack?.key == track.key
            ? state.resourceTrack?.coverUrl
            : null;
        unawaited(
          ref
              .read(audioFileCacheProvider)
              .updateMetadata(
                track,
                lyrics: lyrics,
                coverUrl: resourceCover ?? track.coverUrl,
              )
              .catchError((Object _) {}),
        );
      }
      if (!ref.mounted ||
          generation != _playGeneration ||
          state.catalogTrack?.key != track.key ||
          cancellation.isCancelled) {
        return;
      }
      state = state.copyWith(
        lyrics: lyrics == null
            ? null
            : LyricsDocument(
                trackKey: track.key,
                lines: lyrics.lines,
                translatedLines: lyrics.translatedLines,
                romanizedLines: lyrics.romanizedLines,
                sourceCode: lyrics.sourceCode,
                fetchedAt: lyrics.fetchedAt,
              ),
        lyricsLoading: false,
        clearLyrics: lyrics == null,
      );
    } on CatalogException catch (error) {
      _setLyricsError(generation, track, cancellation, error.error.message);
    } on TimeoutException {
      _setLyricsError(generation, track, cancellation, '歌词加载超时，请重试');
    } catch (_) {
      _setLyricsError(generation, track, cancellation, '歌词加载失败，请重试');
    } finally {
      cancellation.cancel();
      if (identical(_lyricsCancellation, cancellation)) {
        _lyricsCancellation = null;
      }
    }
  }

  Future<LyricsDocument?> _loadLocalLyrics(
    Track track,
    CancellationSignal cancellation,
  ) async {
    LyricsDocument? local;
    try {
      local = await ref
          .read(localMusicRepositoryProvider)
          .lyrics(track.key, const [], cancellation);
    } on FileSystemException {
      // Catalog songs without a completed download use the catalog loader.
      if (track.key.sourceCode == SourceCode.local) rethrow;
    }
    if (local != null) return local;
    return ref.read(audioFileCacheProvider).cachedLyrics(track.key);
  }

  void _setLyricsError(
    int generation,
    Track track,
    CancellationSignal cancellation,
    String message,
  ) {
    if (!ref.mounted ||
        generation != _playGeneration ||
        state.catalogTrack?.key != track.key ||
        cancellation.isCancelled) {
      return;
    }
    state = state.copyWith(lyricsLoading: false, lyricsError: message);
  }

  Future<void> _loadComments(
    Track track,
    int generation, {
    required CommentSort sort,
    bool forceRefresh = false,
  }) async {
    _commentsCancellation?.cancel();
    final cancellation = _commentsCancellation = CancellationSignal();
    state = state.copyWith(
      commentsLoading: true,
      clearComments: true,
      commentsSort: sort,
    );
    final scope = RequestScope(
      requestId: 'player-comments-$generation-${sort.name}',
      generation: generation,
      deadline: DateTime.now().toUtc().add(const Duration(seconds: 12)),
      cancellation: cancellation,
      forceRefresh: forceRefresh,
    );
    try {
      final comments = await ref
          .read(playerCommentsLoaderProvider)(
            state.resourceTrack ?? track,
            scope,
            sort,
          )
          .timeout(const Duration(seconds: 12));
      if (!ref.mounted ||
          generation != _playGeneration ||
          state.catalogTrack?.key != track.key ||
          cancellation.isCancelled) {
        return;
      }
      state = state.copyWith(
        comments: comments == null
            ? null
            : CommentsDocument(
                trackKey: track.key,
                items: comments.items,
                total: comments.total,
                sort: comments.sort,
                fetchedAt: comments.fetchedAt,
              ),
        commentsLoading: false,
        clearComments: comments == null,
      );
    } on CatalogException catch (error) {
      _setCommentsError(generation, track, cancellation, error.error.message);
    } on TimeoutException {
      _setCommentsError(generation, track, cancellation, '评论加载超时，请重试');
    } catch (_) {
      _setCommentsError(generation, track, cancellation, '评论加载失败，请重试');
    } finally {
      cancellation.cancel();
      if (identical(_commentsCancellation, cancellation)) {
        _commentsCancellation = null;
      }
    }
  }

  void _setCommentsError(
    int generation,
    Track track,
    CancellationSignal cancellation,
    String message,
  ) {
    if (!ref.mounted ||
        generation != _playGeneration ||
        state.catalogTrack?.key != track.key ||
        cancellation.isCancelled) {
      return;
    }
    state = state.copyWith(commentsLoading: false, commentsError: message);
  }

  void playQueue(
    List<PlaybackQueueItem> queue, {
    PlaybackQueueItem? startTrack,
  }) {
    if (_roomId != null) return;
    if (queue.isEmpty) return;
    _leaveCatalogPlayback();
    _queueChanged();
    final start = startTrack ?? queue.first;
    state = state.copyWith(
      currentTrack: start,
      queue: queue,
      catalogTracks: const {},
      isPlaying: true,
      progress: 0,
      playbackPosition: Duration.zero,
    );
  }

  /// Replace the library queue with canonical tracks and resolve the first one.
  void playLibraryQueue(List<Track> tracks) {
    if (_roomId != null || tracks.isEmpty) return;
    _queueChanged();
    final items = [for (final track in tracks) _catalogQueueItem(track)];
    state = state.copyWith(
      queue: items,
      catalogTracks: {
        for (var index = 0; index < items.length; index++)
          items[index].id: tracks[index],
      },
    );
    unawaited(playCatalogTrack(tracks.first));
  }

  void togglePlay() {
    if (_roomId != null) {
      _sendRoomControl(state.isPlaying ? 'room.pause' : 'room.play');
      return;
    }
    if (state.currentTrack == null) return;
    if (state.catalogTrack != null) {
      if (_pendingCatalogGeneration != null) return;
      if (state.isPlaying) {
        pause();
      } else {
        resume();
      }
      return;
    }
    state = state.copyWith(isPlaying: !state.isPlaying);
  }

  Future<void> pause() async {
    if (_roomId != null) {
      _sendRoomControl('room.pause');
      return;
    }
    final remote = _remoteOutput;
    if (remote != null) {
      ++_playGeneration;
      _pendingCatalogGeneration = null;
      await remote.pauseRemote();
      if (ref.mounted) {
        state = state.copyWith(isPlaying: false, isLoading: false);
      }
      return;
    }
    if (state.catalogTrack != null) {
      _ensurePrefetch().invalidate();
      _userPaused = true;
      _stopListening();
      if (_pendingCatalogGeneration != null) {
        ++_playGeneration;
        _pendingCatalogGeneration = null;
      }
      state = state.copyWith(isPlaying: false, isLoading: false);
      await ref.read(audioPlaybackServiceProvider).pause();
    } else {
      state = state.copyWith(isPlaying: false);
    }
  }

  Future<void> _acceptLocalControl(String action, Duration? position) async {
    if (!ref.mounted) return;
    switch (action) {
      case 'play':
        await resume();
      case 'pause':
        await pause();
      case 'seek':
        if (position != null) seekSeconds(position.inSeconds);
      case 'stop':
        if (_remoteOutput case final remote?) {
          await remote.stopPlayback();
          if (ref.mounted) state = state.copyWith(isPlaying: false);
          return;
        }
        if (_roomId != null) {
          _sendRoomControl('room.pause');
          return;
        }
        _userPaused = true;
        _ensurePrefetch().invalidate();
        ++_playGeneration;
        _pendingCatalogGeneration = null;
        _stopListening();
        state = state.copyWith(
          isPlaying: false,
          isLoading: false,
          progress: 0,
          playbackPosition: Duration.zero,
        );
        await ref.read(audioPlaybackServiceProvider).stop();
      case 'previous':
        prev();
      case 'next':
        next();
      case 'favorite':
      case 'favorite.add':
      case 'favorite.remove':
        final current = state.catalogTrack;
        final key = current?.key.toString() ?? state.currentTrack?.id;
        if (key == null) return;
        final selected = state.favorites.contains(key);
        if (action == 'favorite.add' && selected ||
            action == 'favorite.remove' && !selected) {
          return;
        }
        toggleFav(key, track: current);
    }
  }

  Future<void> resume() async {
    if (_roomId != null) {
      _sendRoomControl('room.play');
      return;
    }
    final remote = _remoteOutput;
    if (remote != null) {
      if (_pendingCatalogGeneration != null) return;
      if (state.playbackError != null) {
        await playCatalogTrack(state.catalogTrack!);
      } else {
        await remote.resumeRemote();
        if (ref.mounted) state = state.copyWith(isPlaying: true);
      }
      return;
    }
    if (state.currentTrack == null) return;
    _userPaused = false;
    if (state.catalogTrack != null) {
      if (_pendingCatalogGeneration != null) return;
      final service = ref.read(audioPlaybackServiceProvider);
      if (state.playbackError != null ||
          service.currentPlaybackState.processingState ==
              AudioProcessingState.error ||
          service.currentPlaybackState.processingState ==
              AudioProcessingState.idle) {
        unawaited(playCatalogTrack(state.catalogTrack!));
      } else {
        await service.resume();
      }
      return;
    }
    state = state.copyWith(isPlaying: true);
  }

  void next({bool loop = false}) {
    if (_roomId != null) {
      _sendRoomControl('next');
      return;
    }
    final queue = state.queue;
    if (queue.isEmpty) return;
    final index = state.currentIndex;
    if (index < 0) {
      playQueuedTrack(queue.first.id);
      return;
    }

    // Keep manual and automatic advancement consistent with the selected
    // playback mode. The loop flag is retained for the automatic list-loop
    // path, while the mode handles the user-facing next action.
    if (!loop) {
      switch (state.mode) {
        case PlaybackMode.singleLoop:
          _replayCurrent();
          return;
        case PlaybackMode.listLoop:
          loop = true;
        case PlaybackMode.shuffle:
          _playRandom();
          return;
        case PlaybackMode.sequence:
          break;
      }
    }

    final nextIndex = index + 1;
    if (nextIndex < queue.length) {
      final nextItem = queue[nextIndex];
      final nextCatalog = state.catalogTracks[nextItem.id];
      if (nextCatalog != null) {
        final preparation = _ensurePrefetch().takePreparedFor(nextCatalog);
        if (preparation != null) {
          unawaited(
            playCatalogTrack(
              nextCatalog,
              continuingFailureChain: true,
              prepared: preparation,
            ),
          );
        } else {
          _ensurePrefetch().invalidate();
          unawaited(playCatalogTrack(nextCatalog));
        }
      } else {
        playQueuedTrack(nextItem.id);
      }
    } else if (loop) {
      playQueuedTrack(queue.first.id);
    } else {
      if (state.catalogTrack != null) {
        unawaited(_acceptLocalControl('stop', null));
      }
      state = state.copyWith(
        isPlaying: false,
        progress: 0,
        playbackPosition: Duration.zero,
      );
    }
  }

  void prev() {
    if (_roomId != null) {
      _sendRoomControl('previous');
      return;
    }
    final queue = state.queue;
    if (queue.isEmpty) return;
    final index = state.currentIndex;
    if (index <= 0) {
      playQueuedTrack(queue.first.id);
      return;
    }
    playQueuedTrack(queue[index - 1].id);
  }

  void seekTo(double fraction) {
    final duration = state.duration;
    if (state.currentTrack == null ||
        duration == null ||
        !fraction.isFinite ||
        _pendingCatalogGeneration != null) {
      return;
    }
    final position = Duration(
      milliseconds: (duration.inMilliseconds * fraction.clamp(0.0, 1.0))
          .round(),
    );
    if (_roomId != null) {
      _sendRoomControl('room.seek', position);
      return;
    }
    if (state.catalogTrack != null) {
      _lastAudiblePosition = null;
      state = state.copyWith(
        progress: position.inSeconds,
        playbackPosition: position,
      );
      unawaited(
        (_remoteOutput?.seekRemote(position) ??
                ref.read(audioPlaybackServiceProvider).seek(position))
            .catchError((Object error) {
              if (ref.mounted) {
                state = state.copyWith(playbackError: error.toString());
              }
            }),
      );
      return;
    }
    state = state.copyWith(
      progress: position.inSeconds,
      playbackPosition: position,
    );
  }

  void seekSeconds(int seconds) {
    if (_roomId != null) {
      _sendRoomControl('room.seek', Duration(seconds: max(0, seconds)));
      return;
    }
    if (state.currentTrack == null || _pendingCatalogGeneration != null) return;
    final duration = state.duration;
    final bounded = duration == null
        ? max(0, seconds)
        : seconds.clamp(0, duration.inSeconds);
    if (state.catalogTrack != null) {
      _lastAudiblePosition = null;
      final position = Duration(seconds: bounded);
      state = state.copyWith(progress: bounded, playbackPosition: position);
      unawaited(
        (_remoteOutput?.seekRemote(position) ??
                ref.read(audioPlaybackServiceProvider).seek(position))
            .catchError((Object error) {
              if (ref.mounted) {
                state = state.copyWith(playbackError: error.toString());
              }
            }),
      );
      return;
    }
    state = state.copyWith(
      progress: bounded,
      playbackPosition: Duration(seconds: bounded),
    );
  }

  void cycleMode() {
    if (_roomId != null) return;
    const modes = PlaybackMode.values;
    final nextIndex = (modes.indexOf(state.mode) + 1) % modes.length;
    setMode(modes[nextIndex]);
  }

  void setMode(PlaybackMode mode) {
    if (_roomId != null) throw StateError('一起听期间暂不支持修改播放模式');
    if (state.mode == mode) return;
    _queueRevision++;
    _ensurePrefetch().invalidate();
    state = state.copyWith(mode: mode);
  }

  Future<void> setVolume(double volume) async {
    if (_remoteOutput != null) throw StateError('投屏期间暂不支持修改远程音量');
    if (!volume.isFinite || volume < 0 || volume > 1) {
      throw ArgumentError.value(volume, 'volume');
    }
    final bounded = volume.clamp(0.0, 1.0).toDouble();
    await ref
        .read(audioPlaybackServiceProvider)
        .setVolume(bounded)
        .timeout(const Duration(seconds: 5));
    if (ref.mounted) state = state.copyWith(volume: bounded);
  }

  /// Awaited transport command for callers that must report success or failure.
  Future<void> seekPosition(Duration position) async {
    if (state.currentTrack == null) throw StateError('当前没有正在播放的歌曲');
    if (_pendingCatalogGeneration != null) throw StateError('歌曲正在加载，请稍后再调整进度');
    final duration = state.duration;
    final bounded = position < Duration.zero
        ? Duration.zero
        : duration != null && position > duration
        ? duration
        : position;
    if (_roomId != null) {
      final control = _roomControl;
      if (control == null) throw StateError('一起听暂不支持调整进度');
      await control('room.seek', bounded).timeout(const Duration(seconds: 5));
      return;
    }
    final trackId = state.currentTrack!.id;
    final generation = _playGeneration;
    if (state.catalogTrack != null) {
      await (_remoteOutput?.seekRemote(bounded) ??
              ref.read(audioPlaybackServiceProvider).seek(bounded))
          .timeout(const Duration(seconds: 5));
    }
    if (ref.mounted &&
        generation == _playGeneration &&
        state.currentTrack?.id == trackId) {
      _lastAudiblePosition = null;
      state = state.copyWith(
        progress: bounded.inSeconds,
        playbackPosition: bounded,
      );
    }
  }

  bool _ratePending = false;
  Future<void> setRate(double rate) async {
    if (_remoteOutput != null) throw StateError('投屏暂不支持倍速');
    if (_roomId != null) return;
    if (_ratePending || ![0.5, 0.75, 1.0, 1.25, 1.5, 2.0].contains(rate)) {
      return;
    }
    _ratePending = true;
    try {
      if (state.catalogTrack != null) {
        await ref
            .read(audioPlaybackServiceProvider)
            .setSpeed(rate)
            .timeout(const Duration(seconds: 5));
      }
      if (ref.mounted) state = state.copyWith(rate: rate);
    } finally {
      _ratePending = false;
    }
  }

  Future<void> expireSleepTimer() async {
    if (_remoteOutput != null) {
      await pause();
      return;
    }
    _userPaused = true;
    int generation;
    // Invalidate an in-flight song resolve before stopping it.
    if (_pendingCatalogGeneration != null) {
      ++_playGeneration;
      generation = _playGeneration;
      _pendingCatalogGeneration = null;
      await ref
          .read(audioPlaybackServiceProvider)
          .stop()
          .timeout(const Duration(seconds: 5));
    } else if (state.catalogTrack != null) {
      generation = _playGeneration;
      await ref
          .read(audioPlaybackServiceProvider)
          .pause()
          .timeout(const Duration(seconds: 5));
    } else {
      generation = _playGeneration;
    }
    if (ref.mounted && generation == _playGeneration) {
      _stopListening();
      state = state.copyWith(isPlaying: false, isLoading: false);
    }
  }

  void toggleFav(String id, {Track? track}) {
    final set = Set<String>.of(state.favorites);
    final catalogTracks = Map<String, Track>.of(state.favoriteCatalogTracks);
    if (set.contains(id)) {
      set.remove(id);
      catalogTracks.remove(id);
    } else {
      set.add(id);
      final current = state.catalogTrack;
      final metadata =
          track ??
          (current != null && current.key.toString() == id ? current : null);
      if (metadata != null) catalogTracks[id] = metadata;
    }
    state = state.copyWith(
      favorites: set,
      favoriteCatalogTracks: catalogTracks,
    );
    try {
      final playback = ref.read(audioPlaybackServiceProvider);
      if (playback is ResourcePlaybackService &&
          state.catalogTrack?.key.toString() == id) {
        (playback as ResourcePlaybackService).setFavorite(set.contains(id));
      }
    } catch (_) {
      // Library-only tests and early startup can use the notifier without an
      // initialized audio handler; persistence of the favorite still applies.
    }
    _saveLibrary();
  }

  bool isFav(String id) => state.favorites.contains(id);

  void toggleFollow(String artistName) {
    final set = Set<String>.of(state.followedArtists);
    if (set.contains(artistName)) {
      set.remove(artistName);
    } else {
      set.add(artistName);
    }
    state = state.copyWith(followedArtists: set);
    _saveLibrary();
  }

  bool isFollowed(String artistName) =>
      state.followedArtists.contains(artistName);

  void toggleCollection(String id) {
    final set = Set<String>.of(state.savedCollections);
    if (set.contains(id)) {
      set.remove(id);
    } else {
      set.add(id);
    }
    state = state.copyWith(savedCollections: set);
    _saveLibrary();
  }

  bool isCollectionSaved(String id) => state.savedCollections.contains(id);

  /// 保存队列为自建歌单;名称为空或已存在时不重复创建,返回是否新建成功。
  bool createPlaylist(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty || state.createdPlaylists.contains(trimmed)) {
      return false;
    }
    state = state.copyWith(
      createdPlaylists: [...state.createdPlaylists, trimmed],
    );
    _saveLibrary();
    return true;
  }

  void removePlaylist(String name) {
    final next = state.createdPlaylists.where((item) => item != name).toList();
    if (next.length == state.createdPlaylists.length) return;
    state = state.copyWith(createdPlaylists: next);
    _saveLibrary();
  }

  void addToQueue(PlaybackQueueItem track) {
    if (state.queue.any((t) => t.id == track.id)) return;
    _queueChanged();
    state = state.copyWith(queue: [...state.queue, track]);
  }

  void removeFromQueue(String id) {
    if (_roomId != null) return;
    final current = state.currentTrack;
    final index = state.currentIndex;
    final newQueue = state.queue.where((t) => t.id != id).toList();
    if (newQueue.length == state.queue.length) return;
    _queueChanged();
    final catalogTracks = {...state.catalogTracks}..remove(id);
    state = state.copyWith(queue: newQueue, catalogTracks: catalogTracks);
    if (current != null && current.id == id) {
      if (newQueue.isEmpty) {
        _leaveCatalogPlayback();
        state = state.copyWith(
          clearCurrentTrack: true,
          isPlaying: false,
          progress: 0,
          playbackPosition: Duration.zero,
        );
      } else {
        playQueuedTrack(newQueue[index.clamp(0, newQueue.length - 1)].id);
      }
    }
  }

  void clearQueueKeepingCurrent() {
    if (_roomId != null) return;
    final current = state.currentTrack;
    if (current == null) {
      _queueChanged();
      state = state.copyWith(queue: const [], catalogTracks: const {});
      return;
    }
    _queueChanged();
    state = state.copyWith(
      queue: [current],
      catalogTracks: {current.id: ?state.catalogTrack},
    );
  }

  void playQueuedTrack(String id) {
    if (_roomId != null) return;
    final track = state.queue.where((t) => t.id == id).firstOrNull;
    if (track == null) return;
    final catalog = state.catalogTracks[id];
    if (catalog != null) {
      unawaited(playCatalogTrack(catalog, offlineOnly: _offlineOnly));
      return;
    }
    _leaveCatalogPlayback();
    state = state.copyWith(
      currentTrack: track,
      progress: 0,
      playbackPosition: Duration.zero,
      isPlaying: true,
    );
  }

  /// 用 [tracks] 整体替换当前播放队列,并从第一首开始播放。
  Future<void> playCatalogQueue(
    List<Track> tracks, {
    Track? startTrack,
    bool offlineOnly = false,
  }) async {
    if (_roomId != null) return;
    if (tracks.isEmpty) return;
    _queueChanged();
    final items = [for (final track in tracks) _catalogQueueItem(track)];
    state = state.copyWith(
      queue: items,
      catalogTracks: {
        for (var index = 0; index < items.length; index++)
          items[index].id: tracks[index],
      },
    );
    final start =
        startTrack != null && tracks.any((t) => t.key == startTrack.key)
        ? startTrack
        : tracks.first;
    if (!offlineOnly) {
      _ensurePrefetch().sync(
        queue: tracks,
        current: start,
        mode: _prefetchMode(state.mode),
        queueRevision: _queueRevision,
      );
      unawaited(_ensurePrefetch().warm());
    }
    await playCatalogTrack(start, offlineOnly: offlineOnly);
  }

  void playNext(PlaybackQueueItem track) {
    final current = state.currentTrack;
    if (current != null && current.id == track.id) return;
    final queue = List<PlaybackQueueItem>.of(state.queue);
    queue.removeWhere((t) => t.id == track.id);
    final currentIndex = queue.indexWhere((t) => t.id == current?.id);
    final insertIndex = currentIndex < 0 ? 0 : currentIndex + 1;
    queue.insert(insertIndex.clamp(0, queue.length), track);
    _queueChanged();
    state = state.copyWith(queue: queue);
  }

  void enqueueCatalogTrack(Track track) {
    final item = _catalogQueueItem(track);
    if (state.queue.any((value) => value.id == item.id)) return;
    _queueChanged();
    state = state.copyWith(
      catalogTracks: {...state.catalogTracks, item.id: track},
      queue: [...state.queue, item],
    );
    if (state.catalogTrack == null) {
      primeCatalogTracks([track]);
    } else {
      _maybePrefetch();
    }
  }

  void playCatalogNext(Track track) {
    if (state.currentTrack == null) {
      unawaited(playCatalogTrack(track));
      return;
    }
    final item = _catalogQueueItem(track);
    state = state.copyWith(
      catalogTracks: {...state.catalogTracks, item.id: track},
    );
    playNext(item);
    _maybePrefetch();
  }

  PlaybackQueueItem _catalogQueueItem(Track track) =>
      PlaybackQueueItem(track: track, catalogTrack: track);
}

final class PlaybackEngineFailure implements Exception {
  const PlaybackEngineFailure(this.message);
  final String message;
}

String playbackFailureMessage(Object error) => switch (error) {
  OfflinePlaybackException() => '离线模式下没有可用的音频文件',
  PlaybackEngineFailure(:final message) => message,
  FileSystemException() => '本地音频已移动、被清理或不可读取，请刷新本地音乐',
  SourceException(error: AppError(code: ErrorCodes.noActiveSource)) =>
    '音源未激活，请到“音源与插件”开启已导入的音源后重试',
  SourceException(:final error) => error.message,
  CatalogException(:final error) => '无法获取曲目详情：${error.message}',
  TimeoutException() => '获取播放资源超时，请重试',
  PlayerException(:final code) => '音频加载失败（$code），请重试或更换音源',
  _ => '播放失败，请重试或更换音源',
};

String playbackFailurePhase(Object error) => switch (error) {
  OfflinePlaybackException() => 'playback.offline',
  PlaybackEngineFailure() => 'playback.audio',
  SourceException(error: AppError(code: ErrorCodes.noActiveSource)) =>
    'playback.noActiveSource',
  SourceException() => 'playback.resolve',
  CatalogException() => 'playback.metadata',
  PlayerException() => 'playback.audio',
  TimeoutException() => 'playback.timeout',
  _ => 'playback.start',
};

final playerProvider = NotifierProvider<PlayerNotifier, PlayerState>(
  PlayerNotifier.new,
);

typedef PlayerLyricsLoader = Future<LyricsDocument?> Function(
  Track track,
  RequestScope scope,
);

final playerLyricsLoaderProvider = Provider<PlayerLyricsLoader>(
  (ref) =>
      (_, _) async => null,
);

typedef PlayerCommentsLoader = Future<CommentsDocument?> Function(
  Track track,
  RequestScope scope,
  CommentSort sort,
);

final playerCommentsLoaderProvider = Provider<PlayerCommentsLoader>(
  (ref) =>
      (_, _, _) async => null,
);
