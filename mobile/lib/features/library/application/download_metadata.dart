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
import 'package:noramusic/features/library/application/download_rules.dart';
import 'package:noramusic/infrastructure/network/catalog_http_client.dart';
import 'package:noramusic/infrastructure/network/catalog_network_image.dart';
import 'package:noramusic/infrastructure/network/catalog_network_providers.dart';
import 'package:path/path.dart' as p;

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
        // A cover refresh is best effort when the snapshot already has the
        // basic metadata.  Keep the original URL available to the cover
        // loader during a transient details failure.
        if (requiresBasicDetails) rethrow;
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
        cover = await call.wait(
          loadCover(
            details,
            scope('cover'),
          ).timeout(const Duration(seconds: 25)),
        );
        if (cover == null || cover.isEmpty || cover.length > 5 * 1024 * 1024) {
          cover = null;
          missing.add('封面');
        }
      } on ServiceFailure {
        rethrow;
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
        rethrow;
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
                  coverMime: cover == null
                      ? null
                      : (cover.length > 3 &&
                                cover[0] == 0x89 &&
                                cover[1] == 0x50
                            ? 'image/png'
                            : 'image/jpeg'),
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
          await temp.rename(source.path);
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
        await temp.rename(target.path);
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

String encodeLrc(LyricsDocument lyrics) {
  String stamp(Duration value) {
    final hundredths = value.inMilliseconds ~/ 10;
    final minutes = hundredths ~/ 6000;
    final seconds = hundredths % 6000 ~/ 100;
    return '[${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}.${(hundredths % 100).toString().padLeft(2, '0')}]';
  }

  return '${lyrics.lines.map((line) => '${stamp(line.start)}${line.text}').join('\n')}\n';
}

bool hasCoverMinimumDimension(Uint8List bytes, {required int minimum}) {
  final dimensions = _coverDimensions(bytes);
  return dimensions != null &&
      dimensions.$1 >= minimum &&
      dimensions.$2 >= minimum;
}

/// Validate cached images before reuse so a persisted thumbnail is evicted and
/// fetched again instead of remaining a fresh, unusable cover forever.
Uint8List decodeDownloadCover(String body) {
  final bytes = base64Decode(body);
  if (!isDownloadCoverBytes(bytes) ||
      !hasCoverMinimumDimension(bytes, minimum: 800)) {
    throw const FormatException('Download cover must be at least 800x800');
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
  return bytes.length <= 5 * 1024 * 1024 && (jpeg || png);
}

(int, int)? _coverDimensions(Uint8List bytes) {
  if (bytes.length >= 24 &&
      bytes[0] == 0x89 &&
      bytes[1] == 0x50 &&
      bytes[2] == 0x4e &&
      bytes[3] == 0x47 &&
      bytes[12] == 0x49 &&
      bytes[13] == 0x48 &&
      bytes[14] == 0x44 &&
      bytes[15] == 0x52) {
    final width = _u32(bytes, 16);
    final height = _u32(bytes, 20);
    return width > 0 && height > 0 ? (width, height) : null;
  }
  if (bytes.length < 4 || bytes[0] != 0xff || bytes[1] != 0xd8) return null;
  var offset = 2;
  while (offset + 9 < bytes.length) {
    if (bytes[offset] != 0xff) {
      offset++;
      continue;
    }
    while (offset < bytes.length && bytes[offset] == 0xff) {
      offset++;
    }
    if (offset >= bytes.length) return null;
    final marker = bytes[offset++];
    if (marker == 0xd9 || marker == 0xda) return null;
    if (offset + 1 >= bytes.length) return null;
    final length = (bytes[offset] << 8) | bytes[offset + 1];
    if (length < 2 || offset + length > bytes.length) return null;
    final isFrame =
        marker >= 0xc0 && marker <= 0xc3 ||
        marker >= 0xc5 && marker <= 0xc7 ||
        marker >= 0xc9 && marker <= 0xcb ||
        marker >= 0xcd && marker <= 0xcf;
    if (isFrame && length >= 7) {
      final height = (bytes[offset + 3] << 8) | bytes[offset + 4];
      final width = (bytes[offset + 5] << 8) | bytes[offset + 6];
      return width > 0 && height > 0 ? (width, height) : null;
    }
    offset += length;
  }
  return null;
}

int _u32(Uint8List bytes, int offset) =>
    (bytes[offset] << 24) |
    (bytes[offset + 1] << 16) |
    (bytes[offset + 2] << 8) |
    bytes[offset + 3];
