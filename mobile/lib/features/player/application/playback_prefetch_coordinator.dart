import 'dart:async';
import 'dart:math';

import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/features/player/application/audio_playback_service.dart';

enum PrefetchPlaybackMode { sequence, listLoop, shuffle, singleLoop }

typedef PreparePlaybackTrack = Future<PlaybackPreparation?> Function(
  Track,
  CancellationSignal,
);

/// Owns the finite candidate plan used by both background preparation and
/// automatic queue handoff. It never touches the audio engine itself.
final class PlaybackPrefetchCoordinator {
  PlaybackPrefetchCoordinator({
    required this.prepare,
    Random? random,
    this.maxCandidates = 3,
  }) : _random = random ?? Random();

  final PreparePlaybackTrack prepare;
  final Random _random;
  final int maxCandidates;
  _PrefetchPlan? _plan;
  Future<void>? _running;
  CancellationSignal? _runningCancellation;
  var _nextPlanId = 0;

  bool get hasPlan => _plan != null;

  /// Starts a preparation plan without requiring a currently playing track.
  ///
  /// This is used while a queue or a library view is being assembled. It only
  /// prepares the first candidates and never touches the audio engine.
  void prime({required List<Track> tracks, required int queueRevision}) {
    if (tracks.isEmpty) {
      invalidate();
      return;
    }
    final candidates = <Track>[];
    final seen = <String>{};
    for (final track in tracks) {
      if (seen.add(track.key.toString())) candidates.add(track);
    }
    final old = _plan;
    if (old != null &&
        old.queueRevision == queueRevision &&
        old.currentKey == null &&
        _sameCandidates(old.candidates, candidates)) {
      return;
    }
    _cancelRunning();
    _releaseReady();
    _plan = _PrefetchPlan(
      id: ++_nextPlanId,
      queueRevision: queueRevision,
      currentKey: null,
      mode: PrefetchPlaybackMode.sequence,
      candidates: candidates,
    );
  }

  bool hasPlanFor({required Track current, required int queueRevision}) {
    final active = _plan;
    return active != null &&
        active.queueRevision == queueRevision &&
        active.currentKey == current.key.toString();
  }

  void sync({
    required List<Track> queue,
    required Track? current,
    required PrefetchPlaybackMode mode,
    required int queueRevision,
  }) {
    if (current == null || queue.isEmpty) {
      invalidate();
      return;
    }
    final currentKey = current.key.toString();
    final old = _plan;
    if (old != null &&
        old.queueRevision == queueRevision &&
        old.currentKey == currentKey &&
        old.mode == mode) {
      return;
    }
    _cancelRunning();
    _releaseReady();
    final unique = <String, Track>{
      for (final track in queue) track.key.toString(): track,
    };
    final ordered = <Track>[];
    final currentIndex = queue.indexWhere((track) => track.key == current.key);
    switch (mode) {
      case PrefetchPlaybackMode.singleLoop:
        ordered.add(current);
      case PrefetchPlaybackMode.sequence:
        ordered.addAll(queue.skip(currentIndex < 0 ? 0 : currentIndex + 1));
      case PrefetchPlaybackMode.listLoop:
        final start = currentIndex < 0 ? 0 : currentIndex + 1;
        ordered.addAll(queue.skip(start));
        ordered.addAll(queue.take(start));
      case PrefetchPlaybackMode.shuffle:
        ordered.addAll(
          unique.values.where((track) => track.key != current.key),
        );
        ordered.shuffle(_random);
    }
    final deduplicated = <String>{};
    final candidates = [
      for (final track in ordered)
        if (deduplicated.add(track.key.toString())) track,
    ];
    _plan = _PrefetchPlan(
      id: ++_nextPlanId,
      queueRevision: queueRevision,
      currentKey: currentKey,
      mode: mode,
      candidates: candidates,
    );
  }

  void invalidate() {
    _cancelRunning();
    _releaseReady();
    _plan = null;
  }

  void _cancelRunning() {
    _runningCancellation?.cancel();
    _runningCancellation = null;
    _running = null;
  }

  Future<void> warm() {
    final active = _plan;
    if (active == null || active.candidates.isEmpty) return Future.value();
    final running = _running;
    if (running != null) return running;
    final cancellation = CancellationSignal();
    _runningCancellation = cancellation;
    final future = _run(active, cancellation);
    _running = future;
    return future.whenComplete(() {
      if (identical(_running, future)) _running = null;
      if (identical(_runningCancellation, cancellation)) {
        _runningCancellation = null;
      }
    });
  }

  /// Claims the next candidate for automatic playback. A failed or deferred
  /// candidate is consumed from this round before the next one is returned.
  (Track, PlaybackPreparation?)? claimNext({bool skipFailed = true}) {
    final active = _plan;
    if (active == null) return null;
    while (active.cursor < active.candidates.length) {
      final track = active.candidates[active.cursor++];
      final key = track.key.toString();
      if (active.failed.contains(key) && skipFailed) continue;
      final prepared = active.ready.remove(key);
      active.failed.remove(key);
      return (track, prepared);
    }
    return null;
  }

  PlaybackPreparation? takePreparedFor(Track track) {
    final active = _plan;
    if (active == null) return null;
    final key = track.key.toString();
    final preparation = active.ready.remove(key);
    if (preparation == null) return null;
    final index = active.candidates.indexWhere(
      (candidate) => candidate.key == track.key,
    );
    if (index >= active.cursor) active.cursor = index + 1;
    return preparation;
  }

  Future<void> _run(
    _PrefetchPlan active,
    CancellationSignal cancellation,
  ) async {
    if (active.ready.isNotEmpty) return;
    var attempted = 0;
    while (attempted < maxCandidates && active.isCurrent(_plan)) {
      final candidate = active.peekUnprepared();
      if (candidate == null) return;
      attempted++;
      final key = candidate.key.toString();
      try {
        final preparation = await prepare(
          candidate,
          cancellation,
        ).timeout(const Duration(seconds: 8));
        if (cancellation.isCancelled || !active.isCurrent(_plan)) {
          preparation?.release();
          return;
        }
        if (preparation == null) {
          active.failed.add(key);
          active.advancePast(candidate);
          continue;
        }
        active.ready[key] = preparation;
        return;
      } catch (_) {
        if (!active.isCurrent(_plan)) return;
        active.failed.add(key);
        active.advancePast(candidate);
      }
    }
  }

  bool _sameCandidates(List<Track> a, List<Track> b) {
    if (a.length != b.length) return false;
    for (var index = 0; index < a.length; index++) {
      if (a[index].key != b[index].key) return false;
    }
    return true;
  }

  void _releaseReady() {
    final active = _plan;
    if (active == null) return;
    for (final preparation in active.ready.values) {
      preparation.release();
    }
    active.ready.clear();
  }
}

final class _PrefetchPlan {
  _PrefetchPlan({
    required this.id,
    required this.queueRevision,
    required this.currentKey,
    required this.mode,
    required this.candidates,
  });

  final int id;
  final int queueRevision;
  final String? currentKey;
  final PrefetchPlaybackMode mode;
  final List<Track> candidates;
  final failed = <String>{};
  final ready = <String, PlaybackPreparation>{};
  var cursor = 0;

  bool get hasReady => ready.isNotEmpty;

  bool isCurrent(_PrefetchPlan? other) =>
      identical(this, other) && id == other?.id;

  Track? peekUnprepared() {
    for (var index = cursor; index < candidates.length; index++) {
      final track = candidates[index];
      final key = track.key.toString();
      if (!failed.contains(key) && !ready.containsKey(key)) return track;
    }
    return null;
  }

  void advancePast(Track candidate) {
    final index = candidates.indexWhere(
      (track) => track.key == candidate.key,
      cursor,
    );
    if (index >= cursor) cursor = index + 1;
  }
}
