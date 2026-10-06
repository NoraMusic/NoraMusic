import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/core/services/service_support.dart';
import 'package:noramusic/data/catalog/catalog_providers.dart';
import 'package:noramusic/domain/models/lyrics.dart';
import 'package:noramusic/domain/models/cover_resource.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/domain/repositories/platform_cache_repository.dart';
import 'package:noramusic/features/library/application/audio_file_format.dart';
import 'package:noramusic/features/library/application/cover_artwork.dart';
import 'package:noramusic/features/library/application/download_rules.dart';
import 'package:noramusic/infrastructure/network/catalog_http_client.dart';
import 'package:noramusic/infrastructure/network/catalog_network_image.dart';
import 'package:noramusic/infrastructure/network/catalog_network_providers.dart';
import 'package:path/path.dart' as p;

export 'cover_artwork.dart'
    show
        coverMimeType,
        hasCoverMinimumDimension,
        isWebpCoverBytes,
        minimumEmbeddedCoverDimension;

final class MetadataOutcome {
  const MetadataOutcome({this.pendingReason, this.checksum});
  final String? pendingReason;
  final String? checksum;
}

abstract interface class DownloadMetadataService {
  Future<MetadataOutcome> process(
    Track track,
    String path,
    DownloadRules rules,
    ServiceCall call,
  );
}

abstract interface class DownloadTagWriter {
  Future<void> write(
    File file, {
    String? title,
    String? artist,
    String? album,
    String? lyrics,
    Uint8List? cover,
    String? coverMime,
  });
}

final class AndroidDownloadTagWriter implements DownloadTagWriter {
  const AndroidDownloadTagWriter();
  static const _channel = MethodChannel('noramusic/download_tags');

  @override
  Future<void> write(
    File file, {
    String? title,
    String? artist,
    String? album,
    String? lyrics,
    Uint8List? cover,
    String? coverMime,
  }) async {
    final written = await _channel.invokeMethod<bool>('write', {
      'path': file.path,
      'deadline': DateTime.now().millisecondsSinceEpoch + 60000,
      'title': title,
      'artist': artist,
      'album': album,
      'lyrics': lyrics,
      'cover': cover,
      'coverMime': coverMime,
    });
    if (written != true) throw StateError('Audio tags not verified');
  }
}

final downloadMetadataServiceProvider = Provider<DownloadMetadataService>((
  ref,
) {
  final catalog = ref.watch(musicCatalogRepositoryProvider);
  final cache = ref.watch(platformCacheRepositoryProvider);
  final scheduler = ref.watch(platformRequestSchedulerProvider);
  return FileDownloadMetadataService(
    loadDetails: (track, scope) =>
        catalog.trackDetails(track.key, scope: scope),
    loadLyrics: (track, scope) => catalog.lyrics(track, scope: scope),
    loadCover: (track, scope) async {
      CoverResource? resource;
      try {
        resource = await catalog.cover(track, scope: scope);
      } catch (_) {
        // Most sources do not expose a dedicated cover operation. Their
        // inline URL is still usable after upgrading its thumbnail variant.
        if (scope.isCancelled) rethrow;
      }
      for (final uri in downloadCoverUris(track, resource?.uri)) {
        try {
          final identity = CacheIdentity(
            platform: track.key.sourceCode.value,
            // Bump this when the minimum embedded cover quality changes so an
            // older thumbnail is never reused from the image cache.
            adapterVersion: '3',
            resourceType: 'coverImage',
            parameters: {'url': uri.toString()},
            varyFingerprint: CatalogNetworkImage.userAgent,
          );
          final snapshot = await cache.get(
            identity,
            scope: scope,
            validate: (body) => decodeDownloadCover(body),
            load: (conditional, shared) async {
              final client = CatalogHttpClient(
                scheduler: scheduler,
                allowedHosts: {uri.host},
              );
              try {
                return await client.get(
                  uri,
                  platform: track.key.sourceCode.value,
                  scope: shared,
                  attempts: HttpAttemptBudget(),
                  headers: {
                    'user-agent': CatalogNetworkImage.userAgent,
                    ...conditional,
                  },
                  priority: RequestPriority.metadata,
                  decodeBody: base64Encode,
                );
              } finally {
                client.close();
              }
            },
          );
          final entry = snapshot.entry;
          if (entry == null) continue;
          return decodeDownloadCover(entry.body);
        } catch (_) {
          if (scope.isCancelled) rethrow;
        }
      }
      return null;
    },
    writer: const AndroidDownloadTagWriter(),
  );
});

typedef MetadataTrackLoader = Future<Track> Function(Track, RequestScope);
typedef MetadataLyricsLoader = Future<LyricsDocument?> Function(
  Track,
  RequestScope,
);
typedef MetadataCoverLoader = Future<Uint8List?> Function(Track, RequestScope);

final class FileDownloadMetadataService implements DownloadMetadataService {
  const FileDownloadMetadataService({
    required this.loadDetails,
    required this.loadLyrics,
    required this.loadCover,
    required this.writer,
  });

  final MetadataTrackLoader loadDetails;
  final MetadataLyricsLoader loadLyrics;
  final MetadataCoverLoader loadCover;
  final DownloadTagWriter writer;

  @override
  Future<MetadataOutcome> process(
    Track track,
    String path,
    DownloadRules rules,
    ServiceCall call,
  ) async {
    if (!rules.needsMetadata) return const MetadataOutcome();
    final cancellation = CancellationSignal();
    unawaited(call.token.whenCancel.then((_) => cancellation.cancel()));
    RequestScope scope(String purpose) => RequestScope(
      requestId: 'download-metadata-$purpose-${track.key}',
      generation: 0,
      deadline: DateTime.now().toUtc().add(const Duration(seconds: 25)),
      cancellation: cancellation,
      forceRefresh: rules.cover && (purpose == 'details' || purpose == 'cover'),
      priority: RequestPriority.metadata,
    );
    final missing = <String>[];
    var details = track;
    // Recent-playback entries are persisted catalog snapshots.  They often
    // already contain an album and a thumbnail URL, which used to make us
    // skip the details request entirely.  Refresh details whenever a cover
    // is being embedded so the cover loader can see the provider's canonical
    // image URL instead of blindly reusing that stale thumbnail.
    final requiresBasicDetails = rules.basic && track.album == null;
    if (requiresBasicDetails || rules.cover) {
      try {
        final fresh = await call.wait(
          loadDetails(
            track,
            scope('details'),
          ).timeout(const Duration(seconds: 25)),
        );
        if (fresh.key == track.key) details = fresh;
      } on ServiceFailure {
        // Metadata fields are independent. A transient details failure must
        // not prevent the cover and lyrics from being embedded in the audio.
        // Keep the original snapshot as the best available source.
        if (cancellation.isCancelled) rethrow;
        missing.add('歌曲资料');
      } catch (_) {
        if (rules.basic && track.album == null) {
          missing.add('歌曲资料');
        }
      }
    }
    call.check();
    String? title;
    String? artist;
    String? album;
    if (rules.basic) {
      title = details.title;
      artist = details.artists
          .where((value) => value != ArtistRef.unknown)
          .map((value) => value.name)
          .join(', ');
      album = details.album?.title;
      if (artist.isEmpty) missing.add('艺人');
      if (album == null || album.isEmpty) missing.add('专辑');
    }
    Uint8List? cover;
    if (rules.cover) {
      try {
        final coverScope = scope('cover');
        cover = await call.wait(
          loadCover(details, coverScope).timeout(const Duration(seconds: 25)),
        );
        // Details may replace a task's original high-resolution URL with a
        // provider thumbnail.  Retry with the persisted task snapshot so a
        // low-resolution details cover cannot hide a valid download cover.
        if (cover == null &&
            details.coverUrl != track.coverUrl &&
            track.coverUrl != null) {
          cover = await call.wait(
            loadCover(track, coverScope).timeout(const Duration(seconds: 25)),
          );
        }
        if (cover == null || cover.isEmpty || cover.length > 5 * 1024 * 1024) {
          cover = null;
          missing.add('封面');
        }
      } on ServiceFailure {
        // Cover is best effort. Keep the audio and lyrics usable when the
        // cover endpoint is temporarily unavailable.
        if (cancellation.isCancelled) rethrow;
        missing.add('封面');
      } catch (_) {
        missing.add('封面');
      }
    }
    String? lrc;
    if (rules.lyrics || rules.separateLrc) {
      try {
        final document = await call.wait(
          loadLyrics(
            details,
            scope('lyrics'),
          ).timeout(const Duration(seconds: 25)),
        );
        if (document == null || document.lines.isEmpty) {
          missing.add('歌词');
        } else {
          lrc = encodeLrc(document);
          if (rules.lyricFormat == '逐字歌词') {
            missing.add('逐字歌词（已保存标准LRC歌词）');
          }
        }
      } on ServiceFailure {
        // Keep the cover and basic tags usable when the lyrics endpoint is
        // temporarily unavailable. The pending reason makes this retryable.
        if (cancellation.isCancelled) rethrow;
        missing.add('歌词');
      } catch (_) {
        missing.add('歌词');
      }
    }
    call.check();
    final source = File(path);
    if (!await source.exists()) {
      throw FileSystemException('Audio file missing', path);
    }
    final extension = p.extension(path).toLowerCase();
    final writeTags =
        title != null ||
        (artist?.isNotEmpty ?? false) ||
        (album?.isNotEmpty ?? false) ||
        cover != null ||
        (rules.lyrics && lrc != null);
    String? checksum;
    if (writeTags) {
      if (!{'.mp3', '.flac', '.m4a'}.contains(extension)) {
        missing.add('此音频格式的标签写入');
      } else {
        final temp = File(
          '$path.tag-${DateTime.now().microsecondsSinceEpoch}$extension',
        );
        try {
          await source.copy(temp.path);
          call.check();
          await call.wait(
            writer
                .write(
                  temp,
                  title: title,
                  artist: artist?.isEmpty == true ? null : artist,
                  album: album,
                  lyrics: rules.lyrics ? lrc : null,
                  cover: cover,
                  coverMime: cover == null ? null : coverMimeType(cover),
                )
                .timeout(const Duration(seconds: 65)),
          );
          call.check();
          final handle = await temp.open();
          try {
            audioExtension(await handle.read(16));
          } finally {
            await handle.close();
          }
          checksum = (await call.wait(sha256.bind(temp.openRead()).first))
              .toString();
          call.check();
          await _replaceTaggedFile(temp, source);
        } finally {
          if (await temp.exists()) await temp.delete();
        }
      }
    }
    if (rules.separateLrc && lrc != null) {
      final target = File(p.setExtension(path, '.lrc'));
      final temp = File(
        '${target.path}.part-${DateTime.now().microsecondsSinceEpoch}',
      );
      try {
        await temp.writeAsString(lrc, flush: true);
        call.check();
        await _replaceTaggedFile(temp, target);
      } finally {
        if (await temp.exists()) await temp.delete();
      }
    }
    cancellation.cancel();
    return MetadataOutcome(
      pendingReason: missing.isEmpty ? null : missing.toSet().join('、'),
      checksum: checksum,
    );
  }
}

/// Replaces a published download after the temporary copy has been fully
/// written and verified. Android normally performs an atomic POSIX rename,
/// but some vendor file systems reject renaming over an existing path. In
/// that case remove only the already-verified original and retry the rename.
/// The original is never touched before the temporary copy passes tag and
/// checksum validation above.
Future<void> _replaceTaggedFile(File temp, File source) async {
  try {
    await temp.rename(source.path);
    return;
  } on FileSystemException {
    if (!await temp.exists() && await source.exists()) return;
    if (!await source.exists()) rethrow;
    await source.delete();
    await temp.rename(source.path);
  }
}

String encodeLrc(LyricsDocument lyrics) {
  String stamp(Duration value) {
    final hundredths = value.inMilliseconds ~/ 10;
    final minutes = hundredths ~/ 6000;
    final seconds = hundredths % 6000 ~/ 100;
    return '[${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}.${(hundredths % 100).toString().padLeft(2, '0')}]';
  }

  return '${lyrics.lines.map((line) => '${stamp(line.start)}${line.text}').join('\n')}\n';
}

/// Validate cached images before reuse so a persisted thumbnail is evicted and
/// fetched again instead of remaining a fresh, unusable cover forever.
Uint8List decodeDownloadCover(String body) {
  final bytes = base64Decode(body);
  if (!isDownloadCoverBytes(bytes) ||
      !hasCoverMinimumDimension(
        bytes,
        minimum: minimumEmbeddedCoverDimension,
      )) {
    throw const FormatException('Download cover is below the minimum size');
  }
  return bytes;
}

/// Returns the preferred cover URLs for embedding into a downloaded file.
///
/// Search and playlist APIs commonly return a small thumbnail while a catalog
/// cover operation may return a dedicated image. Keep both paths, but upgrade
/// known thumbnail URL formats before downloading the inline fallback.
List<Uri> downloadCoverUris(Track track, Uri? resourceUri) {
  final result = <Uri>[];
  void add(Uri? value) {
    if (value != null && !result.contains(value)) result.add(value);
  }

  // A dedicated cover endpoint can still return the same thumbnail URL as
  // the track payload. Upgrade every provider URL before trying its raw form
  // so a low-resolution response cannot win merely because it appears first.
  add(upgradeDownloadCoverUri(resourceUri));
  add(resourceUri);
  add(upgradeDownloadCoverUri(track.coverUrl));
  add(track.coverUrl);
  return List.unmodifiable(result);
}

Uri? upgradeDownloadCoverUri(Uri? uri) {
  if (uri == null) return null;
  final host = uri.host.toLowerCase();
  if (host == 'y.gtimg.cn' || host.endsWith('.gtimg.cn')) {
    final path = uri.path.replaceFirst(
      RegExp(r'T002R\d+x\d+M000', caseSensitive: false),
      'T002R800x800M000',
    );
    return uri.replace(path: path);
  }
  if (host == 'music.126.net' || host.endsWith('.music.126.net')) {
    return uri.replace(
      scheme: 'https',
      queryParameters: {...uri.queryParameters, 'param': '1000y1000'},
    );
  }
  if (host == 'imge.kugou.com') {
    final path = uri.path.replaceFirst(
      RegExp(r'/(?:100|200|300|400|500|800)(?=/)'),
      '/800',
    );
    return uri.replace(path: path);
  }
  if (host == 'kuwo.cn' || host.endsWith('.kuwo.cn')) {
    // Kuwo's 120/300/500 variants are thumbnails. The 0 variant serves the
    // original album artwork (often 2048x2048) for embedding in downloads.
    final path = uri.path.replaceFirst(RegExp(r'/\d+(?=/)'), '/0');
    return uri.replace(path: path);
  }
  return uri;
}

bool isDownloadCoverBytes(Uint8List bytes) {
  final jpeg =
      bytes.length > 3 &&
      bytes[0] == 0xff &&
      bytes[1] == 0xd8 &&
      bytes[2] == 0xff;
  final png =
      bytes.length > 8 &&
      bytes[0] == 0x89 &&
      bytes[1] == 0x50 &&
      bytes[2] == 0x4e &&
      bytes[3] == 0x47;
  return bytes.length <= 5 * 1024 * 1024 &&
      (jpeg || png || isWebpCoverBytes(bytes));
}
