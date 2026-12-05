part of 'audio_playback_service.dart';

/// One independently controllable playback engine on each platform.
final class _AudioLane {
  _AudioLane(this.player, this.file);

  final AudioPlayer player;
  final IosFilePlayer? file;

  Future<Duration?> load(Uri uri, int operation) async {
    if (file case final native?) {
      try {
        final duration = await native.load(uri, operation);
        if (duration != null) return duration;
        await native.stop(operation);
      } on PlatformException {
        // Keep the same local-format fallback as normal playback.
      }
    }
    return player.setAudioSource(AudioSource.uri(uri));
  }

  Future<void> seek(Duration position) =>
      file?.active == true ? file!.seek(position) : player.seek(position);

  Future<void> setSpeed(double speed) async {
    await file?.setSpeed(speed);
    await player.setSpeed(speed);
  }

  Future<void> setVolume(double volume) async {
    await Future.wait([
      player.setVolume(volume),
      if (file case final native?) native.setVolume(volume),
    ]);
  }

  Future<void> start(void Function(Object) onLateError) async {
    if (file?.active == true) {
      await file!.play();
      if (file!.state?.player.playing != true) {
        throw StateError('File not playing');
      }
      return;
    }
    final started = Completer<void>();
    final subscription = player.playerStateStream.listen((state) {
      if (state.playing &&
          state.processingState == ProcessingState.ready &&
          !started.isCompleted) {
        started.complete();
      }
    });
    unawaited(
      player.play().then<void>(
        (_) {
          if (!started.isCompleted) {
            started.completeError(StateError('Playback stopped'));
          }
        },
        onError: (Object error, StackTrace stack) {
          if (started.isCompleted) {
            onLateError(error);
          } else {
            started.completeError(error, stack);
          }
        },
      ),
    );
    try {
      await started.future.timeout(const Duration(milliseconds: 600));
    } finally {
      await subscription.cancel();
    }
  }

  Future<void> stop(int operation) async {
    await Future.wait([
      if (file case final native?) native.stop(operation),
      player.stop(),
    ]);
  }

  Future<void> dispose(int operation) async {
    await file?.dispose(operation);
    await player.dispose();
  }
}

final class _PreparedOverlap {
  _PreparedOverlap({
    required this.preparation,
    required this.lane,
    required this.uri,
    required this.operation,
    required this.duration,
    required this.plan,
    required this.stillExpected,
    required this.requestNext,
    this.lease,
  });

  final PlaybackPreparation preparation;
  final _AudioLane lane;
  final Uri uri;
  final int operation;
  final Duration duration;
  final TrackTransitionPlan plan;
  final bool Function() stillExpected;
  final VoidCallback requestNext;
  final AudioCacheLease? lease;
  bool requested = false;
}

final class _OutgoingOverlap {
  _OutgoingOverlap(this.lane, this.gain, this.cache);

  final _AudioLane lane;
  final (CachingAudioSource?, AudioCacheLease?) cache;
  double gain;
}

/// Owns the standby lane until handoff and the outgoing lane until its fade ends.
/// Standby load/stop and promotion are serialized to keep cache leases and native
/// operations attached to the same resource during rapid queue changes.
final class _TrackOverlap {
  _TrackOverlap(this.handler);

  static const _minimum = Duration(milliseconds: 180);
  static const _tolerance = Duration(milliseconds: 150);

  final NoraAudioHandler handler;
  Future<void> _standbyWork = Future.value();
  Future<void> _tailRelease = Future.value();
  Completer<void>? _tailFinished;
  _PreparedOverlap? _prepared;
  _OutgoingOverlap? tail;
  Timer? _timer;
  int _revision = 0;
  bool _timelineChanging = false;

  bool get armed => _prepared != null;
  bool get _eligible =>
      handler._trackFadesEnabled &&
      handler._transitionMode != TrackTransitionMode.shortFade &&
      handler._trackLoaded &&
      handler.roomControl == null &&
      handler._loadedLocalFile != null;

  set timelineChanging(bool value) {
    _timelineChanging = value;
    if (value) cancelTimer();
  }

  Future<T> _serialize<T>(Future<T> Function() work) {
    final next = _standbyWork.then((_) => work());
    _standbyWork = next.then<void>((_) {}, onError: (Object _) {});
    return next;
  }

  Future<void> prepare(
    PlaybackPreparation preparation,
    Uri incoming,
    bool Function() stillExpected,
    VoidCallback requestNext,
  ) async {
    final outgoing = handler._loadedLocalFile;
    if (!_eligible ||
        !handler._readyAndPlaying ||
        outgoing == null ||
        !incoming.isScheme('file') ||
        preparation.originalTrack.key == handler._originalKey ||
        identical(_prepared?.preparation, preparation)) {
      return;
    }
    cancelPrepared();
    final revision = _revision;
    final operation = handler._operation;
    final mode = handler._transitionMode;
    bool current() =>
        revision == _revision &&
        operation == handler._operation &&
        _eligible &&
        stillExpected();

    TrackTransitionPlan plan = TrackTransitionPlan.fixed;
    if (mode == TrackTransitionMode.adaptive) {
      final edges = await Future.wait([
        handler.edgeAnalyzer(outgoing, tail: true),
        handler.edgeAnalyzer(incoming, tail: false),
      ]);
      final (tail, head) = (edges[0], edges[1]);
      if (tail == null || head == null) return;
      plan = TrackTransitionPlan.fromEdges(tail, head);
    }
    if (!current()) return;
    await _tailFinished?.future;
    await _serialize(() async {
      if (!current()) return;
      final lane = handler._standbyLane();
      final incomingOperation = operation + 1;
      AudioCacheLease? lease;
      var retained = false;
      try {
        lease = await handler._cache?.acquireFile(incoming);
        if (!current()) return;
        await lane.setVolume(0);
        final duration = await lane
            .load(incoming, incomingOperation)
            .timeout(const Duration(seconds: 6));
        if (!current() || duration == null) return;
        final speed = handler._player.speed;
        if (!speed.isFinite ||
            speed <= 0 ||
            duration <= plan.incomingStart + plan.overlap * speed) {
          return;
        }
        await lane.setSpeed(speed);
        if (plan.incomingStart > Duration.zero) {
          await lane.seek(plan.incomingStart);
        }
        if (!current()) return;
        _prepared = _PreparedOverlap(
          preparation: preparation,
          lane: lane,
          uri: incoming,
          operation: incomingOperation,
          duration: duration,
          plan: plan,
          stillExpected: stillExpected,
          requestNext: requestNext,
          lease: lease,
        );
        retained = true;
        handler._cancelTrackEndTimer();
        update();
      } catch (_) {
        handler._diagnostic('交叉淡化预加载失败');
      } finally {
        if (!retained) await _releaseLane(lane, incomingOperation, lease);
      }
    });
  }

  void cancelTimer() {
    _timer?.cancel();
    _timer = null;
  }

  void cancelPrepared() {
    _revision++;
    cancelTimer();
    final prepared = _prepared;
    _prepared = null;
    if (prepared != null) {
      unawaited(
        _serialize(
          () => _releaseLane(prepared.lane, prepared.operation, prepared.lease),
        ),
      );
    }
  }

  void cancel() {
    cancelPrepared();
    finishTail();
  }

  void update() {
    final prepared = _prepared;
    if (prepared == null || prepared.requested) return;
    if (!_eligible || !prepared.stillExpected()) {
      cancelPrepared();
      return;
    }
    if (!handler._readyAndPlaying || _timelineChanging) {
      cancelTimer();
      return;
    }
    if (_timer != null) return;
    final remaining = _remaining(
      handler._iosFileState?.position ?? handler._player.position,
    );
    if (remaining == null ||
        remaining < _minimum ||
        (handler._transitionMode == TrackTransitionMode.fixedThreeSeconds &&
            remaining < prepared.plan.overlap - _tolerance)) {
      cancelPrepared();
      return;
    }
    _timer = Timer(remaining - prepared.plan.overlap, () {
      unawaited(_request(prepared));
    });
  }

  Duration? _remaining(Duration position) {
    final duration =
        handler._iosFileState?.duration ?? handler._player.duration;
    final speed = handler._player.speed;
    if (duration == null || !speed.isFinite || speed <= 0) return null;
    return (duration - position) * (1 / speed);
  }

  Future<void> _request(_PreparedOverlap prepared) async {
    final timer = _timer;
    Duration? position;
    try {
      position = handler._usesIosFilePlayer
          ? await handler._iosFilePlayer!.currentPosition()
          : handler._player.position;
    } catch (_) {
      // Let the standard transition handle an unreadable position.
    }
    if (timer != _timer || !identical(_prepared, prepared)) return;
    _timer = null;
    if (!_eligible || !prepared.stillExpected() || position == null) {
      cancelPrepared();
      handler._updateTrackFades();
      return;
    }
    if (!handler._readyAndPlaying || _timelineChanging) return;
    final remaining = _remaining(position);
    if (remaining == null ||
        remaining < _minimum ||
        (handler._transitionMode == TrackTransitionMode.fixedThreeSeconds &&
            remaining < prepared.plan.overlap - _tolerance)) {
      cancelPrepared();
      handler._updateTrackFades();
      return;
    }
    if (remaining > prepared.plan.overlap + const Duration(milliseconds: 20)) {
      _timer = Timer(remaining - prepared.plan.overlap, () {
        unawaited(_request(prepared));
      });
      return;
    }
    prepared.requested = true;
    prepared.requestNext();
  }

  Future<bool> promote(
    PlaybackPreparation preparation,
    int generation,
    CancellationSignal cancellation,
  ) async {
    final prepared = _prepared;
    if (prepared == null ||
        !prepared.requested ||
        !identical(prepared.preparation, preparation)) {
      return false;
    }
    return _serialize(() async {
      if (!identical(_prepared, prepared)) return false;
      final oldOperation = handler._operation;
      final revision = _revision;
      final outgoing = handler._activeLane;
      bool current() =>
          revision == _revision &&
          !cancellation.isCancelled &&
          oldOperation == handler._operation &&
          prepared.operation == oldOperation + 1 &&
          _eligible;
      _prepared = null;
      cancelTimer();
      var promoted = false;
      try {
        if (!current() || !handler._readyAndPlaying) return false;
        final speed = handler._player.speed;
        if (prepared.lane.player.speed != speed) {
          await prepared.lane.setSpeed(speed);
        }
        if (!current() || !handler._readyAndPlaying) return false;
        await prepared.lane.start((_) {
          if (handler._operation == prepared.operation &&
              identical(handler._activeLane, prepared.lane)) {
            cancel();
            handler._playbackError = '下一首音频启动失败，请重试';
            handler._publishState();
          }
        });
        if (!current()) return false;
        final fade = _remaining(
          handler._iosFileState?.position ?? handler._player.position,
        );
        final overlap = fade == null || fade > prepared.plan.overlap
            ? prepared.plan.overlap
            : fade;
        handler._cancelTrackFades();
        final retiring = tail = _OutgoingOverlap(
          outgoing,
          handler._fadeGain,
          handler._takeCache(),
        );
        _tailFinished = Completer<void>();
        handler._operation = prepared.operation;
        handler._activeLane = prepared.lane;
        handler._loadedLocalFile = prepared.uri;
        handler._cacheLease = prepared.lease;
        handler._completedCacheCandidate = null;
        handler._firstAudibleAt = null;
        handler._readyLogged = false;
        handler._playingLogged = false;
        handler._playbackError = null;
        handler._playbackGeneration = generation;
        handler._originalKey = preparation.originalTrack.key;
        handler._position =
            handler._iosFileState?.position ?? handler._player.position;
        handler._fadeGain = 0;
        handler.mediaItem.add(
          handler._trackItem(
            preparation.resourceTrack,
            preparation.originalTrack,
            generation,
          ),
        );
        handler._updateMediaDuration(prepared.duration);
        handler._effectSessionChanges.add(handler._effectSession);
        handler._diagnostic(
          '交叉淡化已开始',
          details:
              'mode=${handler._transitionMode.name}; durationMs=${overlap.inMilliseconds}',
        );
        handler._publishState(forceSystem: true);
        if (handler._manageIosSession) {
          unawaited(
            handler._publishIosArtwork(
              preparation.originalTrack.key,
              prepared.operation,
              remoteCover:
                  preparation.resourceTrack.coverUrl ??
                  preparation.originalTrack.coverUrl,
              hasLocalAudio: handler._usesIosFilePlayer,
            ),
          );
        }
        promoted = true;
        unawaited(_fade(retiring, overlap));
        return true;
      } catch (_) {
        handler._diagnostic('交叉淡化启动失败');
        return promoted;
      } finally {
        if (!promoted) {
          await _releaseLane(prepared.lane, prepared.operation, prepared.lease);
        }
      }
    });
  }

  Future<void> _fade(_OutgoingOverlap outgoing, Duration duration) async {
    final clock = Stopwatch()..start();
    final initialGain = outgoing.gain;
    try {
      while (identical(tail, outgoing)) {
        final fraction = duration <= Duration.zero
            ? 1.0
            : math.min(
                1.0,
                clock.elapsedMicroseconds / duration.inMicroseconds,
              );
        final angle = fraction * math.pi / 2;
        final old = fraction == 1 ? 0.0 : math.cos(angle);
        final next = math.sin(angle);
        // Keep headroom when the two independently decoded signals add together.
        final sum = old + next;
        outgoing.gain = initialGain * old / sum;
        handler._fadeGain = next / sum;
        await handler._applyVolume();
        if (fraction == 1) return;
        await Future<void>.delayed(NoraAudioHandler._fadeStep);
      }
    } catch (_) {
      handler._diagnostic('交叉淡化音量更新失败');
    } finally {
      if (identical(tail, outgoing)) {
        finishTail();
        await handler._setFadeGain(1);
      }
    }
  }

  void finishTail() {
    final outgoing = tail;
    if (outgoing == null) return;
    tail = null;
    final finished = _tailFinished!;
    final operation = handler._operation;
    _tailRelease = _releaseLane(outgoing.lane, operation, outgoing.cache.$2)
        .then((_) => handler._releaseTaken((outgoing.cache.$1, null)))
        .whenComplete(() => finished.complete());
  }

  Future<void> _releaseLane(
    _AudioLane lane,
    int operation,
    AudioCacheLease? lease,
  ) async {
    try {
      await lane.stop(operation);
    } catch (_) {
      handler._diagnostic('释放交叉淡化音轨失败');
    } finally {
      lease?.release();
    }
  }

  Future<void> dispose() async {
    cancel();
    await _standbyWork;
    await _tailRelease;
  }
}
