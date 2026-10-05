import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/core/services/service_support.dart';
import 'package:noramusic/data/catalog/catalog_providers.dart';
import 'package:noramusic/domain/models/catalog_uri.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/services/track_resolver.dart';
import 'package:noramusic/domain/services/source_switch_coordinator.dart';
import 'package:noramusic/features/library/application/audio_file_format.dart';
import 'package:noramusic/features/library/application/download_rules.dart';
import 'package:noramusic/features/library/application/local_music.dart';
import 'package:noramusic/features/player/data/audio_file_cache.dart';
import 'package:noramusic/features/player/application/audio_cache_providers.dart';
import 'package:noramusic/features/sources/application/source_manager_providers.dart';
import 'package:noramusic/features/sources/application/source_switch_providers.dart';
import 'package:noramusic/features/settings/application/audio_effects_controller.dart';
import 'package:noramusic/features/settings/presentation/settings_state.dart';
import 'package:path/path.dart' as p;

typedef DownloadTrackLoader = Future<Track> Function(Track, RequestScope);
typedef DownloadUrlResolver = Future<ResolvedTrackUrl> Function(
  Track, {
  AudioQuality? preferred,
});

abstract interface class TrackDownloadService {
  Future<TrackDownloadResult> download(
    Track track,
    ServiceCall call, {
    DownloadRules rules = const DownloadRules(),
    DateTime? createdAt,
    AudioQuality? quality,
    required void Function(int received, int total) onProgress,
  });
}

final class TrackDownloadResult {
  const TrackDownloadResult({
    required this.path,
    required this.resourceTrack,
    required this.quality,
  });
  final String path;
  final Track resourceTrack;
  final String quality;
}

final trackDownloadServiceProvider = Provider<TrackDownloadService>((ref) {
  final service = FileTrackDownloadService(
    loadTrack: (track, scope) => ref
        .read(musicCatalogRepositoryProvider)
        .trackDetails(track.key, scope: scope),
    resolveUrl: (track, {preferred}) =>
        ref.read(trackResolverProvider).reResolve(track, preferred: preferred),
    directory: ref.watch(localAudioDirectoriesProvider).downloads,
    coordinator: ref.watch(sourceSwitchCoordinatorProvider),
    allowSwitch: () => ref.read(settingsProvider).autoSourceSwitchEnabled,
    maximumQuality: () => ref.read(audioEffectsProvider).settings.quality,
    audioCache: ref.watch(audioFileCacheProvider),
  );
  ref.onDispose(service.dispose);
  return service;
});

/// Explicit downloads publish to a private asset directory, reusing only
/// independently verified playback cache entries.
/// URLs and platform credentials are never persisted with the completed asset.
class FileTrackDownloadService implements TrackDownloadService {
  FileTrackDownloadService({
    required this.loadTrack,
    required this.resolveUrl,
    required this.directory,
    this.coordinator,
    this.allowSwitch,
    this.maximumQuality,
    this.audioCache,
    Dio? http,
  }) : http =
           http ??
           Dio(
             BaseOptions(
               connectTimeout: const Duration(seconds: 10),
               receiveTimeout: const Duration(seconds: 30),
               followRedirects: false,
               validateStatus: (status) => status != null && status < 400,
             ),
           );

  final DownloadTrackLoader loadTrack;
  final DownloadUrlResolver resolveUrl;
  final Future<Directory> Function() directory;
  final Dio http;
  final SourceSwitchCoordinator? coordinator;
  final bool Function()? allowSwitch;
  final AudioQuality Function()? maximumQuality;
  final AudioFileCache? audioCache;
  static const maxBytes = 512 * 1024 * 1024;

  void dispose() => http.close(force: true);

  @override
  Future<TrackDownloadResult> download(
    Track track,
    ServiceCall call, {
    DownloadRules rules = const DownloadRules(),
    DateTime? createdAt,
    AudioQuality? quality,
    required void Function(int received, int total) onProgress,
  }) async {
    final ceiling = maximumQuality?.call() ?? AudioQuality.hires;
    final capped = quality == null || quality.index > ceiling.index
        ? ceiling
        : quality;
    final cached = await _fromCache(track, call, rules, createdAt, capped);
    if (cached != null) return cached;
    final coordinator = this.coordinator;
    if (coordinator == null) {
      return _downloadDirect(
        track,
        call,
        rules: rules,
        createdAt: createdAt,
        quality: capped,
        onProgress: onProgress,
      );
    }
    final cancellation = CancellationSignal();
    unawaited(call.token.whenCancel.then((_) => cancellation.cancel()));
    var remainingTransfer = const Duration(minutes: 5);
    final session = coordinator.session(
      track,
      allowSwitch: allowSwitch?.call() ?? false,
      cancellation: cancellation,
      preferred: capped,
    );
    try {
      return await session.run<TrackDownloadResult>(
        (resource, scope) async {
          call.check();
          if (remainingTransfer <= Duration.zero) {
            throw const ServiceFailure('TIMEOUT');
          }
          final transfer = ServiceCall(timeout: remainingTransfer);
          unawaited(call.token.whenCancel.then((_) => transfer.cancel()));
          unawaited(
            scope.cancellation.whenCancelled.then((_) => transfer.cancel()),
          );
          final elapsed = Stopwatch()..start();
          try {
            return await transfer.wait(
              _downloadWithFallback(
                track,
                transfer,
                rules: rules,
                createdAt: createdAt,
                onProgress: onProgress,
                resource: resource,
              ),
            );
          } finally {
            remainingTransfer -= elapsed.elapsed;
            transfer.cancel();
          }
        },
        consumeWithinBudget: false,
        canFallback: (error) =>
            error is DioException ||
            error is SocketException ||
            error is HttpException ||
            error is FormatException ||
            error is TimeoutException ||
            error is SourceException ||
            error is CatalogException,
      );
    } finally {
      cancellation.cancel();
    }
  }

  Future<TrackDownloadResult?> _fromCache(
    Track track,
    ServiceCall call,
    DownloadRules rules,
    DateTime? createdAt,
    AudioQuality ceiling,
  ) async {
    final cache = audioCache;
    if (cache == null) return null;
    final matched = coordinator?.matches.get(track);
    for (final candidate in [track, ?matched]) {
      call.check();
      final transferred = await cache.transferToDownload(
        candidate,
        ceiling,
        await directory(),
        check: call.check,
      );
      if (transferred == null) continue;
      try {
        var namedTrack = transferred.resourceTrack;
        if (rules.namePattern.contains('%a') && namedTrack.album == null) {
          final cancellation = CancellationSignal();
          unawaited(call.token.whenCancel.then((_) => cancellation.cancel()));
          try {
            final scope = RequestScope(
              requestId: 'download-cache-details-${namedTrack.key}',
              generation: 0,
              deadline: DateTime.now().toUtc().add(const Duration(seconds: 12)),
              cancellation: cancellation,
            );
            final details = await call.wait(
              loadTrack(namedTrack, scope).timeout(const Duration(seconds: 12)),
            );
            if (details.key == namedTrack.key) {
              // Details endpoints can omit artwork (and provider payloads
              // needed by lyrics) even when the cached resource carried it.
              // Keep verified cache metadata as a fallback instead of turning
              // a successful cache promotion into a blurry or lyric-less
              // download.
              namedTrack = _mergeDownloadMetadata(namedTrack, details);
            }
          } on ServiceFailure {
            rethrow;
          } catch (_) {
            // Missing album details must not discard valid cached audio.
          } finally {
            cancellation.cancel();
          }
        }
        call.check();
        final result = await _publish(
          transferred.file,
          track: namedTrack,
          source: transferred.source,
          quality: transferred.quality,
          rules: rules,
          createdAt: createdAt,
          call: call,
        );
        try {
          await transferred.commit();
        } catch (_) {
          await File(result.path).delete();
          rethrow;
        }
        return result;
      } finally {
        if (await transferred.file.exists()) await transferred.file.delete();
      }
    }
    return null;
  }

  Track _mergeDownloadMetadata(Track cached, Track details) => Track(
    key: details.key,
    title: details.title,
    artists: details.artists,
    album: details.album ?? cached.album,
    duration: details.duration ?? cached.duration,
    coverUrl: details.coverUrl ?? cached.coverUrl,
    explicit: details.explicit,
    sourceLabel: details.sourceLabel,
    qualityHints: details.qualityHints,
    metadataVersion: details.metadataVersion,
    providerPayload: details.providerPayload ?? cached.providerPayload,
    importSource: details.importSource ?? cached.importSource,
    createdAt: details.createdAt,
    updatedAt: details.updatedAt,
  );

  Future<TrackDownloadResult> _downloadWithFallback(
    Track track,
    ServiceCall call, {
    required DownloadRules rules,
    DateTime? createdAt,
    required void Function(int received, int total) onProgress,
    required ResolvedTrackResource resource,
  }) async {
    var current = resource;
    while (true) {
      try {
        return await _downloadDirect(
          track,
          call,
          rules: rules,
          createdAt: createdAt,
          onProgress: onProgress,
          resource: current,
        );
      } catch (error) {
        call.check();
        if (error is! DioException &&
            error is! SocketException &&
            error is! HttpException &&
            error is! FormatException &&
            error is! TimeoutException) {
          rethrow;
        }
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
        if (lower == null) rethrow;
        final resolved = await call.wait(
          resolveUrl(current.resourceTrack, preferred: lower),
        );
        if (TrackResolver.qualityRank(resolved.quality) >=
            TrackResolver.qualityRank(current.resolvedUrl.quality)) {
          rethrow;
        }
        current = ResolvedTrackResource(
          originalTrack: track,
          resourceTrack: current.resourceTrack,
          resolvedUrl: resolved,
        );
      }
    }
  }

  Future<TrackDownloadResult> _publish(
    File temporary, {
    required Track track,
    required String source,
    required String quality,
    required DownloadRules rules,
    required DateTime? createdAt,
    required ServiceCall call,
  }) async {
    final handle = await temporary.open();
    late List<int> header;
    try {
      header = await handle.read(16);
    } finally {
      await handle.close();
    }
    final extension = audioExtension(header);
    final name = renderDownloadName(
      rules.namePattern,
      track,
      source: source,
      quality: quality,
      date: createdAt ?? DateTime.now(),
    );
    final dir = await directory();
    for (var attempt = 0; attempt < 1000; attempt++) {
      call.check();
      final suffix = attempt == 0 ? '' : ' ($attempt)';
      final target = File(p.join(dir.path, '$name$suffix.$extension'));
      try {
        await target.create(exclusive: true);
      } on PathExistsException {
        continue;
      }
      try {
        call.check();
        await temporary.rename(target.path);
        return TrackDownloadResult(
          path: target.path,
          resourceTrack: track,
          quality: quality,
        );
      } catch (_) {
        if (await target.exists() && await target.length() == 0) {
          await target.delete();
        }
        rethrow;
      }
    }
    throw const FileSystemException('No available download name');
  }

  Future<TrackDownloadResult> _downloadDirect(
    Track track,
    ServiceCall call, {
    required DownloadRules rules,
    DateTime? createdAt,
    AudioQuality? quality,
    required void Function(int received, int total) onProgress,
    ResolvedTrackResource? resource,
  }) async {
    final cancellation = CancellationSignal();
    unawaited(call.token.whenCancel.then((_) => cancellation.cancel()));
    File? temporary;
    try {
      var playable = resource?.resourceTrack ?? track;
      if (resource == null && track.providerPayload == null) {
        playable = await call.wait(
          loadTrack(
            track,
            RequestScope(
              requestId: 'download-${track.key}',
              generation: 0,
              deadline: DateTime.now().toUtc().add(const Duration(seconds: 12)),
              cancellation: cancellation,
            ),
          ).timeout(const Duration(seconds: 12)),
        );
      } else if (rules.namePattern.contains('%a') && playable.album == null) {
        try {
          playable = await call.wait(
            loadTrack(
              playable,
              RequestScope(
                requestId: 'download-details-${track.key}',
                generation: 0,
                deadline: DateTime.now().toUtc().add(
                  const Duration(seconds: 12),
                ),
                cancellation: cancellation,
              ),
            ).timeout(const Duration(seconds: 12)),
          );
        } on ServiceFailure {
          rethrow;
        } catch (_) {
          // Missing filename metadata must not prevent a playable download.
          playable = resource?.resourceTrack ?? track;
        }
      }
      final resolved =
          resource?.resolvedUrl ??
          await call.wait<ResolvedTrackUrl>(
            resolveUrl(
              playable,
              preferred: quality,
            ).timeout(const Duration(seconds: 20)),
          );
      call.check();
      var uri = Uri.parse(resolved.url);
      Response<ResponseBody>? response;
      for (var redirects = 0; redirects <= 5; redirects++) {
        validatePublicCatalogUri(uri, 'download');
        response = await http.getUri<ResponseBody>(
          uri,
          cancelToken: call.token,
          options: Options(
            responseType: ResponseType.stream,
            headers: {'Accept-Encoding': 'identity'},
            followRedirects: false,
          ),
        );
        call.check();
        if (response.statusCode == 200) break;
        await response.data!.stream.listen(null).cancel();
        final location = response.headers.value('location');
        if (response.statusCode! < 300 || location == null || redirects == 5) {
          throw const FormatException('Invalid download response');
        }
        uri = uri.resolve(location);
      }
      final body = response!.data!;
      final total =
          int.tryParse(response.headers.value('content-length') ?? '') ?? -1;
      final type = response.headers.value('content-type') ?? '';
      if (total > maxBytes || type.contains('text/') || type.contains('json')) {
        await body.stream.listen(null).cancel();
        throw const FormatException('Response is not an audio asset');
      }
      final dir = await directory();
      call.check();
      await dir.create(recursive: true);
      final key = sha256.convert(utf8.encode(track.key.toString())).toString();
      temporary = File(
        '${dir.path}/$key-${DateTime.now().microsecondsSinceEpoch}.part',
      );
      final sink = temporary.openWrite();
      var received = 0;
      try {
        await sink.addStream(
          body.stream.map((chunk) {
            call.check();
            received += chunk.length;
            if (received > maxBytes) {
              throw const FormatException('Audio asset too large');
            }
            onProgress(received, total);
            return chunk;
          }),
        );
        await sink.flush();
      } catch (_) {
        try {
          await sink.close();
        } catch (_) {
          // Preserve the transfer error if the failed stream closed the sink.
        }
        rethrow;
      }
      await sink.close();
      call.check();
      if (received == 0 || (total >= 0 && received != total)) {
        throw const FormatException('Incomplete audio asset');
      }
      // Validate before publishing; error pages and partial files stay invisible.
      await call.wait(sha256.bind(temporary.openRead()).first);
      call.check();
      return await _publish(
        temporary,
        track: playable,
        source: resolved.platform.value,
        quality: resolved.quality,
        rules: rules,
        createdAt: createdAt,
        call: call,
      );
    } finally {
      cancellation.cancel();
      if (temporary != null && await temporary.exists()) {
        await temporary.delete();
      }
    }
  }
}
