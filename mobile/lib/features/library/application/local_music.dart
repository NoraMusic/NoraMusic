import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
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

final class LocalAudioFile {
  const LocalAudioFile({
    required this.track,
    required this.path,
    required this.origin,
  });
  final Track track;
  final String path;
  final LocalAudioOrigin origin;

  Track withDownloadMetadata(Track? downloaded) {
    if (downloaded == null || origin != LocalAudioOrigin.download) return track;
    return Track(
      key: track.key,
      title: downloaded.title,
      artists: downloaded.artists,
      album: downloaded.album,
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
  LocalMusicRepository(this.directories);
  final LocalAudioDirectories directories;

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
                title: title,
                artists: const [ArtistRef.unknown],
                sourceLabel: 'local',
                createdAt: now,
                updatedAt: now,
              ),
              path: path,
              origin: origin,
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
      if (file.track.key == key && await File(file.path).exists()) {
        return File(file.path).uri;
      }
    }
    throw FileSystemException('本地音频已移动、被清理或不可读取');
  }

  void _check(CancellationSignal cancellation) {
    if (cancellation.isCancelled) throw const LocalScanCancelled();
  }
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
