import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/core/services/service_support.dart';
import 'package:noramusic/data/catalog/catalog_providers.dart';
import 'package:noramusic/domain/models/lyrics.dart';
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
      final resource = await catalog.cover(track, scope: scope);
      final uri = resource?.uri ?? track.coverUrl;
      if (uri == null) return null;
      final identity = CacheIdentity(
        platform: track.key.sourceCode.value,
        adapterVersion: '1',
        resourceType: 'coverImage',
        parameters: {'url': uri.toString()},
        varyFingerprint: CatalogNetworkImage.userAgent,
      );
      final snapshot = await cache.get(
        identity,
        scope: scope,
        validate: (body) {
          if (base64Decode(body).isEmpty) {
            throw const FormatException('Empty cover');
          }
        },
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
      if (snapshot.entry == null) return null;
      final bytes = Uint8List.fromList(base64Decode(snapshot.entry!.body));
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
      return bytes.length <= 5 * 1024 * 1024 && (jpeg || png) ? bytes : null;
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
      priority: RequestPriority.metadata,
    );
    final missing = <String>[];
    var details = track;
    if ((rules.basic && track.album == null) ||
        (rules.cover && track.coverUrl == null)) {
      try {
        final fresh = await call.wait(
          loadDetails(
            track,
            scope('details'),
          ).timeout(const Duration(seconds: 25)),
        );
        if (fresh.key == track.key) details = fresh;
      } on ServiceFailure {
        rethrow;
      } catch (_) {
        missing.add('歌曲资料');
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
        if (rules.lyricFormat == '逐字歌词') {
          missing.add('逐字歌词（来源仅有逐行时间）');
        } else if (document == null || document.lines.isEmpty) {
          missing.add('歌词');
        } else {
          lrc = encodeLrc(document);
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
