import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:noramusic/core/platform/app_platform.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/domain/models/lyrics.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/features/library/application/audio_file_format.dart';
import 'package:noramusic/features/library/application/cover_artwork.dart';
import 'package:noramusic/features/library/application/library_persistence.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// 提供本地音频目录（下载目录与缓存目录）的定位器，便于测试时注入替身。
final localAudioDirectoriesProvider = Provider<LocalAudioDirectories>((ref) {
  return LocalAudioDirectories(
    downloads: () async {
      if (isIOS) return iosMusicDirectory('Downloads');
      final root = await getApplicationDocumentsDirectory();
      return Directory(p.join(root.path, 'NoraMusic', 'downloads'));
    },
    cache: () async {
      final root = await getTemporaryDirectory();
      return Directory(p.join(root.path, 'NoraMusic', 'audio-cache'));
    },
    imports: () async {
      if (isIOS) return iosMusicDirectory('Imports');
      final root = await getApplicationDocumentsDirectory();
      return Directory(p.join(root.path, 'NoraMusic', 'imports'));
    },
    preserveDownloadKeys: !isIOS,
  );
});

Future<Directory> iosMusicDirectory(String folder) async {
  final root = await getApplicationSupportDirectory();
  return Directory(p.join(root.path, 'NoraMusic', folder));
}

/// 汇总本地音频各类目录的解析回调，按需返回下载目录与缓存目录。
final class LocalAudioDirectories {
  /// 目录通过回调惰性获取，避免 provider 创建时就执行磁盘 IO。
  const LocalAudioDirectories({
    required this.downloads,
    required this.cache,
    this.imports,
    this.origin = LocalAudioOrigin.download,
    this.preserveDownloadKeys = false,
  });
  final Future<Directory> Function() downloads;
  final Future<Directory> Function() cache;

  /// 仅用于解析旧版播放队列和歌词中已保存的导入曲目。
  final Future<Directory> Function()? imports;
  final LocalAudioOrigin origin;

  /// 在添加导入目录后继续沿用应用下载目录的绝对路径键及索引。
  final bool preserveDownloadKeys;
}

/// 本地音频来源，包含用于解析旧记录的导入标识。
enum LocalAudioOrigin { download, imported }

/// 从音频文件头解析出的技术参数（格式、编码、码率、采样率等），字段均可为空。
final class LocalAudioHeader {
  /// 解析失败或不支持的字段以 null 表示，由调用方自行回退。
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

/// 从本地音频读取的标签集合：标题、艺人、专辑、歌词、封面与文件头信息。
final class LocalAudioTags {
  /// 各字段均可为空，缺失时由调用方回退到其他元数据来源。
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

/// 本地音频标签读取的抽象接口，隔离平台原生实现与测试替身。
abstract interface class LocalTagReader {
  /// 读取指定文件的标签；[includeArtwork] 为 false 时跳过封面字节以加快清单扫描，
  /// 返回 null 表示无法读取。
  Future<LocalAudioTags?> read(File file, {bool includeArtwork = true});
}

/// 通过平台注册的同一标签读取接口访问媒体元数据。
final class PlatformLocalTagReader implements LocalTagReader {
  /// 无状态实现，可直接复用 const 实例。
  const PlatformLocalTagReader();
  static const _channel = MethodChannel('noramusic/download_tags');

  /// 仅处理扩展名白名单内的格式；向原生侧传入 5 秒截止时间（deadline），
  /// 防止单个文件卡住整个扫描。
  @override
  Future<LocalAudioTags?> read(File file, {bool includeArtwork = true}) async {
    final extensions = isIOS
        ? const {'.mp3', '.flac', '.m4a', '.aac', '.wav'}
        : const {'.mp3', '.flac', '.m4a'};
    if (!extensions.contains(p.extension(file.path).toLowerCase())) {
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

/// 一条本地音频清单记录：轨道元数据、文件路径、来源以及可选标签与原始曲目。
final class LocalAudioFile {
  /// [sourceTrack] 保留下载前的目录曲目身份，供离线回放时回补元数据。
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

  /// 用下载记录中的目录元数据补全本地轨道信息（标题、艺人、专辑、封面等），
  /// 无可用记录时原样返回本地轨道。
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

/// 本地音乐仓库的全局 provider，注入目录与持久化依赖。
final localMusicRepositoryProvider = Provider<LocalMusicRepository>((ref) {
  return LocalMusicRepository(
    ref.watch(localAudioDirectoriesProvider),
    persistence: ref.watch(libraryPersistenceProvider),
  );
});

/// 按单条本地文件读取完整标签（含封面）的一次性 provider，供播放与详情调用。
final localAudioTagsProvider = FutureProvider.autoDispose
    .family<LocalAudioTags?, LocalAudioFile>(
      (ref, file) => ref.watch(localMusicRepositoryProvider).readTags(file),
    );

/// 按歌曲 key 读取用于播放的本地文件标签。仓库以文件指纹缓存整次读取结果，
/// 而清单摘要保持轻量并省略封面。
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

typedef LocalTrackArtwork = ({Uint8List? bytes, Track? sourceTrack});

/// 读取本地封面，并保留下载前的曲目身份供目录封面回退。
final localTrackArtworkProvider = FutureProvider.autoDispose
    .family<LocalTrackArtwork?, SongKey>((ref, key) {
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
      return ref.watch(localMusicRepositoryProvider).readArtwork(key);
    });

/// 本地音乐仓库：扫描下载目录维护媒体库清单，以文件指纹做增量缓存，
/// 并提供标签、歌词读取与播放文件解析。
final class LocalMusicRepository {
  /// 构造时尽力从持久化文档恢复上次扫描的索引，使冷启动能立即展示缓存清单；
  /// 恢复失败不影响后续全新扫描重建。
  LocalMusicRepository(
    this.directories, {
    this.tags = const PlatformLocalTagReader(),
    this.persistence,
  }) {
    if (!_persistDownloadIndex) return;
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
          // 索引是可丢弃的缓存；单条损坏的记录不应掩盖其他条目。
        }
      }
    } catch (_) {
      // 无法读取的索引会由一次全新的扫描修复。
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
  bool get _persistDownloadIndex =>
      directories.origin == LocalAudioOrigin.download &&
      (directories.imports == null || directories.preserveDownloadKeys);

  /// Copy local artwork to an app cache for the iOS system media session.
  Future<Uri?> mediaArtwork(SongKey key) async {
    final bytes = (await readArtwork(key))?.bytes;
    if (bytes == null) return null;
    final cache = await directories.cache();
    final directory = await Directory(p.join(cache.parent.path, 'now-playing'))
        .create(recursive: true);
    final file = File(p.join(directory.path, sha256.convert(bytes).toString()));
    if (!await file.exists()) await file.writeAsBytes(bytes, flush: true);
    return file.uri;
  }

  List<(LocalAudioOrigin, Future<Directory> Function())> get _roots => [
    (directories.origin, directories.downloads),
    if (directories.imports case final imports?) (LocalAudioOrigin.imported, imports),
  ];

  SongKey _keyFor(String path, Directory root, LocalAudioOrigin origin) {
    if (origin == LocalAudioOrigin.download &&
        (directories.imports == null || directories.preserveDownloadKeys)) {
      return _localKey(path);
    }
    final relative = p.relative(path, from: root.absolute.path);
    // 已导入文件继续使用原来的 key，下载和导入的同名文件具有独立身份。
    return _localKey(origin == LocalAudioOrigin.imported ? relative : 'downloads:$relative');
  }

  /// 返回按标题排序的已缓存清单，供 UI 冷启动时立即展示。
  List<LocalAudioFile> get cachedFiles => _sorted(
    _index.values.where((entry) => entry.file.origin == directories.origin),
  );

  /// 距上次扫描超过 30 秒才视为需要刷新，避免频繁进出页面时重复扫描磁盘。
  bool get needsRefresh =>
      _lastScan == null ||
      DateTime.now().difference(_lastScan!) >= const Duration(seconds: 30);

  /// 作废当前扫描时间与标签缓存，并提升清单版本号，使进行中的扫描结果不再被采纳。
  void invalidate() {
    _inventoryRevision++;
    _lastScan = null;
    _tagReads.clear();
  }

  static List<LocalAudioFile> _sorted(Iterable<_LocalIndexEntry> entries) =>
      entries.map((entry) => entry.file).toList()
        ..sort((a, b) => a.track.title.compareTo(b.track.title));

  // 收集已完成的下载记录，按规范化路径建立“路径→原曲”映射，供扫描时回填元数据。
  Map<String, Track> _downloadSources() => {
    for (final item in persistence?.load().downloads ?? <StoredDownload>[])
      if (item.status == 'completed' && item.path != null)
        p.normalize(item.path!): item.track,
  };

  /// 增量扫描本地目录：以文件大小与修改/变更时间指纹判断变化，
  /// 仅对新增或变更的文件读头、读标签；扫描期间分批发布进度；
  /// 结束后用新结果整体替换索引并持久化，期间若有 invalidate 则不记录扫描时间以便尽快重扫。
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
    // 代次变化说明已启动新扫描，旧任务立即中止，避免两次扫描互相覆盖结果。
    void publish() {
      _check(cancellation);
      if (generation != _scanGeneration) throw const LocalScanCancelled();
      _index.addAll(results);
      onProgress?.call(_sorted(results.values));
      progressClock.reset();
    }

    _check(cancellation);
    final origin = directories.origin;
    final root = await directories.downloads().timeout(
      const Duration(seconds: 5),
    );
    if (await root.exists()) {
      await for (final entity in root.list(
        recursive: true,
        followLinks: false,
      )) {
        _check(cancellation);
        if (entity is! File) continue;
        final path = p.normalize(entity.absolute.path);
        if (!_extensions.contains(p.extension(path).toLowerCase())) {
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
              key: _keyFor(path, root, origin),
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
          // 缓存被清理或正在下载时，文件可能随时消失。
        } on FormatException {
          // 扩展名匹配并不代表文件可播放。
        }
      }
    }
    // 在任何原生标签读取之前，先发布完整的轻量清单。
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
        // 可选的标签读取失败，不应掩盖本来可读的文件。
      }
    }
    publish();
    _index
      ..clear()
      ..addAll(results);
    _lastScan = revision == _inventoryRevision ? DateTime.now() : null;
    _tagReads.removeWhere((key, _) => results[key.$1]?.tagKey != key);
    try {
      await _persistIndex();
    } catch (_) {
      // 索引持久化尽力而为；音频文件本身才是权威数据。
    }
    return _sorted(results.values);
  }

  /// 读取完整标签（含封面），以“路径+文件指纹”为缓存键；命中时把该读取重新插入
  /// 尾部，超过 24 项时淘汰最旧的读取以限制内存占用。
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

  Future<void> _persistIndex() async {
    if (!_persistDownloadIndex) return;
    await persistence?.write(_indexKey, {
      'version': 1,
      'files': [
        for (final entry in _index.values)
          if (entry.file.origin == LocalAudioOrigin.download) entry.toJson(),
      ],
    });
  }

  /// 删除托管的本地音频文件及配套的歌词和封面，并移除可丢弃的索引条目。
  Future<void> delete(LocalAudioFile file) async {
    final managed = await _managedFile(file);
    if (await managed.exists()) {
      await managed.delete();
    }
    final sidecar = File(p.setExtension(managed.path, '.lrc'));
    if (await sidecar.exists()) {
      await sidecar.delete();
    }
    if (file.origin == LocalAudioOrigin.download) {
      final cover = File(downloadedCoverPath(managed.path));
      if (await cover.exists()) await cover.delete();
    }
    _index.remove(file.path);
    _tagReads.removeWhere((key, _) => key.$1 == file.path);
    invalidate();
    try {
      await _persistIndex();
    } catch (_) {
      // 音频文件是权威数据；后续扫描会修复过期的索引。
    }
  }

  // 清单里已带封面时无需重复读取原生标签；读取失败则回退到已有的摘要标签。
  Future<LocalAudioTags?> _readTags(LocalAudioFile file) async {
    var embedded = file.tags;
    try {
      await _managedFile(file);
    } catch (_) {
      return embedded;
    }
    if (embedded?.artwork == null) {
      try {
        embedded =
            await tags.read(File(file.path)).timeout(const Duration(seconds: 5)) ??
            embedded;
      } catch (_) {
        // Keep the scan summary when the platform cannot read the full tags.
      }
    }
    if (file.origin != LocalAudioOrigin.download) return embedded;
    final cover = await _readDownloadedCover(file.path);
    if (cover == null) return embedded;
    return LocalAudioTags(
      title: embedded?.title ?? file.tags?.title,
      artist: embedded?.artist ?? file.tags?.artist,
      album: embedded?.album ?? file.tags?.album,
      lyrics: embedded?.lyrics,
      header: embedded?.header,
      artwork: cover,
    );
  }

  Future<Uint8List?> _readDownloadedCover(String audioPath) async {
    final path = downloadedCoverPath(audioPath);
    try {
      if (await FileSystemEntity.type(path, followLinks: false) !=
          FileSystemEntityType.file) {
        return null;
      }
      final file = await _managedPath(path, downloadsOnly: true);
      final handle = await file.open();
      try {
        final size = await handle.length();
        if (size <= 0 || size > maximumDownloadCoverBytes) return null;
        final bytes = await handle.read(size);
        return hasCoverMinimumDimension(
          bytes,
          minimum: minimumIosLocalCoverDimension,
        )
            ? bytes
            : null;
      } finally {
        await handle.close();
      }
    } on FileSystemException {
      return null;
    }
  }

  /// 优先读取下载时保存的封面，缺失时才读取音频内嵌标签。
  Future<LocalTrackArtwork?> readArtwork(SongKey key) async {
    final cancellation = CancellationSignal();
    try {
      final file = await _find(key, cancellation);
      if (file == null) return null;
      final saved = file.origin == LocalAudioOrigin.download
          ? await _readDownloadedCover(file.path)
          : null;
      return (
        bytes: saved ?? (await readTags(file))?.artwork,
        sourceTrack: file.sourceTrack,
      );
    } catch (_) {
      return null;
    } finally {
      cancellation.cancel();
    }
  }

  /// 通过 [readTags] 的同一套文件指纹缓存读取用于播放的内嵌元数据，
  /// 让清单、播放器和歌词调用方共享封面与歌词的读取结果，并在文件变化时失效。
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

  // 校验路径确实位于受管目录内（并解析符号链接）。
  Future<File> _managedPath(String path, {bool downloadsOnly = false}) async {
    final file = File(path);
    for (final (origin, getDirectory) in _roots) {
      if (downloadsOnly && origin != LocalAudioOrigin.download) continue;
      final root = await getDirectory();
      if (p.isWithin(p.normalize(root.absolute.path), file.absolute.path) &&
          p.isWithin(await root.resolveSymbolicLinks(), await file.resolveSymbolicLinks())) {
        return file;
      }
    }
    throw const FileSystemException('Local audio is outside its directory');
  }

  /// 按原始目录曲目解析其已下载文件。
  ///
  /// 最近播放记录有意保留目录曲目，而不是替换成生成的 `SourceCode.local` key。
  /// 在这里查回持久化的下载记录，可以让该播放路径保持离线，
  /// 避免再次调用远程解析器。
  Future<Uri?> resolveDownloaded(Track track) async {
    for (final item in _completedDownloads(track.key)) {
      try {
        final file = await _managedPath(item.path!, downloadsOnly: true);
        final stat = await file.stat();
        if (stat.type != FileSystemEntityType.file || stat.size == 0) {
          continue;
        }
        // 下载服务在持久化前已校验过完整内容。这里只做轻量的容器头检查，
        // 既能保持重播快速，又能拒绝过期或无关的文件。
        await _readHeader(file);
        return file.uri;
      } on Object {
        // 缺失或被移动的下载应继续尝试其他已完成的候选项
        // （或走正常的远程播放路径）。
      }
    }
    return null;
  }

  // 返回该曲目所有已完成的下载记录，按创建时间从新到旧排序。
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

  // 按歌曲 key 查找清单条目：非 local key 走已完成下载记录的回填路径；
  // local key 先查索引，未命中再遍历目录按路径哈希定位（不读取元数据）。
  Future<LocalAudioFile?> _find(
    SongKey key,
    CancellationSignal cancellation,
  ) async {
    _check(cancellation);
    if (key.sourceCode != SourceCode.local) {
      // 最近播放保留的是目录身份信息；其已完成的下载文件仍然拥有离线元数据，
      // 正如它拥有音频内容一样。
      for (final download in _completedDownloads(key)) {
        try {
          _check(cancellation);
          final file = await _managedPath(download.path!, downloadsOnly: true);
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
            key: _keyFor(path, await directories.downloads(), LocalAudioOrigin.download),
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
          // 已被删除的下载不应掩盖其他已完成的候选项。
        } on FormatException {
          // 在读取标签之前，先拒绝无关或不完整的文件。
        }
      }
      return null;
    }
    final known = _index.values
        .where((entry) => entry.file.track.key == key)
        .firstOrNull
        ?.file;
    if (known != null) return known;
    // 恢复的播放队列可能在首次扫描之前就引用某首歌。
    // 这里只定位路径，不读取元数据，也不干扰正在进行的扫描。
    for (final (origin, getDirectory) in _roots) {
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
            _keyFor(path, root, origin) != key) {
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
          key: key,
          sourceTrack: origin == LocalAudioOrigin.download
              ? _downloadSources()[path]
              : null,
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

  // 读取文件头 16 字节做魔数识别；扩展名相符但内容损坏或无关的文件会抛
  // FormatException，从而在进入标签读取前被拒绝。
  Future<void> _readHeader(File file) async {
    final handle = await file.open();
    try {
      audioExtension(await handle.read(16));
    } finally {
      await handle.close();
    }
  }

  /// 读取本地歌词：优先使用清单已有的内嵌歌词，缺失时通过指纹缓存补读标签，
  /// 仍无结果再回退到同名 .lrc 边车文件（限制 2 MB，防止异常大文件拖垮读取）。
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
        // 内嵌歌词是可选的；继续走同名 .lrc 边车文件的回退路径。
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

  /// 解析本地歌曲的可播放文件 URI；仅接受 local key，并对整个解析过程限时 20 秒。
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

// 本地歌曲没有远程 id，用文件路径的 SHA-256 作为稳定的 remoteSongId 构造 key，
// 使同一文件在重启后仍保持同一身份。
SongKey _localKey(String path) => SongKey(
  sourceCode: SourceCode.local,
  remoteSongId: sha256.convert(utf8.encode(path)).toString(),
);

// 由路径与可选标签构造清单项：文件名解析按"标签标题 → 去扩展名文件名 → 完整文件名"
// 逐级回退，艺人缺失时记为未知、专辑缺失时置空，避免无标签文件在清单中显示为空白条目。
LocalAudioFile _localFile(
  String path,
  LocalAudioOrigin origin,
  LocalAudioTags? metadata, {
  SongKey? key,
  Track? sourceTrack,
  DateTime? updatedAt,
}) {
  final name = p.basenameWithoutExtension(path);
  final now = updatedAt ?? DateTime.now().toUtc();
  return LocalAudioFile(
    track: Track(
      key: key ?? _localKey(path),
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
      duration: origin == LocalAudioOrigin.imported
          ? _tagDuration(metadata?.header?.trackLengthSeconds)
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

Duration? _tagDuration(String? value) {
  final seconds = double.tryParse(value ?? '');
  return seconds == null || !seconds.isFinite || seconds <= 0
      ? null
      : Duration(milliseconds: (seconds * 1000).round());
}

/// 媒体库索引条目：保存文件记录及其大小/修改/变更时间指纹，
/// 用于增量扫描比对、标签缓存键与持久化。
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

  // 标签缓存键：路径加指纹，文件被改写后键自然变化，旧缓存自动失效。
  (String, int, int, int) get tagKey => (file.path, size, modified, changed);

  // 判断磁盘 stat 与索引指纹是否一致，一致即可跳过重新读头与读标签。
  bool matches(FileStat stat) =>
      size == stat.size &&
      modified == stat.modified.microsecondsSinceEpoch &&
      changed == stat.changed.microsecondsSinceEpoch;

  // 用摘要标签（不含封面）重建条目，并标记该文件的清单摘要已加载。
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
              header: tags.header,
            ),
      key: file.track.key,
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

  /// 从持久化 JSON 恢复条目；路径会重新规范化，并关联同路径的已完成下载记录。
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

/// 解析 LRC 文本：支持一行多个时间戳与毫秒小数（不足三位按右侧补零）；
/// 无时间轴的纯文本合并为一整行兜底；结果按开始时间排序后输出歌词文档。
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

/// 本地扫描被取消或已被更新一代的扫描取代时抛出的异常。
final class LocalScanCancelled implements Exception {
  const LocalScanCancelled();
}

/// 本地音乐状态：清单文件列表、是否扫描中、是否已成功扫描过以及错误提示。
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

/// 本地媒体库清单状态的全局 provider。
final localMusicProvider =
    NotifierProvider<LocalMusicNotifier, LocalMusicState>(
      LocalMusicNotifier.new,
    );

/// 管理本地媒体库扫描生命周期与状态发布的 Notifier。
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

  /// 取消进行中的扫描：递增代次使旧回调失效，并把状态从"扫描中"恢复。
  void cancel() {
    _generation++;
    _pending?.cancel();
    _pending = null;
    if (ref.mounted && state.scanning) {
      state = LocalMusicState(files: state.files, scanned: state.scanned);
    }
  }

  /// 托管音频删除后立即从可见清单移除该文件；随后的扫描仍会修复完整索引。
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

  /// 进入页面时的懒加载：正在扫描直接返回；缓存清单仍在 30 秒有效期内也不重扫。
  Future<void> ensureLoaded() async {
    if (state.scanning) return;
    if (state.scanned && !ref.read(localMusicRepositoryProvider).needsRefresh) {
      return;
    }
    await refresh();
  }

  /// 发起一次扫描并分批发布进度：进度回调按路径把新结果与现有清单合并展示；
  /// 完成后以最终清单整体替换。代次变化或取消时丢弃过期结果，避免并发扫描互相覆盖。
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
