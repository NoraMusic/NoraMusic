import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/domain/models/lyrics.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/features/library/application/audio_file_format.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

final localAudioDirectoriesProvider = Provider<LocalAudioDirectories>((ref) {
  return LocalAudioDirectories(
    downloads: () async {
      final root = await getApplicationDocumentsDirectory();
      return Directory(p.join(root.path, 'NoraMusic', 'downloads'));
    },
    cache: () async {
      final root = await getTemporaryDirectory();
      return Directory(p.join(root.path, 'NoraMusic', 'audio-cache'));
    },
  );
});

final class LocalAudioDirectories {
  const LocalAudioDirectories({required this.downloads, required this.cache});
  final Future<Directory> Function() downloads;
  final Future<Directory> Function() cache;
}

enum LocalAudioOrigin { download, cache }

final class LocalAudioHeader {
  const LocalAudioHeader({
    this.format,
    this.encoding,
    this.bitrateKbps,
    this.sampleRateHz,
    this.bitsPerSample,
    this.channels,
    this.trackLengthSeconds,
    this.lossless,
  });
  final String? format;
  final String? encoding;
  final String? bitrateKbps;
  final String? sampleRateHz;
  final String? bitsPerSample;
  final String? channels;
  final String? trackLengthSeconds;
  final bool? lossless;
}

final class LocalAudioTags {
  const LocalAudioTags({
    this.title,
    this.artist,
    this.album,
    this.lyrics,
    this.artwork,
    this.header,
  });
  final String? title;
  final String? artist;
  final String? album;
  final String? lyrics;
  final Uint8List? artwork;
  final LocalAudioHeader? header;
}

abstract interface class LocalTagReader {
  Future<LocalAudioTags?> read(File file);
}

final class AndroidLocalTagReader implements LocalTagReader {
  const AndroidLocalTagReader();
  static const _channel = MethodChannel('noramusic/download_tags');

  @override
  Future<LocalAudioTags?> read(File file) async {
    if (!{
      '.mp3',
      '.flac',
      '.m4a',
    }.contains(p.extension(file.path).toLowerCase())) {
      return null;
    }
    final data = await _channel.invokeMapMethod<String, dynamic>('read', {
      'path': file.path,
      'deadline': DateTime.now().millisecondsSinceEpoch + 5000,
    });
    if (data == null) return null;
    return LocalAudioTags(
      title: data['title'] as String?,
      artist: data['artist'] as String?,
      album: data['album'] as String?,
      lyrics: data['lyrics'] as String?,
      artwork: data['artwork'] as Uint8List?,
      header: LocalAudioHeader(
        format: data['format'] as String?,
        encoding: data['encoding'] as String?,
        bitrateKbps: data['bitrate'] as String?,
        sampleRateHz: data['sampleRate'] as String?,
        bitsPerSample: data['bitsPerSample'] as String?,
        channels: data['channels'] as String?,
        trackLengthSeconds: data['trackLength'] as String?,
        lossless: data['lossless'] as bool?,
      ),
    );
  }
}

final class LocalAudioFile {
  const LocalAudioFile({
    required this.track,
    required this.path,
    required this.origin,
    this.tags,
    this.verified = false,
  });
  final Track track;
  final String path;
  final LocalAudioOrigin origin;
  final LocalAudioTags? tags;
  final bool verified;

  Track withDownloadMetadata(Track? downloaded) {
    if (downloaded == null || origin != LocalAudioOrigin.download) return track;
    return Track(
      key: track.key,
      title: downloaded.title,
      artists: downloaded.artists,
      album: downloaded.album ?? track.album,
      duration: downloaded.duration,
      coverUrl: downloaded.coverUrl,
      sourceLabel: 'local',
      createdAt: track.createdAt,
      updatedAt: track.updatedAt,
    );
  }
}

final localMusicRepositoryProvider = Provider<LocalMusicRepository>((ref) {
  return LocalMusicRepository(ref.watch(localAudioDirectoriesProvider));
});

final class LocalMusicRepository {
  LocalMusicRepository(
    this.directories, {
    this.tags = const AndroidLocalTagReader(),
  });
  final LocalAudioDirectories directories;
  final LocalTagReader tags;

  static const _extensions = {'.mp3', '.flac', '.ogg', '.wav', '.m4a', '.aac'};

  Future<List<LocalAudioFile>> scan(CancellationSignal cancellation) async {
    final results = <LocalAudioFile>[];
    final seen = <String>{};
    for (final (origin, getDirectory) in [
      (LocalAudioOrigin.download, directories.downloads),
      (LocalAudioOrigin.cache, directories.cache),
    ]) {
      _check(cancellation);
      final root = await getDirectory().timeout(const Duration(seconds: 5));
      if (!await root.exists()) continue;
      await for (final entity in root.list(
        recursive: true,
        followLinks: false,
      )) {
        _check(cancellation);
        if (entity is! File) continue;
        final path = p.normalize(entity.absolute.path);
        if (!_extensions.contains(p.extension(path).toLowerCase()) ||
            !seen.add(path)) {
          continue;
        }
        try {
          if (await entity.length() == 0) continue;
          final handle = await entity.open();
          List<int> header;
          try {
            header = await handle.read(16);
          } finally {
            await handle.close();
          }
          audioExtension(header);
          _check(cancellation);
          LocalAudioTags? metadata;
          var verified = false;
          if (origin == LocalAudioOrigin.cache) {
            try {
              final record = File(p.setExtension(path, '.json'));
              final evidence = jsonDecode(
                await record.readAsString(),
              ) as Map<String, dynamic>;
              verified =
                  evidence['validator'] == 1 &&
                  evidence['file'] == p.basename(path) &&
                  evidence['length'] == await entity.length() &&
                  evidence['checksum'] ==
                      (await sha256
                              .bind(entity.openRead())
                              .first
                              .timeout(const Duration(seconds: 15)))
                          .toString();
              if (verified) {
                metadata = LocalAudioTags(
                  title: evidence['title'] as String?,
                  artist: (evidence['artists'] as List?)?.join(' / '),
                );
              }
            } catch (_) {
              verified = false;
            }
          }
          if (origin == LocalAudioOrigin.download) {
            try {
              metadata = await tags
                  .read(entity)
                  .timeout(const Duration(seconds: 5));
            } catch (_) {
              // Untagged and unsupported files remain playable.
            }
          }
          _check(cancellation);
          final name = p.basenameWithoutExtension(path);
          final title = name.trim().isEmpty ? p.basename(path) : name;
          final key = SongKey(
            sourceCode: SourceCode.local,
            remoteSongId: sha256.convert(utf8.encode(path)).toString(),
          );
          final now = DateTime.now().toUtc();
          results.add(
            LocalAudioFile(
              track: Track(
                key: key,
                title: metadata?.title?.trim().isNotEmpty == true
                    ? metadata!.title!.trim()
                    : title,
                artists: metadata?.artist?.trim().isNotEmpty == true
                    ? [ArtistRef(name: metadata!.artist!.trim())]
                    : const [ArtistRef.unknown],
                album: metadata?.album?.trim().isNotEmpty == true
                    ? AlbumRef(title: metadata!.album!.trim())
                    : null,
                sourceLabel: 'local',
                createdAt: now,
                updatedAt: now,
              ),
              path: path,
              origin: origin,
              tags: metadata,
              verified: verified,
            ),
          );
        } on FileSystemException {
          // Files can disappear while a cache is being cleared or downloaded.
        } on FormatException {
          // A matching extension alone does not make a file playable.
        }
      }
    }
    results.sort((a, b) => a.track.title.compareTo(b.track.title));
    return results;
  }

  Future<LyricsDocument?> lyrics(
    SongKey key,
    List<LocalAudioFile> files,
    CancellationSignal cancellation,
  ) async {
    _check(cancellation);
    final file =
        files.where((item) => item.track.key == key).firstOrNull ??
        (await scan(cancellation))
            .where((item) => item.track.key == key)
            .firstOrNull;
    if (file == null) throw FileSystemException('Local audio missing');
    final sidecar = File(p.setExtension(file.path, '.lrc'));
    if (await sidecar.exists() && await sidecar.length() <= 2 * 1024 * 1024) {
      final bytes = await sidecar.readAsBytes().timeout(
        const Duration(seconds: 5),
      );
      _check(cancellation);
      final text = utf8.decode(bytes, allowMalformed: true);
      final parsed = parseLocalLyrics(key, text);
      if (parsed != null) return parsed;
    }
    var embedded = file.tags?.lyrics;
    if (embedded == null || embedded.trim().isEmpty) {
      try {
        embedded =
            (await tags
                    .read(File(file.path))
                    .timeout(const Duration(seconds: 5)))
                ?.lyrics;
      } catch (_) {
        // Sidecar and embedded lyrics are both optional.
      }
    }
    _check(cancellation);
    return embedded == null ? null : parseLocalLyrics(key, embedded);
  }

  Future<Uri> resolve(SongKey key) async {
    if (key.sourceCode != SourceCode.local) {
      throw ArgumentError.value(key, 'key', 'Not a local song');
    }
    final cancellation = CancellationSignal();
    final files = await scan(cancellation).timeout(
      const Duration(seconds: 20),
      onTimeout: () {
        cancellation.cancel();
        throw TimeoutException('本地文件检索超时');
      },
    );
    for (final file in files) {
      if (file.track.key == key &&
          (file.origin == LocalAudioOrigin.download || file.verified) &&
          await File(file.path).exists()) {
        return File(file.path).uri;
      }
    }
    throw FileSystemException('本地音频已移动、被清理或不可读取');
  }

  void _check(CancellationSignal cancellation) {
    if (cancellation.isCancelled) throw const LocalScanCancelled();
  }
}

LyricsDocument? parseLocalLyrics(SongKey key, String text) {
  final stamps = RegExp(r'\[(\d{1,3}):(\d{2})(?:[.:](\d{1,3}))?\]');
  final lines = <LyricLine>[];
  final untimed = <String>[];
  for (final raw in text.replaceFirst('\uFEFF', '').split(RegExp(r'\r?\n'))) {
    final matches = stamps.allMatches(raw).toList();
    final value = raw.replaceAll(stamps, '').trim();
    if (value.isEmpty) continue;
    if (matches.isEmpty) {
      if (!raw.trimLeft().startsWith('[')) untimed.add(value);
      continue;
    }
    for (final match in matches) {
      final fraction = match.group(3) ?? '';
      final milliseconds = fraction.isEmpty
          ? 0
          : int.parse(fraction.padRight(3, '0'));
      lines.add(
        LyricLine(
          start: Duration(
            minutes: int.parse(match.group(1)!),
            seconds: int.parse(match.group(2)!),
            milliseconds: milliseconds,
          ),
          text: value,
        ),
      );
    }
  }
  if (lines.isEmpty && untimed.isNotEmpty) {
    lines.add(LyricLine(start: Duration.zero, text: untimed.join('\n')));
  }
  if (lines.isEmpty) return null;
  lines.sort((a, b) => a.start.compareTo(b.start));
  return LyricsDocument(
    trackKey: key,
    lines: lines,
    fetchedAt: DateTime.now().toUtc(),
  );
}

final class LocalScanCancelled implements Exception {
  const LocalScanCancelled();
}

final class LocalMusicState {
  const LocalMusicState({
    this.files = const [],
    this.scanning = false,
    this.scanned = false,
    this.error,
  });
  final List<LocalAudioFile> files;
  final bool scanning;
  final bool scanned;
  final String? error;
}

final localMusicProvider =
    NotifierProvider<LocalMusicNotifier, LocalMusicState>(
      LocalMusicNotifier.new,
    );

class LocalMusicNotifier extends Notifier<LocalMusicState> {
  CancellationSignal? _pending;
  int _generation = 0;

  @override
  LocalMusicState build() {
    ref.onDispose(cancel);
    return const LocalMusicState();
  }

  void cancel() {
    _generation++;
    _pending?.cancel();
    _pending = null;
    if (ref.mounted && state.scanning) {
      state = LocalMusicState(files: state.files, scanned: state.scanned);
    }
  }

  Future<void> refresh() async {
    cancel();
    final generation = _generation;
    final cancellation = _pending = CancellationSignal();
    state = LocalMusicState(
      files: state.files,
      scanned: state.scanned,
      scanning: true,
    );
    try {
      final files = await ref
          .read(localMusicRepositoryProvider)
          .scan(cancellation)
          .timeout(const Duration(seconds: 30));
      if (ref.mounted &&
          generation == _generation &&
          !cancellation.isCancelled) {
        state = LocalMusicState(files: files, scanned: true);
      }
    } on LocalScanCancelled {
      // Cancellation retains the last complete result.
    } catch (_) {
      if (ref.mounted &&
          generation == _generation &&
          !cancellation.isCancelled) {
        state = LocalMusicState(
          files: state.files,
          scanned: state.scanned,
          error: '扫描失败，请重试',
        );
      }
    } finally {
      cancellation.cancel();
      if (identical(_pending, cancellation)) _pending = null;
    }
  }
}
