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
import 'package:noramusic/features/library/application/library_persistence.dart';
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

enum LocalAudioOrigin { download }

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
  Future<LocalAudioTags?> read(File file, {bool includeArtwork = true});
}

final class AndroidLocalTagReader implements LocalTagReader {
  const AndroidLocalTagReader();
  static const _channel = MethodChannel('noramusic/download_tags');

  @override
  Future<LocalAudioTags?> read(File file, {bool includeArtwork = true}) async {
    if (!{
      '.mp3',
      '.flac',
      '.m4a',
    }.contains(p.extension(file.path).toLowerCase())) {
      return null;
    }
    final data = await _channel.invokeMapMethod<String, dynamic>('read', {
      'path': file.path,
      'includeArtwork': includeArtwork,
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
    this.sourceTrack,
  });
  final Track track;
  final String path;
  final LocalAudioOrigin origin;
  final LocalAudioTags? tags;
  final Track? sourceTrack;

  Track withDownloadMetadata(Track? downloaded) {
    downloaded ??= sourceTrack;
    if (downloaded == null) return track;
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
  return LocalMusicRepository(
    ref.watch(localAudioDirectoriesProvider),
    persistence: ref.watch(libraryPersistenceProvider),
  );
});

final localAudioTagsProvider = FutureProvider.autoDispose
    .family<LocalAudioTags?, LocalAudioFile>(
      (ref, file) => ref.watch(localMusicRepositoryProvider).readTags(file),
    );

/// Reads tags from the managed audio file for playback. The repository keeps
/// the full read cached by the file fingerprint, while the inventory summary
/// remains lightweight and omits artwork.
final localEmbeddedTagsProvider = FutureProvider.autoDispose
    .family<LocalAudioTags?, SongKey>((ref, key) {
      ref.watch(
        localMusicProvider.select(
          (state) => state.files
              .where(
                (file) => file.track.key == key || file.sourceTrack?.key == key,
              )
              .firstOrNull
              ?.track
              .updatedAt,
        ),
      );
      return ref.watch(localMusicRepositoryProvider).readEmbeddedTags(key);
    });

final class LocalMusicRepository {
  LocalMusicRepository(
    this.directories, {
    this.tags = const AndroidLocalTagReader(),
    this.persistence,
  }) {
    try {
      final document = persistence?.read(_indexKey);
      if (document?['version'] != 1) return;
      final sources = _downloadSources();
      for (final value in document!['files'] as List) {
        try {
          final data = Map<String, dynamic>.from(value as Map);
          if (data['origin'] != LocalAudioOrigin.download.name) continue;
          final entry = _LocalIndexEntry.fromJson(
            data,
            sourceTrack: sources[p.normalize(data['path'] as String)],
          );
          _index[entry.file.path] = entry;
        } catch (_) {
          // The index is disposable; one malformed entry must not hide others.
        }
      }
    } catch (_) {
      // A fresh inventory repairs an unreadable index.
    }
  }
  final LocalAudioDirectories directories;
  final LocalTagReader tags;
  final LibraryPersistence? persistence;
  static const _indexKey = 'local-audio-index';
  final _index = <String, _LocalIndexEntry>{};
  final _tagReads = <(String, int, int, int), Future<LocalAudioTags?>>{};
  DateTime? _lastScan;
  int _scanGeneration = 0;
  int _inventoryRevision = 0;

  static const _extensions = {'.mp3', '.flac', '.ogg', '.wav', '.m4a', '.aac'};

  List<LocalAudioFile> get cachedFiles => _sorted(_index.values);

  bool get needsRefresh =>
      _lastScan == null ||
      DateTime.now().difference(_lastScan!) >= const Duration(seconds: 30);

  void invalidate() {
    _inventoryRevision++;
    _lastScan = null;
    _tagReads.clear();
  }

  static List<LocalAudioFile> _sorted(Iterable<_LocalIndexEntry> entries) =>
      entries.map((entry) => entry.file).toList()
        ..sort((a, b) => a.track.title.compareTo(b.track.title));

  Map<String, Track> _downloadSources() => {
    for (final item in persistence?.load().downloads ?? <StoredDownload>[])
      if (item.status == 'completed' && item.path != null)
        p.normalize(item.path!): item.track,
  };

  Future<List<LocalAudioFile>> scan(
    CancellationSignal cancellation, {
    void Function(List<LocalAudioFile>)? onProgress,
  }) async {
    final generation = ++_scanGeneration;
    final revision = _inventoryRevision;
    final results = <String, _LocalIndexEntry>{};
    final summaries = <String>[];
    final progressClock = Stopwatch()..start();
    final downloads = _downloadSources();
    final seen = <String>{};
    void publish() {
      _check(cancellation);
      if (generation != _scanGeneration) throw const LocalScanCancelled();
      _index.addAll(results);
      onProgress?.call(_sorted(results.values));
      progressClock.reset();
    }

    for (final (origin, getDirectory) in [
      (LocalAudioOrigin.download, directories.downloads),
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
          final stat = await entity.stat();
          if (stat.type != FileSystemEntityType.file || stat.size == 0) {
            continue;
          }
          final previous = _index[path];
          final unchanged = previous?.matches(stat) == true;
          if (!unchanged) await _readHeader(entity);
          _check(cancellation);
          LocalAudioTags? metadata = unchanged ? previous!.file.tags : null;
          final downloaded = downloads[path];
          if (downloaded != null) {
            metadata = LocalAudioTags(
              title: downloaded.title,
              artist: downloaded.artists.map((a) => a.name).join(' / '),
              album: downloaded.album?.title,
            );
          } else if (!unchanged || !previous!.summaryLoaded) {
            summaries.add(path);
          }
          _check(cancellation);
          results[path] = _LocalIndexEntry(
            file: _localFile(
              path,
              origin,
              metadata,
              sourceTrack: downloaded,
              updatedAt: stat.modified.toUtc(),
            ),
            size: stat.size,
            modified: stat.modified.microsecondsSinceEpoch,
            changed: stat.changed.microsecondsSinceEpoch,
            summaryLoaded:
                downloads.containsKey(path) ||
                (unchanged && previous!.summaryLoaded),
          );
          if (results.length == 1 || results.length % 32 == 0) publish();
        } on FileSystemException {
          // Files can disappear while a cache is being cleared or downloaded.
        } on FormatException {
          // A matching extension alone does not make a file playable.
        }
      }
    }
    // Publish the entire lightweight inventory before any native tag reads.
    publish();
    for (final path in summaries) {
      _check(cancellation);
      final entry = results[path]!;
      try {
        final metadata = await tags
            .read(File(path), includeArtwork: false)
            .timeout(const Duration(seconds: 5));
        _check(cancellation);
        results[path] = entry.withMetadata(metadata);
        if (progressClock.elapsedMilliseconds >= 100) publish();
      } on LocalScanCancelled {
        rethrow;
      } catch (_) {
        // Optional tags must not hide an otherwise readable file.
      }
    }
    publish();
    _index
      ..clear()
      ..addAll(results);
    _lastScan = revision == _inventoryRevision ? DateTime.now() : null;
    _tagReads.removeWhere((key, _) => results[key.$1]?.tagKey != key);
    try {
      await persistence?.write(_indexKey, {
        'version': 1,
        'files': results.values.map((entry) => entry.toJson()).toList(),
      });
    } catch (_) {
      // Index persistence is best effort; the audio files remain authoritative.
    }
    return _sorted(results.values);
  }

  Future<LocalAudioTags?> readTags(LocalAudioFile file) {
    final key = _index[file.path]?.tagKey ?? (file.path, 0, 0, 0);
    final existing = _tagReads.remove(key);
    if (existing != null) {
      _tagReads[key] = existing;
      return existing;
    }
    final reading = _readTags(file);
    _tagReads[key] = reading;
    while (_tagReads.length > 24) {
      _tagReads.remove(_tagReads.keys.first);
    }
    return reading;
  }

  /// Deletes a managed local audio file and removes its disposable index entry.
  Future<void> delete(LocalAudioFile file) async {
    final managed = await _managedFile(file);
    if (await managed.exists()) {
      await managed.delete();
    }
    final sidecar = File(p.setExtension(managed.path, '.lrc'));
    if (await sidecar.exists()) {
      await sidecar.delete();
    }
    _index.remove(file.path);
    _tagReads.removeWhere((key, _) => key.$1 == file.path);
    invalidate();
    try {
      await persistence?.write(_indexKey, {
        'version': 1,
        'files': _index.values.map((entry) => entry.toJson()).toList(),
      });
    } catch (_) {
      // The audio file is authoritative; a later scan repairs a stale index.
    }
  }

  Future<LocalAudioTags?> _readTags(LocalAudioFile file) async {
    if (file.tags?.artwork != null) return file.tags;
    try {
      await _managedFile(file);
      return await tags
          .read(File(file.path))
          .timeout(const Duration(seconds: 5));
    } catch (_) {
      return file.tags;
    }
  }

  /// Reads the embedded metadata for playback through the same fingerprinted
  /// cache used by [readTags]. This shares artwork and lyrics reads across
  /// inventory, player, and lyrics callers while invalidating on file change.
  Future<LocalAudioTags?> readEmbeddedTags(SongKey key) async {
    final cancellation = CancellationSignal();
    try {
      final entry = await _find(key, cancellation);
      if (entry == null) return null;
      return await readTags(entry);
    } catch (_) {
      return null;
    } finally {
      cancellation.cancel();
    }
  }

  Future<File> _managedFile(LocalAudioFile entry) async {
    return _managedPath(entry.path);
  }

  Future<File> _managedPath(String path) async {
    final root = await directories.downloads();
    final file = File(path);
    if (!p.isWithin(p.normalize(root.absolute.path), file.absolute.path) ||
        !p.isWithin(
          await root.resolveSymbolicLinks(),
          await file.resolveSymbolicLinks(),
        )) {
      throw const FileSystemException('Local audio is outside its directory');
    }
    return file;
  }

  /// Resolves an explicit download by its original catalog track.
  ///
  /// Recent-playback entries intentionally keep the catalog track rather than
  /// replacing it with the generated `SourceCode.local` key. Looking up the
  /// persisted download here keeps that playback path offline and avoids
  /// invoking a remote resolver again.
  Future<Uri?> resolveDownloaded(Track track) async {
    for (final item in _completedDownloads(track.key)) {
      try {
        final file = await _managedPath(item.path!);
        final stat = await file.stat();
        if (stat.type != FileSystemEntityType.file || stat.size == 0) {
          continue;
        }
        // The download service verifies the complete payload before it is
        // persisted. A lightweight container check keeps replay fast while
        // still rejecting stale or unrelated files.
        await _readHeader(file);
        return file.uri;
      } on Object {
        // A missing or moved download should fall through to another
        // completed candidate (or the normal remote playback path).
      }
    }
    return null;
  }

  List<StoredDownload> _completedDownloads(SongKey key) {
    final downloads = persistence?.load().downloads ?? const <StoredDownload>[];
    return downloads
        .where(
          (item) =>
              item.status == 'completed' &&
              item.path != null &&
              item.track.key == key,
        )
        .toList()
      ..sort(
        (a, b) => (b.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0))
            .compareTo(a.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0)),
      );
  }

  Future<LocalAudioFile?> _find(
    SongKey key,
    CancellationSignal cancellation,
  ) async {
    _check(cancellation);
    if (key.sourceCode != SourceCode.local) {
      // Recent playback retains the catalog identity. Its completed download
      // still owns the offline metadata, just as it owns the audio payload.
      for (final download in _completedDownloads(key)) {
        try {
          _check(cancellation);
          final file = await _managedPath(download.path!);
          final stat = await file.stat();
          if (stat.type != FileSystemEntityType.file || stat.size == 0) {
            continue;
          }
          await _readHeader(file);
          final path = p.normalize(file.absolute.path);
          final previous = _index[path];
          if (previous?.matches(stat) == true) return previous!.file;
          final entry = _localFile(
            path,
            LocalAudioOrigin.download,
            LocalAudioTags(
              title: download.track.title,
              artist: download.track.artists
                  .map((artist) => artist.name)
                  .join(' / '),
              album: download.track.album?.title,
            ),
            sourceTrack: download.track,
            updatedAt: stat.modified.toUtc(),
          );
          _index[path] = _LocalIndexEntry(
            file: entry,
            size: stat.size,
            modified: stat.modified.microsecondsSinceEpoch,
            changed: stat.changed.microsecondsSinceEpoch,
            summaryLoaded: true,
          );
          return entry;
        } on FileSystemException {
          // A removed download must not hide another completed candidate.
        } on FormatException {
          // Reject an unrelated or incomplete asset before reading its tags.
        }
      }
      return null;
    }
    final known = _index.values
        .where((entry) => entry.file.track.key == key)
        .firstOrNull
        ?.file;
    if (known != null) return known;
    // A restored playback queue may reference a song before the first scan.
    // Locate its path without reading metadata or disturbing a running scan.
    for (final (origin, getDirectory) in [
      (LocalAudioOrigin.download, directories.downloads),
    ]) {
      _check(cancellation);
      final root = await getDirectory();
      if (!await root.exists()) continue;
      await for (final entity in root.list(
        recursive: true,
        followLinks: false,
      )) {
        _check(cancellation);
        if (entity is! File) continue;
        final path = p.normalize(entity.absolute.path);
        if (!_extensions.contains(p.extension(path).toLowerCase()) ||
            _localKey(path) != key) {
          continue;
        }
        final stat = await entity.stat();
        if (stat.type != FileSystemEntityType.file || stat.size == 0) {
          return null;
        }
        final file = _localFile(
          path,
          origin,
          null,
          updatedAt: stat.modified.toUtc(),
        );
        _index[path] = _LocalIndexEntry(
          file: file,
          size: stat.size,
          modified: stat.modified.microsecondsSinceEpoch,
          changed: stat.changed.microsecondsSinceEpoch,
        );
        invalidate();
        return file;
      }
    }
    return null;
  }

  Future<void> _readHeader(File file) async {
    final handle = await file.open();
    try {
      audioExtension(await handle.read(16));
    } finally {
      await handle.close();
    }
  }

  Future<LyricsDocument?> lyrics(
    SongKey key,
    List<LocalAudioFile> files,
    CancellationSignal cancellation,
  ) async {
    _check(cancellation);
    final file =
        files.where((item) => item.track.key == key).firstOrNull ??
        await _find(key, cancellation);
    if (file == null) throw FileSystemException('Local audio missing');
    await _managedFile(file);
    var embedded = file.tags?.lyrics;
    if (embedded == null || embedded.trim().isEmpty) {
      try {
        embedded = (await readTags(file))?.lyrics;
      } catch (_) {
        // Embedded lyrics are optional; continue to the sidecar fallback.
      }
    }
    _check(cancellation);
    if (embedded != null && embedded.trim().isNotEmpty) {
      final parsed = parseLocalLyrics(key, embedded);
      if (parsed != null) return parsed;
    }
    final sidecar = File(p.setExtension(file.path, '.lrc'));
    if (!await sidecar.exists() || await sidecar.length() > 2 * 1024 * 1024) {
      return null;
    }
    await _managedPath(sidecar.path);
    final bytes = await sidecar.readAsBytes().timeout(
      const Duration(seconds: 5),
    );
    _check(cancellation);
    return parseLocalLyrics(key, utf8.decode(bytes, allowMalformed: true));
  }

  Future<Uri> resolve(SongKey key) async {
    if (key.sourceCode != SourceCode.local) {
      throw ArgumentError.value(key, 'key', 'Not a local song');
    }
    final cancellation = CancellationSignal();
    try {
      return await _resolve(
        key,
        cancellation,
      ).timeout(const Duration(seconds: 20));
    } finally {
      cancellation.cancel();
    }
  }

  Future<Uri> _resolve(SongKey key, CancellationSignal cancellation) async {
    final entry = await _find(key, cancellation);
    if (entry != null) {
      final file = await _managedFile(entry);
      await _readHeader(file);
      _check(cancellation);
      return file.uri;
    }
    throw FileSystemException('本地音频已移动、被清理或不可读取');
  }

  void _check(CancellationSignal cancellation) {
    if (cancellation.isCancelled) throw const LocalScanCancelled();
  }
}

SongKey _localKey(String path) => SongKey(
  sourceCode: SourceCode.local,
  remoteSongId: sha256.convert(utf8.encode(path)).toString(),
);

LocalAudioFile _localFile(
  String path,
  LocalAudioOrigin origin,
  LocalAudioTags? metadata, {
  Track? sourceTrack,
  DateTime? updatedAt,
}) {
  final name = p.basenameWithoutExtension(path);
  final now = updatedAt ?? DateTime.now().toUtc();
  return LocalAudioFile(
    track: Track(
      key: _localKey(path),
      title: metadata?.title?.trim().isNotEmpty == true
          ? metadata!.title!
          : name.trim().isEmpty
          ? p.basename(path)
          : name,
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
    sourceTrack: sourceTrack,
  );
}

final class _LocalIndexEntry {
  const _LocalIndexEntry({
    required this.file,
    required this.size,
    required this.modified,
    required this.changed,
    this.summaryLoaded = false,
  });
  final LocalAudioFile file;
  final int size;
  final int modified;
  final int changed;
  final bool summaryLoaded;

  (String, int, int, int) get tagKey => (file.path, size, modified, changed);

  bool matches(FileStat stat) =>
      size == stat.size &&
      modified == stat.modified.microsecondsSinceEpoch &&
      changed == stat.changed.microsecondsSinceEpoch;

  _LocalIndexEntry withMetadata(LocalAudioTags? tags) => _LocalIndexEntry(
    file: _localFile(
      file.path,
      file.origin,
      tags == null
          ? file.tags
          : LocalAudioTags(
              title: tags.title,
              artist: tags.artist,
              album: tags.album,
            ),
      sourceTrack: file.sourceTrack,
      updatedAt: file.track.updatedAt,
    ),
    size: size,
    modified: modified,
    changed: changed,
    summaryLoaded: true,
  );

  Map<String, dynamic> toJson() => {
    'path': file.path,
    'origin': file.origin.name,
    'size': size,
    'modified': modified,
    'changed': changed,
    'title': file.track.title,
    'artist': file.track.artists.map((a) => a.name).join(' / '),
    'album': file.track.album?.title,
    'summaryLoaded': summaryLoaded,
  };

  factory _LocalIndexEntry.fromJson(
    Map<String, dynamic> data, {
    Track? sourceTrack,
  }) {
    final modified = data['modified'] as int;
    return _LocalIndexEntry(
      file: _localFile(
        p.normalize(data['path'] as String),
        LocalAudioOrigin.values.byName(data['origin'] as String),
        LocalAudioTags(
          title: data['title'] as String?,
          artist: data['artist'] as String?,
          album: data['album'] as String?,
        ),
        sourceTrack: sourceTrack,
        updatedAt: DateTime.fromMicrosecondsSinceEpoch(modified, isUtc: true),
      ),
      size: data['size'] as int,
      modified: modified,
      changed: data['changed'] as int,
      summaryLoaded: data['summaryLoaded'] == true,
    );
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
    return LocalMusicState(
      files: ref.watch(localMusicRepositoryProvider).cachedFiles,
    );
  }

  void cancel() {
    _generation++;
    _pending?.cancel();
    _pending = null;
    if (ref.mounted && state.scanning) {
      state = LocalMusicState(files: state.files, scanned: state.scanned);
    }
  }

  /// Removes a file from the visible inventory immediately after its managed
  /// audio has been deleted. A subsequent scan still repairs the full index.
  void remove(String path) {
    if (!ref.mounted) return;
    final files = state.files.where((file) => file.path != path).toList();
    if (files.length == state.files.length) return;
    state = LocalMusicState(
      files: files,
      scanning: state.scanning,
      scanned: state.scanned,
      error: state.error,
    );
  }

  Future<void> ensureLoaded() async {
    if (state.scanning) return;
    if (state.scanned && !ref.read(localMusicRepositoryProvider).needsRefresh) {
      return;
    }
    await refresh();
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
          .scan(
            cancellation,
            onProgress: (files) {
              if (!ref.mounted ||
                  generation != _generation ||
                  cancellation.isCancelled) {
                return;
              }
              final merged = {
                for (final file in state.files) file.path: file,
                for (final file in files) file.path: file,
              };
              state = LocalMusicState(
                files: merged.values.toList(),
                scanned: state.scanned,
                scanning: true,
              );
            },
          )
          .timeout(const Duration(seconds: 30));
      if (ref.mounted &&
          generation == _generation &&
          !cancellation.isCancelled) {
        state = LocalMusicState(files: files, scanned: true);
      }
    } on LocalScanCancelled {
      if (ref.mounted && generation == _generation && state.scanning) {
        state = LocalMusicState(files: state.files, scanned: state.scanned);
      }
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
