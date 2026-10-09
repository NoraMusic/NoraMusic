import 'dart:async';
import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:noramusic/features/player/data/audio_file_cache.dart';
import 'package:noramusic/features/player/application/audio_cache_providers.dart';
import 'package:noramusic/features/settings/presentation/settings_state.dart';
import 'package:audio_session/audio_session.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart';
import 'package:noramusic/data/catalog/catalog_providers.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/repositories/music_catalog_repository.dart';
import 'package:noramusic/domain/services/playback_track_metadata.dart';
import 'package:noramusic/domain/services/track_resolver.dart';
import 'package:noramusic/domain/services/source_switch_coordinator.dart';
import 'package:noramusic/domain/services/platform_request_scheduler.dart';
import 'package:noramusic/domain/services/source_diagnostics_service.dart';
import 'package:noramusic/features/library/application/local_music.dart';
import 'package:noramusic/features/sources/application/source_manager_providers.dart';
import 'package:noramusic/features/sources/application/source_diagnostics_providers.dart';
import 'package:noramusic/features/sources/application/source_switch_providers.dart';
import 'package:noramusic/features/settings/application/audio_effects_controller.dart';

const _mediaArtworkHeaders = <String, String>{
  'user-agent':
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/130.0.0.0 Safari/537.36',
};

/// The process-wide audio handler. It is created by [main] so Android can
/// reconnect to the same handler when the app is backgrounded.
final audioHandlerProvider = Provider<NoraAudioHandler>(
  (ref) => throw StateError('Audio handler has not been initialized'),
);

final audioPlaybackServiceProvider = Provider<PlaybackService>((ref) {
  final handler = ref.watch(audioHandlerProvider);
  final resolver = ref.watch(trackResolverProvider);
  handler.bindDiagnostics(ref.watch(sourceDiagnosticsProvider));
  handler.bindResolver(resolver);
  handler.bindCache(
    ref.watch(audioFileCacheProvider),
    () => ref.read(settingsProvider).autoCache,
  );
  final service = AudioPlaybackService(
    handler,
    ref.watch(musicCatalogRepositoryProvider),
    resolver: resolver,
    preferredQuality: () => ref.read(audioEffectsProvider).settings.quality,
    resolveLocal: ref.watch(localMusicRepositoryProvider).resolve,
    resolveDownloaded: ref
        .watch(localMusicRepositoryProvider)
        .resolveDownloaded,
    coordinator: ref.watch(sourceSwitchCoordinatorProvider),
    allowSwitch: () => ref.read(settingsProvider).autoSourceSwitchEnabled,
  );
  ref.onDispose(service.dispose);
  return service;
});

abstract interface class PlaybackService {
  PlaybackState get currentPlaybackState;
  Stream<PlaybackState> get playbackStates;
  MediaItem? get currentMediaItem;
  Stream<MediaItem?> get mediaItems;
  Future<void> play(
    Track track, {
    AudioQuality? preferred,
    bool offlineOnly = false,
  });
  Future<void> pause();
  Future<void> resume();
  Future<void> seek(Duration position);
  Future<void> stop();
  Future<void> setSpeed(double speed);
  Future<void> setVolume(double volume);
}

/// A resource prepared without touching the singleton audio engine. The
/// preparation can be handed to the foreground playback operation so URL
/// resolution and cache lookup are not repeated when the queue advances.
final class PlaybackPreparation {
  PlaybackPreparation({
    required this.originalTrack,
    required this.resourceTrack,
    this.localUri,
    this.resolvedResource,
    this.cacheLease,
  });

  final Track originalTrack;
  final Track resourceTrack;
  final Uri? localUri;
  final ResolvedTrackUrl? resolvedResource;
  AudioCacheLease? cacheLease;
  bool _released = false;

  AudioCacheLease? takeLease() {
    final lease = cacheLease;
    cacheLease = null;
    return lease;
  }

  void release() {
    if (_released) return;
    _released = true;
    cacheLease?.release();
    cacheLease = null;
  }
}

/// Optional capability implemented by the real playback service. Keeping it
/// separate from [PlaybackService] preserves lightweight test and catalog
/// playback doubles that do not need preloading.
abstract interface class PrefetchPlaybackService {
  Future<PlaybackPreparation?> prepareNext(
    Track track, {
    AudioQuality? preferred,
    CancellationSignal? cancellation,
  });

  Future<void> playPrepared(
    Track track,
    PlaybackPreparation preparation, {
    bool startPlaying = true,
  });
}

abstract interface class RoomAudioService {
  Future<void> prepareRoomTrack(Track track);
  void bindRoomControl(Future<void> Function(String, Duration?)? control);
}

final class PlaybackResourceEvent {
  const PlaybackResourceEvent(this.originalKey, this.generation, this.track);
  final SongKey originalKey;
  final int generation;
  final Track track;
}

final class PlaybackEngineEvent {
  const PlaybackEngineEvent(
    this.originalKey,
    this.generation,
    this.operation,
    this.state,
  );
  final SongKey originalKey;
  final int generation;
  final int operation;
  final PlaybackState state;
}

final class _DownloadedAsset {
  const _DownloadedAsset(this.uri);
  final Uri? uri;
}

final class _CachedAsset {
  const _CachedAsset(this.lease);
  final AudioCacheLease? lease;
}

final class _CancelledAsset {
  const _CancelledAsset();
}

final class _AssetLookup {
  const _AssetLookup({this.downloaded, this.cached});
  final Uri? downloaded;
  final AudioCacheLease? cached;
}

abstract interface class ResourcePlaybackService {
  Track? get currentResourceTrack;
  int get playbackGeneration;
  int get resourceOperation;
  Stream<PlaybackResourceEvent> get resourceEvents;
  Stream<PlaybackEngineEvent> get engineEvents;
  void bindLocalControl(Future<void> Function(String, Duration?)? control);
  void setFavorite(bool favorite);
  Future<void> recover(Object error, Duration position);
}

final class AudioPlaybackService
    implements
        PlaybackService,
        PrefetchPlaybackService,
        RoomAudioService,
        ResourcePlaybackService {
  AudioPlaybackService(
    this.handler,
    this.catalog, {
    this.resolver,
    this.preferredQuality,
    this.resolveLocal,
    this.resolveDownloaded,
    this.coordinator,
    this.allowSwitch,
  });

  final NoraAudioHandler handler;
  final MusicCatalogRepository catalog;
  final TrackResolver? resolver;
  final AudioQuality Function()? preferredQuality;
  final Future<Uri> Function(SongKey)? resolveLocal;
  final Future<Uri?> Function(Track)? resolveDownloaded;
  final SourceSwitchCoordinator? coordinator;
  final bool Function()? allowSwitch;
  CancellationSignal? _pending;
  int _generation = 0;
  bool _loading = false;
  bool _room = false;
  bool _paused = false;
  SourceSwitchSession? _session;
  final _resources = StreamController<PlaybackResourceEvent>.broadcast();
  @override
  Track? currentResourceTrack;
  @override
  int get playbackGeneration => _generation;
  @override
  int get resourceOperation => handler.operation;
  @override
  Stream<PlaybackResourceEvent> get resourceEvents => _resources.stream;
  @override
  Stream<PlaybackEngineEvent> get engineEvents => handler.engineEvents;

  void _publishResource(Track original, Track resource, int generation) {
    if (generation != _generation || _resources.isClosed) return;
    currentResourceTrack = resource;
    _resources.add(PlaybackResourceEvent(original.key, generation, resource));
  }

  Future<_AssetLookup> _lookupLocalAssets(
    Track track,
    AudioQuality? quality,
    CancellationSignal? cancellation,
  ) async {
    final downloadFuture = resolveDownloaded == null
        ? Future<Uri?>.value()
        : resolveDownloaded!(track)
              .timeout(const Duration(seconds: 5), onTimeout: () => null)
              .catchError((_) => null);
    final cacheFuture = handler.acquireCached(track, quality);
    final futures = <Future<Object>>[
      downloadFuture.then<Object>((uri) => _DownloadedAsset(uri)),
      cacheFuture.then<Object>((lease) => _CachedAsset(lease)),
    ];
    if (cancellation != null) {
      futures.add(
        cancellation.whenCancelled.then<Object>((_) => const _CancelledAsset()),
      );
    }
    final first = await Future.any(futures);
    if (first is _CancelledAsset) {
      unawaited(cacheFuture.then((lease) => lease?.release()));
      return const _AssetLookup();
    }
    if (first case _DownloadedAsset(:final uri)) {
      if (uri != null) {
        unawaited(cacheFuture.then((lease) => lease?.release()));
        return _AssetLookup(downloaded: uri);
      }
      return _AssetLookup(cached: await cacheFuture);
    }
    final lease = (first as _CachedAsset).lease;
    if (lease != null) {
      unawaited(downloadFuture);
      return _AssetLookup(cached: lease);
    }
    return _AssetLookup(downloaded: await downloadFuture);
  }

  @override
  PlaybackState get currentPlaybackState => handler.playbackState.value;
  @override
  Stream<PlaybackState> get playbackStates => handler.playbackState;
  @override
  MediaItem? get currentMediaItem => handler.mediaItem.value;
  @override
  Stream<MediaItem?> get mediaItems => handler.mediaItem;

  @override
  Future<void> play(
    Track track, {
    AudioQuality? preferred,
    bool offlineOnly = false,
  }) async {
    await _load(track, preferred: preferred, offlineOnly: offlineOnly);
  }

  @override
  Future<PlaybackPreparation?> prepareNext(
    Track track, {
    AudioQuality? preferred,
    CancellationSignal? cancellation,
  }) async {
    final signal = cancellation ?? CancellationSignal();
    try {
      final ceiling = preferredQuality?.call();
      final quality =
          preferred == null ||
              (ceiling != null && preferred.index > ceiling.index)
          ? ceiling
          : preferred;
      if (track.key.sourceCode != SourceCode.local) {
        final assets = await _lookupLocalAssets(track, quality, signal);
        if (assets.downloaded != null) {
          return PlaybackPreparation(
            originalTrack: track,
            resourceTrack: track,
            localUri: assets.downloaded,
          );
        }
        if (assets.cached != null) {
          return PlaybackPreparation(
            originalTrack: track,
            resourceTrack: track,
            localUri: assets.cached!.file.uri,
            cacheLease: assets.cached,
          );
        }
      }

      final switchCoordinator = coordinator;
      if (track.key.sourceCode != SourceCode.local &&
          switchCoordinator != null) {
        final session = switchCoordinator.session(
          track,
          allowSwitch: allowSwitch?.call() ?? false,
          cancellation: signal,
          preferred: quality,
          priority: RequestPriority.preload,
        );
        final resource = await session.run<ResolvedTrackResource>(
          (resource, _) async => resource,
        );
        final cached = await handler.acquireCached(
          resource.resourceTrack,
          quality,
        );
        if (cached != null) {
          return PlaybackPreparation(
            originalTrack: track,
            resourceTrack: resource.resourceTrack,
            localUri: cached.file.uri,
            cacheLease: cached,
          );
        }
        return PlaybackPreparation(
          originalTrack: track,
          resourceTrack: resource.resourceTrack,
          resolvedResource: resource.resolvedUrl,
        );
      }

      var playable = track;
      if (track.key.sourceCode != SourceCode.local &&
          track.providerPayload == null) {
        final scope = RequestScope(
          requestId: 'preload-detail-${track.key}',
          generation: 0,
          deadline: DateTime.now().toUtc().add(const Duration(seconds: 8)),
          cancellation: signal,
          priority: RequestPriority.preload,
        );
        playable = await playbackTrackMetadata(
          catalog,
          track,
          scope: scope,
        ).timeout(const Duration(seconds: 8));
      }
      if (track.key.sourceCode == SourceCode.local) {
        final uri =
            await (resolveLocal ??
                    (_) => Future<Uri>.error(
                      StateError('Local music repository unavailable'),
                    ))(track.key)
                .timeout(const Duration(seconds: 8));
        return PlaybackPreparation(
          originalTrack: track,
          resourceTrack: playable,
          localUri: uri,
        );
      }
      final resolved =
          await (resolver?.resolve(
                    playable,
                    preferred: quality,
                    cancellation: signal,
                  ) ??
                  Future<ResolvedTrackUrl>.error(
                    StateError('Track resolver has not been bound'),
                  ))
              .timeout(const Duration(seconds: 8));
      return PlaybackPreparation(
        originalTrack: track,
        resourceTrack: playable,
        resolvedResource: resolved,
      );
    } finally {
      if (cancellation == null) signal.cancel();
    }
  }

  @override
  Future<void> playPrepared(
    Track track,
    PlaybackPreparation preparation, {
    bool startPlaying = true,
  }) async {
    if (preparation.originalTrack.key != track.key) {
      preparation.release();
      throw ArgumentError('Prepared resource does not belong to this track');
    }
    await _load(track, startPlaying: startPlaying, prepared: preparation);
  }

  @override
  Future<void> prepareRoomTrack(Track track) =>
      _load(track, startPlaying: false);

  @override
  void bindRoomControl(Future<void> Function(String, Duration?)? control) {
    handler.roomControl = control;
  }

  @override
  void bindLocalControl(Future<void> Function(String, Duration?)? control) {
    handler.localControl = control;
  }

  @override
  void setFavorite(bool favorite) => handler.setFavorite(favorite);

  Future<void> _load(
    Track track, {
    AudioQuality? preferred,
    bool startPlaying = true,
    PlaybackPreparation? prepared,
    bool offlineOnly = false,
  }) async {
    _pending?.cancel();
    final generation = ++_generation;
    final cancellation = _pending = CancellationSignal();
    _loading = true;
    _paused = false;
    _room = !startPlaying;
    _session = null;
    currentResourceTrack = null;
    try {
      // Search results and persisted history may omit artwork even though the
      // catalog can resolve it by SongKey. Start that lookup alongside the
      // player handoff so the media session receives a real cover URI instead
      // of falling back to the application icon.
      final mediaTrackFuture = _trackWithArtwork(
        track,
        cancellation: cancellation,
        generation: generation,
      );
      await handler.localStop();
      if (cancellation.isCancelled || generation != _generation) {
        prepared?.release();
        return;
      }
      final mediaTrack = await mediaTrackFuture;
      var playable = mediaTrack;
      final ceiling = preferredQuality?.call();
      final quality =
          preferred == null ||
              (ceiling != null && preferred.index > ceiling.index)
          ? ceiling
          : preferred;
      if (prepared != null) {
        var handedOff = false;
        try {
          final lease = prepared.takeLease();
          await handler.playTrack(
            prepared.resourceTrack,
            preferred: quality,
            localUri: prepared.localUri,
            resolvedResource: prepared.resolvedResource,
            cacheLease: lease,
            cancellation: cancellation,
            startPlaying: startPlaying,
            originalTrack: mediaTrack,
            generation: generation,
          );
          handedOff = true;
          _publishResource(track, prepared.resourceTrack, generation);
          return;
        } finally {
          if (!handedOff) prepared.release();
        }
      }
      _AssetLookup? assets;
      if (track.key.sourceCode != SourceCode.local) {
        assets = await _lookupLocalAssets(track, quality, cancellation);
        if (cancellation.isCancelled || generation != _generation) {
          assets.cached?.release();
          return;
        }
        if (assets.downloaded != null) {
          await handler.playTrack(
            mediaTrack,
            preferred: quality,
            localUri: assets.downloaded,
            cancellation: cancellation,
            startPlaying: startPlaying,
            generation: generation,
          );
          _publishResource(track, track, generation);
          return;
        }
      }
      final session = _session =
          !offlineOnly &&
              track.key.sourceCode != SourceCode.local &&
              coordinator != null
          ? coordinator!.session(
              mediaTrack,
              allowSwitch: allowSwitch?.call() ?? false,
              cancellation: cancellation,
              preferred: quality,
              forceOriginal: !startPlaying,
            )
          : null;
      final cached = assets?.cached;
      if (cached != null) {
        try {
          await handler.playTrack(
            mediaTrack,
            preferred: quality,
            localUri: cached.file.uri,
            cancellation: cancellation,
            cacheLease: cached,
            startPlaying: startPlaying,
            generation: generation,
          );
          _publishResource(track, track, generation);
          return;
        } catch (_) {
          if (cancellation.isCancelled || generation != _generation) return;
          // A damaged cached file must not disable online resolution.
        }
      }
      if (offlineOnly && track.key.sourceCode != SourceCode.local) {
        cached?.release();
        throw const OfflinePlaybackException();
      }
      if (session != null) {
        // A successful match may already have verified offline audio.
        final mapped = session.allowSwitch && mediaTrack.requiresSourceMatching
            ? coordinator!.matches.get(mediaTrack)
            : null;
        if (mapped != null) {
          final lease = await handler.acquireCached(mapped, quality);
          if (cancellation.isCancelled || generation != _generation) {
            lease?.release();
            return;
          }
          if (lease != null) {
            try {
              await handler.playTrack(
                mapped,
                originalTrack: mediaTrack,
                localUri: lease.file.uri,
                cacheLease: lease,
                cancellation: cancellation,
                startPlaying: startPlaying,
                generation: generation,
              );
              _publishResource(track, mapped, generation);
              return;
            } catch (_) {
              if (cancellation.isCancelled || generation != _generation) return;
            }
          }
        }
        await _playSession(session, generation, startPlaying: startPlaying);
        return;
      }
      if (track.key.sourceCode != SourceCode.local &&
          track.providerPayload == null) {
        final scope = RequestScope(
          requestId: 'playback-detail-$generation',
          generation: generation,
          deadline: DateTime.now().toUtc().add(const Duration(seconds: 12)),
          cancellation: cancellation,
        );
        playable = await playbackTrackMetadata(
          catalog,
          mediaTrack,
          scope: scope,
        ).timeout(const Duration(seconds: 12));
      }
      if (playable.coverUrl == null && mediaTrack.coverUrl != null) {
        playable = playable.withCoverUrl(mediaTrack.coverUrl);
      }
      if (cancellation.isCancelled || generation != _generation) return;
      final localUri = track.key.sourceCode == SourceCode.local
          ? await (resolveLocal ??
                    (_) => Future<Uri>.error(
                      StateError('Local music repository unavailable'),
                    ))(track.key)
                .timeout(const Duration(seconds: 20))
          : null;
      if (cancellation.isCancelled || generation != _generation) return;
      await handler.playTrack(
        playable,
        preferred: quality,
        localUri: localUri,
        cancellation: cancellation,
        startPlaying: startPlaying,
        originalTrack: mediaTrack,
        generation: generation,
      );
      _publishResource(track, playable, generation);
    } finally {
      if (generation == _generation) _loading = false;
    }
  }

  Future<Track> _trackWithArtwork(
    Track track, {
    required CancellationSignal cancellation,
    required int generation,
  }) async {
    if (track.coverUrl != null || track.key.sourceCode == SourceCode.local) {
      return track;
    }
    final scope = RequestScope(
      requestId: 'playback-cover-$generation',
      generation: generation,
      deadline: DateTime.now().toUtc().add(const Duration(seconds: 6)),
      cancellation: cancellation,
      priority: RequestPriority.metadata,
    );
    try {
      final cover = await catalog
          .cover(track, scope: scope)
          .timeout(const Duration(seconds: 6));
      if (cover != null && !cancellation.isCancelled) {
        return track.withCoverUrl(cover.uri);
      }
    } catch (_) {
      // Artwork is optional; playback should continue when a provider has no
      // cover or its cover endpoint is temporarily unavailable.
    }
    return track;
  }

  Future<void> _playSession(
    SourceSwitchSession session,
    int generation, {
    bool startPlaying = true,
    Duration position = Duration.zero,
  }) async {
    await session.run<void>((resource, scope) async {
      try {
        var selected = resource.resolvedUrl;
        while (true) {
          try {
            await handler.playTrack(
              resource.resourceTrack,
              originalTrack: resource.originalTrack,
              resolvedResource: selected,
              cancellation: scope.cancellation,
              startPlaying: false,
              generation: generation,
            );
            session.current = ResolvedTrackResource(
              originalTrack: resource.originalTrack,
              resourceTrack: resource.resourceTrack,
              resolvedUrl: selected,
            );
            break;
          } catch (_) {
            if (scope.isCancelled || generation != _generation) rethrow;
            final declared =
                coordinator
                    ?.resolver
                    .runtime
                    .active
                    .capabilities[selected.platform]
                    ?.qualities ??
                const <String>{};
            final lower = TrackResolver.nextLowerQuality(
              selected.quality,
              declared,
            );
            if (lower == null) rethrow;
            await handler.localStop();
            final downgraded = await coordinator!.resolver.reResolve(
              resource.resourceTrack,
              preferred: lower,
              cancellation: scope.cancellation,
            );
            if (TrackResolver.qualityRank(downgraded.quality) >=
                TrackResolver.qualityRank(selected.quality)) {
              rethrow;
            }
            selected = downgraded;
          }
        }
        if (scope.isCancelled) throw requestFailure('Cancelled');
        session.check();
        if (generation != _generation) throw requestFailure('Cancelled');
        final duration = handler.mediaItem.value?.duration;
        if (position > Duration.zero) {
          await handler.localSeek(
            duration != null && position > duration ? duration : position,
          );
        }
        if (scope.isCancelled) throw requestFailure('Cancelled');
        session.check();
        if (generation != _generation) throw requestFailure('Cancelled');
        _publishResource(
          resource.originalTrack,
          resource.resourceTrack,
          generation,
        );
        if (startPlaying && !_paused) {
          unawaited(handler.localPlay().catchError((Object _) {}));
        }
      } catch (_) {
        if (generation == _generation && !scope.isCancelled) {
          await handler.localStop();
        }
        rethrow;
      }
    });
  }

  @override
  Future<void> recover(Object error, Duration position) async {
    final session = _session;
    if (_room || _paused || session == null || _loading) throw error;
    final generation = _generation;
    session.check();
    final current = session.current;
    if (current != null) {
      final declared =
          coordinator
              ?.resolver
              .runtime
              .active
              .capabilities[current.resolvedUrl.platform]
              ?.qualities ??
          const <String>{};
      final lower = TrackResolver.nextLowerQuality(
        current.resolvedUrl.quality,
        declared,
      );
      if (lower != null) {
        session.preferred = lower;
        session.attemptedPlatforms.remove(current.resolvedUrl.platform);
      }
    }
    session.rejectCurrent(error);
    _loading = true;
    try {
      await _playSession(session, generation, position: position);
    } finally {
      if (generation == _generation) _loading = false;
    }
  }

  @override
  Future<void> pause() {
    _paused = true;
    if (_loading) return stop();
    return handler.localPause();
  }

  @override
  Future<void> resume() {
    _paused = false;
    return handler.localPlay();
  }

  @override
  Future<void> seek(Duration position) => handler.localSeek(position);
  @override
  Future<void> setSpeed(double speed) => handler.setSpeed(speed);
  @override
  Future<void> setVolume(double volume) => handler.setVolume(volume);
  @override
  Future<void> stop() {
    ++_generation;
    _pending?.cancel();
    _pending = null;
    _session = null;
    _loading = false;
    _paused = true;
    return handler.localStop();
  }

  void dispose() {
    _pending?.cancel();
    handler.localControl = null;
    unawaited(_resources.close());
  }
}

final class OfflinePlaybackException implements Exception {
  const OfflinePlaybackException();
}

/// just_audio adapter used by both the Flutter UI and Android media controls.
final class NoraAudioHandler extends BaseAudioHandler with QueueHandler {
  Future<void> Function(String, Duration?)? roomControl;
  Future<void> Function(String, Duration?)? localControl;
  NoraAudioHandler({AudioPlayer? player}) : _player = player ?? AudioPlayer() {
    ratingStyle.add(RatingStyle.heart);
    _subscriptions.addAll([
      _player.positionStream.listen((position) {
        _position = position;
        _publishState();
      }),
      _player.durationStream.listen((_) {
        // Use the current engine snapshot, not a queued previous duration.
        if (_trackLoaded) _updateMediaDuration(_player.duration);
        _publishState();
      }),
      _player.playerStateStream.listen(_onPlayerState),
      _player.playbackEventStream.listen((_) => _publishState()),
      _player.errorStream.listen((error) {
        if (!_trackLoaded) return;
        _playbackError = '音频加载失败（${error.code}），请重试或更换音源';
        _emitState(
          playbackState.value.copyWith(
            processingState: AudioProcessingState.error,
            playing: false,
            errorMessage: _playbackError,
          ),
        );
      }),
    ]);
  }

  SourceDiagnosticsService? _diagnostics;
  Stopwatch? _loadElapsed;
  bool _readyLogged = false;
  bool _playingLogged = false;

  void bindDiagnostics(SourceDiagnosticsService diagnostics) {
    _diagnostics = diagnostics;
  }

  void _diagnostic(String message, {String details = '', int? elapsedMs}) {
    _diagnostics?.record(
      '播放器',
      message,
      elapsedMs: elapsedMs ?? _loadElapsed?.elapsedMilliseconds,
      details: details,
    );
  }

  void _onPlayerState(PlayerState state) {
    _publishState();
    final elapsed = _loadElapsed?.elapsedMilliseconds;
    if (state.processingState == ProcessingState.ready && !_readyLogged) {
      _readyLogged = true;
      _diagnostic('player ready', elapsedMs: elapsed);
    }
    if (state.playing && !_playingLogged) {
      _playingLogged = true;
      _diagnostic('player playing', elapsedMs: elapsed);
    }
  }

  final AudioPlayer _player;
  final _engineEvents = StreamController<PlaybackEngineEvent>.broadcast();
  Stream<PlaybackEngineEvent> get engineEvents => _engineEvents.stream;
  SongKey? _originalKey;
  int? _playbackGeneration;

  void _emitState(PlaybackState state) {
    playbackState.add(state);
    final key = _originalKey;
    final generation = _playbackGeneration;
    if (key != null && generation != null && !_engineEvents.isClosed) {
      _engineEvents.add(
        PlaybackEngineEvent(key, generation, _operation, state),
      );
    }
  }

  Stream<int?> get audioSessionIds => _player.androidAudioSessionIdStream;
  final _subscriptions = <StreamSubscription<Object?>>[];
  TrackResolver? _resolver;
  AudioFileCache? _cache;
  bool Function()? _autoCache;
  CachingAudioSource? _cacheSource;
  AudioCacheLease? _cacheLease;
  void bindCache(AudioFileCache cache, bool Function() enabled) {
    _cache = cache;
    _autoCache = enabled;
  }

  Future<AudioCacheLease?> acquireCached(
    Track track,
    AudioQuality? quality,
  ) async {
    try {
      return await _cache?.acquire(track, quality);
    } catch (_) {
      return null;
    }
  }

  (CachingAudioSource?, AudioCacheLease?) _takeCache() {
    final taken = (_cacheSource, _cacheLease);
    _cacheSource = null;
    _cacheLease = null;
    return taken;
  }

  Future<void> _releaseTaken(
    (CachingAudioSource?, AudioCacheLease?) taken,
  ) async {
    taken.$2?.release();
    try {
      await taken.$1?.close();
    } catch (_) {
      /* Switching must remain possible. */
    }
  }

  Future<void> _releaseCache() => _releaseTaken(_takeCache());

  Duration _position = Duration.zero;
  int _operation = 0;
  int get operation => _operation;
  String? _playbackError;
  bool _trackLoaded = false;
  bool _favorite = false;
  CancellationSignal? _resolutionCancellation;

  void setFavorite(bool favorite) {
    if (_favorite == favorite) return;
    _favorite = favorite;
    final item = mediaItem.value;
    if (item != null) {
      mediaItem.add(item.copyWith(rating: Rating.newHeartRating(favorite)));
    }
    _publishState();
  }

  void bindResolver(TrackResolver resolver) {
    _resolver = resolver;
  }

  Future<void> configureSession() async {
    final session = await AudioSession.instance;
    await session.configure(const AudioSessionConfiguration.music());
  }

  Future<void> playTrack(
    Track track, {
    AudioQuality? preferred,
    Uri? localUri,
    CancellationSignal? cancellation,
    AudioCacheLease? cacheLease,
    bool startPlaying = true,
    Track? originalTrack,
    ResolvedTrackUrl? resolvedResource,
    int? generation,
  }) async {
    final resolver = _resolver;
    if (localUri == null && resolver == null && resolvedResource == null) {
      throw StateError('Track resolver has not been bound');
    }
    final operation = ++_operation;
    _originalKey = (originalTrack ?? track).key;
    _playbackGeneration = generation;
    _resolutionCancellation?.cancel();
    final resolutionCancellation = _resolutionCancellation =
        cancellation ?? CancellationSignal();
    _playbackError = null;
    _trackLoaded = false;
    if (cancellation != null) {
      unawaited(
        cancellation.whenCancelled.then((_) {
          if (operation == _operation && !_trackLoaded) {
            ++_operation;
            unawaited(_player.stop().catchError((Object _) {}));
          }
        }),
      );
    }
    mediaItem.add(null);
    final Uri uri;
    ResolvedTrackUrl? resolved;
    final previousCache = _takeCache();
    try {
      await _player.stop();
      await _releaseTaken(previousCache);
      if (operation != _operation) {
        cacheLease?.release();
        return;
      }
      final lease =
          cacheLease ??
          (localUri == null ? null : await _cache?.acquireFile(localUri));
      if (operation != _operation) {
        lease?.release();
        return;
      }
      _cacheLease = lease;
      if (localUri != null) {
        uri = localUri;
      } else {
        resolved =
            resolvedResource ??
            await resolver!.resolve(
              track,
              preferred: preferred,
              cancellation: resolutionCancellation,
            );
        uri = Uri.parse(resolved.url);
      }
    } finally {
      if (identical(_resolutionCancellation, resolutionCancellation)) {
        _resolutionCancellation = null;
      }
      if (cancellation == null) resolutionCancellation.cancel();
    }
    if (operation != _operation) return;
    if (localUri != null &&
        (!uri.isScheme('file') || !await File.fromUri(uri).exists())) {
      await _releaseCache();
      throw FileSystemException('本地音频已移动或被清理');
    }
    if (operation != _operation) return;

    _position = Duration.zero;
    final original = originalTrack ?? track;
    final item = MediaItem(
      id: original.key.toString(),
      title: original.title,
      artist: original.artists.map((artist) => artist.name).join(' / '),
      album: original.album?.title,
      duration: track.duration,
      artUri: track.coverUrl ?? original.coverUrl,
      artHeaders: track.coverUrl == null && original.coverUrl == null
          ? null
          : _mediaArtworkHeaders,
      rating: Rating.newHeartRating(_favorite),
      extras: {
        'resourceKey': track.key.toString(),
        'playbackGeneration': ?generation,
      },
    );
    mediaItem.add(item);
    // Publish the media session as soon as its identity is known. Some
    // Android versions create the notification/lock-screen card from the
    // first coherent media item + playback state pair; waiting for the
    // ExoPlayer source callback can leave that card absent while a source is
    // resolving or buffering.
    _publishState();
    try {
      final cache = _cache;
      final AudioSource source;
      if (resolved != null &&
          cache != null &&
          _autoCache?.call() == true &&
          !uri.path.toLowerCase().endsWith('.m3u8') &&
          !uri.path.toLowerCase().endsWith('.mpd')) {
        source = _cacheSource = cache.source(
          track,
          resolved,
          originalTrack: original,
        );
      } else {
        source = AudioSource.uri(uri);
      }
      Duration? duration;
      _loadElapsed = Stopwatch()..start();
      _readyLogged = false;
      _playingLogged = false;
      _diagnostic(
        'setAudioSource 开始',
        details:
            'source=${source is CachingAudioSource ? 'cache' : 'uri'}; preload=${source is! CachingAudioSource || !startPlaying}',
      );
      // Let ExoPlayer start consuming the spool immediately for the first
      // play. A preload would wait for media probing before play() is called;
      // room/prepared playback keeps preload enabled so it can become ready.
      final preload = source is! CachingAudioSource || !startPlaying;
      try {
        duration = await _player
            .setAudioSource(source, preload: preload)
            .timeout(const Duration(seconds: 15));
        _diagnostic('setAudioSource 结束', details: 'result=success');
      } catch (error) {
        _diagnostic('setAudioSource 结束', details: 'result=failure');
        if (operation != _operation ||
            source is! CachingAudioSource ||
            !_isStreamSourceCompatibilityError(error)) {
          rethrow;
        }
        await _releaseCache();
        _playbackError = null;
        _diagnostic('自定义音源兼容性回退', details: 'source=uri');
        _diagnostic(
          'setAudioSource 开始',
          details: 'source=uri; fallback=true; preload=$startPlaying',
        );
        try {
          duration = await _player
              .setAudioSource(AudioSource.uri(uri), preload: startPlaying)
              .timeout(const Duration(seconds: 15));
          _diagnostic('setAudioSource 结束', details: 'result=success');
        } catch (_) {
          _diagnostic('setAudioSource 结束', details: 'result=failure');
          rethrow;
        }
      }
      if (operation != _operation) return;
      _trackLoaded = true;
      _updateMediaDuration(duration ?? _player.duration);
      if (startPlaying) {
        unawaited(
          _player.play().catchError((Object error) {
            if (operation != _operation) return;
            _playbackError = error is PlayerException
                ? '音频播放失败（${error.code}），请重试或更换音源'
                : '音频播放失败，请重试或更换音源';
            _publishState();
          }),
        );
      }
    } catch (_) {
      if (operation == _operation) {
        final previousCache = _takeCache();
        await _player.stop();
        await _releaseTaken(previousCache);
        rethrow;
      }
    }
  }

  bool _isStreamSourceCompatibilityError(Object error) {
    if (error is! PlayerException) return false;
    final message = error.message?.toLowerCase() ?? '';
    return message.contains('streamaudiosource') ||
        message.contains('custom stream audio source');
  }

  @override
  Future<void> play() async {
    final room = roomControl;
    if (room != null) {
      await room('room.play', null);
      return;
    }
    final control = localControl;
    if (control != null) {
      await control('play', null);
      // The Flutter state controller normally resumes the engine through
      // this callback. Keep the media-session command self-healing when the
      // controller has been recreated or is temporarily out of sync while
      // the current source is still loaded.
      if (_trackLoaded && !_player.playing) await localPlay();
      return;
    }
    await localPlay();
  }

  Future<void> localPlay() async {
    if (!_trackLoaded) return;
    final operation = _operation;
    // just_audio completes play() only when playback ends, pauses or stops.
    // A control command must finish after dispatch, otherwise the system play
    // fallback above can resume the engine again after the next user pause.
    unawaited(
      _player.play().catchError((Object error) {
        if (operation != _operation) return;
        _playbackError = '音频播放失败，请重试或更换音源';
        _publishState();
      }),
    );
  }

  @override
  Future<void> pause() async {
    final room = roomControl;
    if (room != null) {
      await room('room.pause', null);
      return;
    }
    final control = localControl;
    if (control != null) {
      await control('pause', null);
      return;
    }
    await localPause();
  }

  Future<void> localPause() => _player.pause();

  @override
  Future<void> seek(Duration position) =>
      roomControl?.call('room.seek', position) ??
      localControl?.call('seek', position) ??
      localSeek(position);

  Future<void> localSeek(Duration position) => _player.seek(position);

  @override
  Future<void> stop() => localControl?.call('stop', null) ?? localStop();

  @override
  Future<void> skipToPrevious() async {
    final control = localControl;
    if (control != null) {
      await control('previous', null);
      return;
    }
    await super.skipToPrevious();
  }

  @override
  Future<void> skipToNext() async {
    final control = localControl;
    if (control != null) {
      await control('next', null);
      return;
    }
    await super.skipToNext();
  }

  @override
  Future<void> fastForward() async {
    // audio_service renders a fast-forward control as a native notification
    // action on Android 12 and below, and as a media-session custom slot on
    // Android 13+. NoraMusic does not expose fast-forward, so this compatible
    // action is used for the favorite button on every Android generation.
    await _requestFavorite('favorite', null);
  }

  @override
  Future<dynamic> customAction(
    String name, [
    Map<String, dynamic>? extras,
  ]) async {
    if (name == 'favorite') {
      await _requestFavorite('favorite', extras);
      return null;
    }
    return super.customAction(name, extras);
  }

  @override
  Future<void> setRating(Rating rating, [Map<String, dynamic>? extras]) async {
    if (!rating.isRated() || rating.getRatingStyle() != RatingStyle.heart) {
      return;
    }
    await _requestFavorite(
      rating.hasHeart() ? 'favorite.add' : 'favorite.remove',
      extras,
    );
  }

  Future<void> _requestFavorite(
    String action,
    Map<String, dynamic>? extras,
  ) async {
    final item = mediaItem.value;
    final control = localControl;
    if (item == null || control == null) return;
    // A notification created for the previous song must not favorite the new one.
    final requestedId = extras?['mediaId'];
    if (requestedId != null && requestedId != item.id) return;
    // The library is authoritative; it publishes the resulting state via
    // setFavorite. Do not flip a second, optimistic copy in the audio handler.
    await control(action, null);
  }

  Future<void> localStop() async {
    ++_operation;
    _playbackError = null;
    _resolutionCancellation?.cancel();
    _resolutionCancellation = null;
    _trackLoaded = false;
    final previousCache = _takeCache();
    await _player.stop();
    await _releaseTaken(previousCache);
    _position = Duration.zero;
    _publishState();
  }

  @override
  Future<void> setSpeed(double speed) => _player.setSpeed(speed);

  Future<void> setVolume(double volume) =>
      _player.setVolume(volume.clamp(0.0, 1.0).toDouble());

  void _updateMediaDuration(Duration? duration) {
    final item = mediaItem.value;
    if (item == null || duration == null || duration <= Duration.zero) return;
    if (item.duration != duration) {
      mediaItem.add(item.copyWith(duration: duration));
    }
  }

  void _publishState() {
    if (_playbackError case final message?) {
      _emitState(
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
    _emitState(
      PlaybackState(
        controls: [
          MediaControl(
            androidIcon: _favorite
                ? 'drawable/ic_favorite'
                : 'drawable/ic_favorite_border',
            label: _favorite ? '取消收藏' : '收藏歌曲',
            action: MediaAction.fastForward,
          ),
          MediaControl.skipToPrevious,
          // audio_service maps a play action to KEYCODE_MUTE on Android.
          // Some devices discard it before it reaches the media session.
          // Keep the state-specific icon, but dispatch the standard toggle key.
          (_player.playing ? MediaControl.pause : MediaControl.play).copyWith(
            action: MediaAction.playPause,
          ),
          MediaControl.skipToNext,
        ],
        systemActions: const {
          MediaAction.skipToPrevious,
          MediaAction.skipToNext,
          MediaAction.seek,
          MediaAction.seekForward,
          MediaAction.seekBackward,
        },
        androidCompactActionIndices: const [0, 1, 2],
        processingState: processing,
        playing: _player.playing,
        updatePosition: _position,
        bufferedPosition: _player.bufferedPosition,
        speed: _player.speed,
        queueIndex: 0,
      ),
    );
  }

  Future<void> dispose() async {
    ++_operation;
    _trackLoaded = false;
    _resolutionCancellation?.cancel();
    for (final subscription in _subscriptions) {
      await subscription.cancel();
    }
    await _player.dispose();
    await _engineEvents.close();
    await _releaseCache();
  }
}
