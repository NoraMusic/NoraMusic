import 'dart:async';

import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/runtime_bridge.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/domain/repositories/music_catalog_repository.dart';
import 'package:noramusic/domain/services/platform_request_scheduler.dart';
import 'package:noramusic/domain/services/playback_track_metadata.dart';
import 'package:noramusic/domain/services/track_matching_service.dart';
import 'package:noramusic/domain/services/track_resolver.dart';

final class ResolvedTrackResource {
  const ResolvedTrackResource({
    required this.originalTrack,
    required this.resourceTrack,
    required this.resolvedUrl,
  });
  final Track originalTrack;
  final Track resourceTrack;
  final ResolvedTrackUrl resolvedUrl;
}

abstract interface class TrackMatchCache {
  Track? get(Track original);
  void remember(Track original, Track resource);
  void forget(Track original);
}

bool isResolutionCancelled(Object error) => switch (error) {
  SourceException(:final error) ||
  CatalogException(:final error) => error.code == 'Cancelled',
  _ => false,
};

bool isSourceWideFailure(Object error) => switch (error) {
  SourceException(:final error) => {
    ErrorCodes.noActiveSource,
    ErrorCodes.sourceInitFailed,
    ErrorCodes.sourceRuntimeUnavailable,
    ErrorCodes.sourceCrashed,
  }.contains(error.code),
  _ => false,
};

const _unavailable = SourceException(
  AppError(
    code: ErrorCodes.resourceUnavailable,
    message: '所有可用平台均未找到可播放的匹配资源',
    kind: AppErrorKind.notFound,
    retryable: true,
  ),
);

final class SourceSwitchCoordinator {
  const SourceSwitchCoordinator({
    required this.catalog,
    required this.resolver,
    required this.matches,
    this.attemptBudget = const Duration(seconds: 32),
  });
  static const platformOrder = ['kw', 'kg', 'tx', 'wy', 'mg'];
  static const maxResolutionBudget = Duration(seconds: 192);
  final MusicCatalogRepository catalog;
  final TrackResolver resolver;
  final TrackMatchCache matches;
  final Duration attemptBudget;

  SourceSwitchSession session(
    Track original, {
    required bool allowSwitch,
    required CancellationSignal cancellation,
    AudioQuality? preferred,
    bool forceOriginal = false,
    RequestPriority priority = RequestPriority.playback,
  }) => SourceSwitchSession._(
    this,
    original,
    allowSwitch:
        original.key.sourceCode != SourceCode.local &&
        !forceOriginal &&
        (allowSwitch || original.requiresSourceMatching),
    forceOriginal: forceOriginal,
    cancellation: cancellation,
    preferred: preferred,
    priority: priority,
  );
}

/// A session spans both initial loading and later media failures. Failed
/// platforms remain excluded until the user starts a new playback operation.
final class SourceSwitchSession {
  SourceSwitchSession._(
    this.owner,
    this.original, {
    required this.allowSwitch,
    required this.forceOriginal,
    required this.cancellation,
    required this.priority,
    this.preferred,
  });
  final SourceSwitchCoordinator owner;
  final Track original;
  final bool allowSwitch;
  final bool forceOriginal;
  final CancellationSignal cancellation;
  final RequestPriority priority;
  AudioQuality? preferred;
  final attemptedPlatforms = <SourceCode>{};
  ResolvedTrackResource? current;
  Object? _lastError;
  List<SourceCode>? _platforms;

  void check() {
    if (cancellation.isCancelled) throw requestFailure('Cancelled');
  }

  void rejectCurrent(Object error) {
    _lastError = error;
    final resource = current;
    if (resource != null) {
      owner.resolver.invalidate(resource.resourceTrack.key);
      if (owner.matches.get(original)?.key == resource.resourceTrack.key) {
        owner.matches.forget(original);
      }
    }
    current = null;
  }

  Future<T> run<T>(
    Future<T> Function(ResolvedTrackResource, RequestScope) consume, {
    bool consumeWithinBudget = true,
    bool Function(Object)? canFallback,
  }) async {
    check();
    if (original.key.sourceCode == SourceCode.local) throw _unavailable;
    if (_platforms == null) {
      final startup = CancellationSignal();
      unawaited(cancellation.whenCancelled.then((_) => startup.cancel()));
      var timedOut = false;
      final timer = Timer(owner.attemptBudget, () {
        timedOut = true;
        startup.cancel();
      });
      try {
        final scope = _scope(startup, owner.attemptBudget, 'startup');
        final start = owner.resolver.ensureStarted;
        if (start != null) await RequestLifetime(scope).wait(start());
        check();
        final active = owner.resolver.runtime.active;
        if (!active.isReady) {
          throw SourceException(active.noActiveSourceError());
        }
        final cached = allowSwitch ? owner.matches.get(original) : null;
        final direct = forceOriginal || !original.requiresSourceMatching;
        _platforms =
            <SourceCode>{
              if (direct) original.key.sourceCode,
              if (allowSwitch && cached != null) cached.key.sourceCode,
              if (allowSwitch)
                ...SourceSwitchCoordinator.platformOrder.map(SourceCode.new),
            }.where((platform) {
              if (!active.supports(platform, RuntimeProtocol.actionMusicUrl)) {
                return false;
              }
              if (direct && platform == original.key.sourceCode) return true;
              return owner.catalog
                  .capabilities(platform)
                  .searchTypes
                  .contains(SearchType.track);
            }).toList();
      } catch (error) {
        check();
        throw timedOut ? requestFailure('SourceTimeout') : error;
      } finally {
        timer.cancel();
        startup.cancel();
      }
    }

    for (final platform in _platforms!) {
      check();
      if (attemptedPlatforms.length >= 5) break;
      if (!attemptedPlatforms.add(platform)) continue;
      final signal = CancellationSignal();
      unawaited(cancellation.whenCancelled.then((_) => signal.cancel()));
      var timedOut = false;
      final timer = Timer(owner.attemptBudget, () {
        timedOut = true;
        signal.cancel();
      });
      final scope = _scope(signal, owner.attemptBudget, platform.value);
      final lifetime = RequestLifetime(scope);
      try {
        final resource = await lifetime.wait(_prepare(platform, scope));
        current = resource;
        if (!consumeWithinBudget) timer.cancel();
        final work = consume(resource, scope);
        final result = consumeWithinBudget
            ? await lifetime.wait(work)
            : await Future.any<T>([
                work,
                cancellation.whenCancelled.then<T>(
                  (_) => throw requestFailure('Cancelled'),
                ),
              ]);
        check();
        if (resource.resourceTrack.key != original.key ||
            original.requiresSourceMatching) {
          owner.matches.remember(original, resource.resourceTrack);
        }
        return result;
      } catch (error) {
        check();
        final failure = timedOut ? requestFailure('SourceTimeout') : error;
        if (owner.matches.get(original)?.key.sourceCode == platform) {
          owner.matches.forget(original);
        }
        rejectCurrent(failure);
        if ((!timedOut && isResolutionCancelled(error)) ||
            isSourceWideFailure(failure) ||
            canFallback?.call(failure) == false ||
            !allowSwitch) {
          throw failure;
        }
      } finally {
        timer.cancel();
        signal.cancel();
      }
    }
    check();
    throw _lastError ?? _unavailable;
  }

  RequestScope _scope(
    CancellationSignal signal,
    Duration budget,
    String platform,
  ) => RequestScope(
    requestId: 'source-switch-${original.key}-$platform',
    generation: 0,
    deadline: DateTime.now().toUtc().add(budget),
    cancellation: signal,
    priority: priority,
  );

  Future<ResolvedTrackResource> _prepare(
    SourceCode platform,
    RequestScope scope,
  ) async {
    final lifetime = RequestLifetime(scope);
    final metadataScope = RequestScope(
      requestId: '${scope.requestId}-metadata',
      generation: scope.generation,
      deadline: DateTime.now().toUtc().add(
        lifetime.deadline.remaining < const Duration(seconds: 12)
            ? lifetime.deadline.remaining
            : const Duration(seconds: 12),
      ),
      cancellation: scope.cancellation,
      priority: scope.priority,
    );
    Track? candidate;
    if (platform == original.key.sourceCode &&
        (forceOriginal || !original.requiresSourceMatching)) {
      candidate = original.providerPayload != null
          ? original
          : await RequestLifetime(metadataScope).wait(
              playbackTrackMetadata(
                owner.catalog,
                original,
                scope: metadataScope,
              ),
            );
      if (candidate?.key != original.key) throw _unavailable;
    } else {
      final cached = owner.matches.get(original);
      candidate = cached?.key.sourceCode == platform ? cached : null;
      candidate ??= await TrackMatchingService(owner.catalog)
          .findBest(original, platform, metadataScope);
    }
    if (candidate == null) throw _unavailable;
    lifetime.check();
    final resolved = await lifetime.wait(
      owner.resolver.resolve(
        candidate,
        preferred: preferred,
        cancellation: scope.cancellation,
      ),
    );
    return ResolvedTrackResource(
      originalTrack: original,
      resourceTrack: candidate,
      resolvedUrl: resolved,
    );
  }
}
