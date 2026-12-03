// just_audio 0.10 的本地代理使用其文档推荐的流式音频源 API。
// ignore_for_file: experimental_member_use
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:convert/convert.dart';
import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:just_audio/just_audio.dart';
import 'package:noramusic/core/services/cache_limits.dart';
import 'package:noramusic/domain/models/catalog_uri.dart';
import 'package:noramusic/domain/models/lyrics.dart';
import 'package:noramusic/domain/models/provider_payload.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/domain/services/track_resolver.dart';
import 'package:noramusic/features/library/application/audio_file_format.dart';
import 'package:noramusic/features/library/application/audio_file_checksum.dart';
import 'package:noramusic/domain/services/source_diagnostics_service.dart';
import 'package:path/path.dart' as p;

/// 音频文件完整性校验器：对已下载的音频文件做播放可用性校验，可传入预期时长。
typedef AudioFileValidator = Future<void> Function(File, Duration?);

/// 离线音频文件缓存：以私有目录存放音频数据，边车（.json）记录是原子提交的凭据；
/// .part 临时文件和缺乏凭据的文件永远不会作为离线资产返回。
class AudioFileCache {
  /// 创建缓存实例。[directory] 惰性提供缓存根目录；[validate] 可注入自定义
  /// 音频校验器，缺省使用平台原生容器校验；[diagnostics] 用于上报诊断事件。
  AudioFileCache({
    required this.directory,
    AudioFileValidator? validate,
    this.readAvailableBytes,
    this.diagnostics,
  }) : validate = validate ?? _validateNativeAudio;
  final Future<Directory> Function() directory;
  final AudioFileValidator validate;
  final Future<int?> Function()? readAvailableBytes;
  final SourceDiagnosticsService? diagnostics;
  final _leases = <String, int>{};
  final _writers = <CachingAudioSource>{};
  final _pendingDeletes = <String, File>{};
  final _storedLengths = <String, int>{};
  final _reservations = <CachingAudioSource, int>{};
  static const _deleteSuffix = '.deleting';
  static const _maxRecordBytes = 256 * 1024;
  static const _minFreeBytes = 128 * 1024 * 1024;
  static final _managedPayload = RegExp(
    r'^[a-f0-9]{64}\.(mp3|flac|m4a|ogg|wav|aac|json\.tmp|part(\.[a-z]+)?)$',
  );
  // 缓存条目按文件系统指纹只做一次完整性校验。近期播放可直接复用已校验的
  // 文件，无需每次点按都对整个音频负载重新计算哈希。
  final _verified = <String, (int, int, int)>{};
  // 按资源键和原曲键索引记录。发放租约前仍会读取并校验记录与文件。
  final _recordIndex = <String, Set<String>>{};
  final _pendingMetadata = <String, _PendingCacheMetadata>{};
  final _metadataHints = <String, Uri>{};
  bool _recordIndexReady = false;
  bool _needsLeaseRelease = false;
  Future<void>? _trimJob;
  bool _trimRequested = false;
  int _requestedBytes = 0;
  int _writeGeneration = 0;
  final changes = StreamController<void>.broadcast();
  Future<void> _queue = Future.value();
  String? lastError;
  int maxBytes = 4 * 1024 * 1024 * 1024;
  Future<int> Function()? otherUsedBytes;
  Future<void> Function(int)? trimOtherCache;

  int _storedBytes = 0;
  int get _reservedBytes => _reservations.values.fold(0, (sum, n) => sum + n);
  int get _unwrittenBytes => _reservations.entries.fold(
    0,
    (sum, reservation) =>
        sum + max(0, reservation.value - reservation.key.received),
  );

  void _setStoredLength(String path, int length) {
    _storedBytes += length - (_storedLengths[path] ?? 0);
    if (length > 0) {
      _storedLengths[path] = length;
    } else {
      _storedLengths.remove(path);
    }
  }

  /// 把 [action] 排入串行队列执行，保证同一时间只有一个缓存变更操作，
  /// 避免并发写记录/删文件互相踩踏。返回值透传自 [action]。
  Future<T> _serial<T>(Future<T> Function() action) {
    final result = _queue.then((_) => action());
    _queue = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

  /// 计算 [value] 的 SHA-256 十六进制指纹，用于生成稳定、无碰撞的文件名/记录键。
  static String fingerprint(String value) =>
      sha256.convert(utf8.encode(value)).toString();

  /// 枚举缓存根目录下所有边车（.json）记录，返回 (记录文件, 解析后的字段)。
  /// 解析或校验不通过的记录会被跳过。
  Future<List<(File, Map<String, dynamic>)>> _entries() async {
    final root = await directory();
    if (!await root.exists()) return [];
    final entries = <(File, Map<String, dynamic>)>[];
    await for (final file in root.list(followLinks: false)) {
      if (file is! File || !file.path.endsWith('.json')) continue;
      final data = await _readRecord(file);
      if (data != null) entries.add((file, data));
    }
    return entries;
  }

  File _audioFile(File record, Map<String, dynamic> data) =>
      File(p.join(record.parent.path, data['file'] as String));

  File _recordFor(File file) => File(p.setExtension(file.path, '.json'));

  File _deleteMarker(File record) => File('${record.path}$_deleteSuffix');

  Future<bool> _hasPendingDelete(File file) async =>
      _pendingDeletes.containsKey(file.path) ||
      await _deleteMarker(_recordFor(file)).exists();

  /// 读取并严格校验单条边车记录：文件名须为 64 位哈希加合法音频扩展名，且
  /// 校验和、长度、uses/accessed、song/quality 等字段齐备合法。任一不符即返回
  /// null，视为不可信记录。长度上限是防止异常大文件拖垮解析的护栏。
  Future<Map<String, dynamic>?> _readRecord(File record) async {
    try {
      if (await record.length() > _maxRecordBytes) return null;
      final data =
          jsonDecode(await record.readAsString()) as Map<String, dynamic>;
      final name = data['file'] as String;
      final recordName = p.setExtension(name, '.json');
      final actualName = p.basename(record.path);
      if (!RegExp(r'^[a-f0-9]{64}\.(mp3|flac|m4a|ogg|wav|aac)$')
              .hasMatch(name) ||
          (actualName != recordName &&
              actualName != '$recordName$_deleteSuffix') ||
          data['validator'] != 1 ||
          data['length'] is! int ||
          (data['length'] as int) <= 0 ||
          data['uses'] is! int ||
          data['accessed'] is! int ||
          data['song'] is! String ||
          data['quality'] is! String ||
          data['checksum'] is! String ||
          !RegExp(r'^[a-f0-9]{64}$').hasMatch(data['checksum'] as String)) {
        return null;
      }
      return data;
    } catch (_) {
      return null;
    }
  }

  /// 首次使用时按需构建曲目到记录路径的索引。
  Future<void> _ensureRecordIndex() async {
    if (_recordIndexReady) return;
    _recordIndex.clear();
    _storedLengths.clear();
    _storedBytes = 0;
    for (final (record, data) in await _entries()) {
      final file = _audioFile(record, data);
      final stat = await file.stat();
      if (stat.type == FileSystemEntityType.file) {
        _setStoredLength(file.path, stat.size);
      }
      if (_pendingDeletes.containsKey(file.path)) continue;
      if (stat.type != FileSystemEntityType.file ||
          stat.size != data['length']) {
        await _retire(record, file, data).catchError((Object _) => false);
        continue;
      }
      _indexRecord(record, data);
    }
    _recordIndexReady = true;
  }

  /// 将一条新写入/更新的记录并入索引，保持索引与实际文件一致。
  void _indexRecord(File record, Map<String, dynamic> data) {
    for (final key in _recordKeys(data)) {
      (_recordIndex[key] ??= <String>{}).add(record.path);
    }
  }

  void _removeRecordFromIndex(File record, Map<String, dynamic> data) {
    for (final key in _recordKeys(data)) {
      final paths = _recordIndex[key];
      if (paths == null) continue;
      paths.remove(record.path);
      if (paths.isEmpty) _recordIndex.remove(key);
    }
  }

  /// 为 [track] 争取一个不超过 [preferred] 音质的缓存文件租约。
  /// [includeOriginal] 允许复用曾为原曲换源后保存的音频，优先同源记录。
  /// 同类记录按音质等级、访问时间降序排列。
  /// 命中前会校验文件大小与校验和：不符则清除该记录及其孤立文件，继续尝试下一条。
  /// [preferred] 为空表示接受任意音质。无可信条目时返回 null。
  Future<AudioCacheLease?> acquire(
    Track track,
    AudioQuality? preferred, {
    bool includeOriginal = false,
  }) => _serial(() async {
    await _ensureRecordIndex();
    final key = track.key.toString();
    final ceiling = preferred == null
        ? 4
        : TrackResolver.qualityRank(TrackResolver.qualityStrings[preferred]!);
    final entries = <(File, Map<String, dynamic>)>[];
    for (final path in (_recordIndex[key] ?? const <String>{}).toList()) {
      final record = File(path);
      final data = await _readRecord(record);
      if (data == null) {
        _recordIndex[key]?.remove(path);
        continue;
      }
      if (data['song'] != key &&
          (!includeOriginal || !_recordKeys(data).contains(key))) {
        continue;
      }
      final quality = data['quality'];
      if (quality is String &&
          TrackResolver.qualityRank(quality) > 0 &&
          TrackResolver.qualityRank(quality) <= ceiling) {
        entries.add((record, data));
      }
    }
    entries.sort((a, b) {
      final sameSource = (b.$2['song'] == key ? 1 : 0).compareTo(
        a.$2['song'] == key ? 1 : 0,
      );
      if (sameSource != 0) return sameSource;
      final rank = TrackResolver.qualityRank(b.$2['quality'] as String)
          .compareTo(TrackResolver.qualityRank(a.$2['quality'] as String));
      return rank != 0
          ? rank
          : (b.$2['accessed'] as int).compareTo(a.$2['accessed'] as int);
    });
    for (final (record, data) in entries) {
      final file = _audioFile(record, data);
      if (_pendingDeletes.containsKey(file.path)) continue;
      try {
        final stat = await file.stat();
        if (stat.type != FileSystemEntityType.file ||
            stat.size != data['length']) {
          await _retire(record, file, data);
          continue;
        }
        final fingerprint = (
          stat.size,
          stat.modified.microsecondsSinceEpoch,
          stat.changed.microsecondsSinceEpoch,
        );
        if (_verified[file.path] != fingerprint &&
            await audioFileChecksum(file.path)
                    .timeout(const Duration(seconds: 15)) !=
                data['checksum']) {
          await _retire(record, file, data);
          continue;
        }
        final resourceTrack = _resourceTrackFromRecord(track, data);
        _verified[file.path] = fingerprint;
        _leases.update(file.path, (n) => n + 1, ifAbsent: () => 1);
        return AudioCacheLease(
          file,
          () => release(file.path),
          resourceTrack: resourceTrack,
        );
      } on FormatException {
        // 损坏的换源记录不影响其他缓存候选。
        continue;
      } on FileSystemException {
        continue;
      }
    }
    return null;
  });

  /// 返回离线歌单所需的、经过完整校验的缓存清单。
  ///
  /// 边车记录是歌曲标识与标题的权威来源；音频负载本身仍会在对外暴露前再次校验，
  /// 因此孤立的记录绝不会变成离线队列里的一项。
  Future<List<Track>> cachedTracks() => _serial(() async {
    final tracks = <Track>[];
    final now = DateTime.now().toUtc();
    for (final (record, data) in await _entries()) {
      final file = _audioFile(record, data);
      if (_pendingDeletes.containsKey(file.path)) continue;
      try {
        final stat = await file.stat();
        if (stat.type != FileSystemEntityType.file ||
            stat.size != data['length']) {
          continue;
        }
        final key = SongKey.parse(data['song'] as String);
        final title = data['title'] as String?;
        final rawArtists = data['artists'];
        final artists = rawArtists is List
            ? rawArtists
                  .whereType<String>()
                  .where((name) => name.trim().isNotEmpty)
                  .map((name) => ArtistRef(name: name))
                  .toList()
            : <ArtistRef>[];
        final completedAt = DateTime.tryParse(
          data['completedAt'] as String? ?? '',
        )?.toUtc();
        tracks.add(
          Track(
            key: key,
            title: title == null || title.trim().isEmpty
                ? key.remoteSongId
                : title,
            artists: artists.isEmpty ? const [ArtistRef.unknown] : artists,
            coverUrl: _coverUrl(data['coverUrl']),
            sourceLabel: key.sourceCode.value,
            providerPayload: _restoreProviderPayload(
              key,
              data['providerPayload'],
            ),
            createdAt: completedAt ?? now,
            updatedAt: completedAt ?? now,
          ),
        );
      } on Object {
        // 单条陈旧或畸形的缓存记录不应连累其余记录，直接跳过。
      }
    }
    tracks.sort(
      (a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()),
    );
    return tracks;
  });

  /// 按资源键和原曲键定位仍可用的音频记录，并清理缺少音频的记录。
  Future<List<(File, Map<String, dynamic>)>> _metadataRecords(
    SongKey key,
  ) async {
    await _ensureRecordIndex();
    final paths = _recordIndex[key.toString()]?.toList() ?? const <String>[];
    final records = <(File, Map<String, dynamic>)>[];
    for (final path in paths) {
      final record = File(path);
      final data = await _readRecord(record);
      if (data == null || !_recordMatches(data, key)) continue;
      final file = _audioFile(record, data);
      if (_pendingDeletes.containsKey(file.path)) continue;
      final stat = await file.stat();
      if (stat.type != FileSystemEntityType.file ||
          stat.size != data['length']) {
        await _retire(record, file, data).catchError((Object _) => false);
        continue;
      }
      records.add((record, data));
    }
    return records;
  }

  /// 按最近访问时间读取与音频条目一同保存的歌词。
  Future<LyricsDocument?> cachedLyrics(SongKey key) =>
      _serial(() => _readCachedLyrics(key));

  Future<LyricsDocument?> _readCachedLyrics(SongKey key) async {
    final records = await _metadataRecords(key);
    records.sort(
      (a, b) => (b.$2['accessed'] as int).compareTo(a.$2['accessed'] as int),
    );
    for (final (_, data) in records) {
      final result = _decodeLyrics(data['lyrics'], key);
      if (result != null) return result;
    }
    return null;
  }

  /// 更新同一首歌所有音质缓存条目的元数据（封面、歌词）。
  ///
  /// 元数据可能在音频传输发布记录之前就已加载完成，此时先暂存于待写入表，
  /// 待 [publish] 时再合并进正式记录。相同封面重复写入会被跳过以减少磁盘写入。
  Future<void> updateMetadata(
    Track track, {
    LyricsDocument? lyrics,
    Uri? coverUrl,
  }) => _serial(() async {
    final key = track.key.toString();
    final encodedLyrics = lyrics == null ? null : _safeEncodeLyrics(lyrics);
    if (encodedLyrics == null &&
        (coverUrl == null || _metadataHints[key] == coverUrl)) {
      return;
    }
    final lyricsJson = encodedLyrics == null ? null : jsonEncode(encodedLyrics);
    final cover = coverUrl?.toString();
    final records = await _metadataRecords(track.key);
    var updated = false;
    for (final (record, data) in records) {
      final coverChanged = cover != null && data['coverUrl'] != cover;
      final lyricsChanged =
          lyricsJson != null && jsonEncode(data['lyrics']) != lyricsJson;
      if (!coverChanged && !lyricsChanged) continue;
      if (coverChanged) data['coverUrl'] = cover;
      if (lyricsChanged) data['lyrics'] = encodedLyrics;
      await _writeRecord(record, data);
      updated = true;
    }
    if (records.isEmpty) {
      final previous = _pendingMetadata[key];
      _pendingMetadata[key] = _PendingCacheMetadata(
        coverUrl: coverUrl ?? previous?.coverUrl,
        lyrics: encodedLyrics ?? previous?.lyrics,
      );
      while (_pendingMetadata.length > 128) {
        _pendingMetadata.remove(_pendingMetadata.keys.first);
      }
    }
    if (coverUrl != null) _metadataHints[key] = coverUrl;
    if (updated) changes.add(null);
  });

  /// 将一条已完整校验的缓存音频「转存」为用户选定的下载目录中的文件，供离线下载复用。
  /// 只在条目满足全部条件时才提升：状态 200、覆盖整段字节区间、大小与校验和一致、
  /// 扩展名与容器头匹配、原生校验通过——只有完整、独立可校验的资产才能被提升。
  /// 复制后会再次比对长度与校验和，防止转存期间缓存被改动；成功返回待提交的
  /// [CachedDownloadTransfer]，无可用条目返回 null。[check] 用于在耗时步骤间响应取消。
  /// 在原曲和 [matchingTracks] 中选音质最高的有效条目，同档优先原曲。
  /// [minimumQuality] 使用音源音质代码，可限制当前下载尝试能使用的缓存档位。
  Future<CachedDownloadTransfer?> transferToDownload(
    Track track,
    AudioQuality maximum,
    Directory destination, {
    String? minimumQuality,
    List<Track> matchingTracks = const [],
    void Function()? check,
  }) => _serial(() async {
    check?.call();
    final ceiling = TrackResolver.qualityRank(
      TrackResolver.qualityStrings[maximum]!,
    );
    final floor = minimumQuality == null
        ? 1
        : TrackResolver.qualityRank(minimumQuality);
    if (floor == 0 || floor > ceiling) return null;

    final candidates = [track, ...matchingTracks];
    await _ensureRecordIndex();
    final paths = <String>{
      for (final candidate in candidates)
        ...?_recordIndex[candidate.key.toString()],
    };
    final entries =
        <
          ({
            File record,
            Map<String, dynamic> data,
            int rank,
            int candidateIndex,
          })
        >[];
    for (final path in paths) {
      final record = File(path);
      final data = await _readRecord(record);
      if (data == null) continue;
      final rank = TrackResolver.qualityRank(data['quality'] as String);
      if (rank < floor || rank > ceiling) continue;
      final candidateIndex = candidates.indexWhere(
        (item) => _recordMatches(data, item.key),
      );
      if (candidateIndex < 0) continue;
      entries.add((
        record: record,
        data: data,
        rank: rank,
        candidateIndex: candidateIndex,
      ));
    }
    entries.sort((a, b) {
      final byQuality = b.rank.compareTo(a.rank);
      return byQuality != 0
          ? byQuality
          : a.candidateIndex.compareTo(b.candidateIndex);
    });
    for (final (:record, :data, rank: _, :candidateIndex) in entries) {
      check?.call();
      final file = _audioFile(record, data);
      if (_pendingDeletes.containsKey(file.path)) continue;
      final matchedTrack = candidates.firstWhere(
        (item) => item.key.toString() == data['song'],
        orElse: () => candidates[candidateIndex],
      );
      late Track resourceTrack;
      try {
        resourceTrack = _resourceTrackFromRecord(matchedTrack, data);
        final length = data['length'] as int;
        final ranges = data['coveredRanges'];
        if (data['status'] != 200 ||
            data['verifiedAt'] is! String ||
            ranges is! List ||
            ranges.length != 1 ||
            ranges.single is! List ||
            (ranges.single as List).length != 2 ||
            ranges.single[0] != 0 ||
            ranges.single[1] != length ||
            length > 512 * 1024 * 1024 ||
            await file.length() != length ||
            await audioFileChecksum(file.path) != data['checksum']) {
          continue;
        }
        final reader = await file.open();
        late String extension;
        try {
          extension = audioExtension(await reader.read(16));
        } finally {
          await reader.close();
        }
        if (p.extension(file.path) != '.$extension') continue;
        await validate(file, matchedTrack.duration);
      } on FileSystemException {
        // 无法访问的缓存条目不应阻止重新发起一次全新下载。
        continue;
      } on FormatException {
        // 只有完整、可独立校验的资产才能被提升为下载文件。
        continue;
      } on PlatformException {
        // 原生容器校验失败；回退到网络下载。
        continue;
      }
      check?.call();
      await destination.create(recursive: true);
      final temporary = File(
        p.join(
          destination.path,
          '${fingerprint('${track.key}-${DateTime.now().microsecondsSinceEpoch}')}.part',
        ),
      );
      try {
        await file.copy(temporary.path);
        if (await temporary.length() != data['length'] ||
            await audioFileChecksum(temporary.path) != data['checksum']) {
          throw const FormatException('Cache changed during transfer');
        }
        check?.call();
        return CachedDownloadTransfer(
          temporary,
          data['quality'] as String,
          resourceTrack,
          () => _serial(() async {
            final latest = await _readRecord(record);
            if (latest != null) await _retire(record, file, latest);
          }),
          lyrics: _decodeLyrics(data['lyrics'], resourceTrack.key),
        );
      } catch (_) {
        if (await temporary.exists()) await temporary.delete();
        rethrow;
      }
    }
    return null;
  });

  /// 依据缓存记录重建「资源轨」——即音频实际所属曲目的元数据视图。
  /// 记录里的歌曲键可能与请求键不同，此时需还原资源自身的身份。
  Track _resourceTrackFromRecord(Track requested, Map<String, dynamic> data) {
    final key = SongKey.parse(data['song'] as String);
    if (key == requested.key) return requested;
    final title = data['title'];
    final artists = data['artists'];
    final names = artists is List
        ? artists.whereType<String>().where((name) => name.trim().isNotEmpty)
        : const <String>[];
    // 原曲可能是另一平台上某个资源的别名。保留该资源自身的键，使元数据请求
    // 使用音频真正的来源；外部的 provider 负载、专辑 ID 与缩略图 URL 不得随附。
    return Track(
      key: key,
      title: title is String && title.trim().isNotEmpty
          ? title
          : requested.title,
      artists: names.isNotEmpty
          ? names.map((name) => ArtistRef(name: name)).toList()
          : requested.artists
                .map((artist) => ArtistRef(name: artist.name))
                .toList(),
      duration: requested.duration,
      coverUrl: requested.coverUrl,
      sourceLabel: key.sourceCode.value,
      providerPayload: _restoreProviderPayload(key, data['providerPayload']),
      createdAt: requested.createdAt,
      updatedAt: requested.updatedAt,
    );
  }

  /// 从缓存记录中还原 provider 负载，字段缺失或解析失败时返回 null。
  ProviderPayload? _restoreProviderPayload(SongKey key, Object? value) {
    if (value is! Map) return null;
    try {
      final data = Map<String, dynamic>.from(value);
      final fetchedAt = DateTime.tryParse(data['fetchedAt'] as String? ?? '');
      final completeness = PayloadCompleteness.values.byName(
        data['completeness'] as String? ?? '',
      );
      final info = Map<String, dynamic>.from(data['musicInfo'] as Map);
      if (fetchedAt == null) return null;
      return ProviderPayload(
        key: key,
        fetchedAt: fetchedAt.toUtc(),
        completeness: completeness,
        musicInfo: info,
      );
    } catch (_) {
      // 缓存元数据是可选的；无效记录也必须保持可播放。
      return null;
    }
  }

  /// 将 provider 负载精简后序列化为可写入缓存记录的 Map；字段不齐或超出体积上限时返回 null。
  Map<String, dynamic>? _storeProviderPayload(ProviderPayload? payload) {
    if (payload == null) return null;
    try {
      final source = payload.musicInfo['source'];
      final songmid = payload.musicInfo['songmid'];
      final name = payload.musicInfo['name'];
      final singer = payload.musicInfo['singer'];
      final rawMeta = payload.musicInfo['meta'];
      if (source is! String ||
          songmid is! String && songmid is! int ||
          name is! String ||
          singer is! String && singer is! List ||
          rawMeta is! Map) {
        return null;
      }
      // 只缓存目录歌词适配器所需的字段。尤其是绝不与音频资产一同持久化
      // provider 的播放 URL 或请求头。
      final meta = <String, dynamic>{};
      for (final key in ['lrcUrl', 'mrcUrl', 'trcUrl']) {
        final value = rawMeta[key];
        if (value is String && value.trim().isNotEmpty) meta[key] = value;
      }
      if (meta.isEmpty) return null;
      final value = {
        'fetchedAt': payload.fetchedAt.toIso8601String(),
        'completeness': payload.completeness.name,
        'musicInfo': {
          'source': source,
          'songmid': songmid,
          'name': name,
          'singer': singer,
          'meta': meta,
        },
      };
      ProviderPayload.validateSize(value);
      return value;
    } catch (_) {
      return null;
    }
  }

  /// 针对已知本地缓存文件 [uri] 直接争取租约，供播放资源路径命中缓存时使用。
  /// 仅接受指向缓存根目录、且边车记录与文件身份匹配的 file:// URI；大小不符或
  /// 校验和不匹配（且无近期指纹可复用）时抛文件系统异常，交由上层回退到重新解析。
  Future<AudioCacheLease?> acquireFile(Uri uri) => _serial(() async {
    if (!uri.isScheme('file')) return null;
    final file = File.fromUri(uri);
    final root = await directory();
    if (!p.equals(file.parent.absolute.path, root.absolute.path)) return null;
    await _ensureRecordIndex();
    final record = _recordFor(file);
    final data = await _readRecord(record);
    if (data == null ||
        data['file'] != p.basename(file.path) ||
        _pendingDeletes.containsKey(file.path)) {
      throw const FileSystemException('本地缓存已失效或未通过完整校验');
    }
    final stat = await file.stat();
    if (stat.type != FileSystemEntityType.file || stat.size != data['length']) {
      await _retire(record, file, data);
      throw const FileSystemException('本地缓存已失效或未通过完整校验');
    }
    final fingerprint = (
      stat.size,
      stat.modified.microsecondsSinceEpoch,
      stat.changed.microsecondsSinceEpoch,
    );
    if (_verified[file.path] != fingerprint &&
        await audioFileChecksum(file.path)
                .timeout(const Duration(seconds: 15)) !=
            data['checksum']) {
      await _retire(record, file, data);
      throw const FileSystemException('本地缓存已失效或未通过完整校验');
    }
    _verified[file.path] = fingerprint;
    _leases.update(file.path, (n) => n + 1, ifAbsent: () => 1);
    return AudioCacheLease(file, () => release(file.path));
  });

  /// 只在开始实际播放时更新时间。预取和文件校验只借用租约。
  Future<void> recordPlayed(File file, int playedAt) => _serial(() async {
    if (!_storedLengths.containsKey(file.path)) return;
    final record = _recordFor(file);
    final data = await _readRecord(record);
    if (data == null ||
        data['file'] != p.basename(file.path) ||
        _pendingDeletes.containsKey(file.path)) {
      return;
    }
    if (_touchPlayed(data, playedAt)) await _writeRecord(record, data);
  });

  bool _touchPlayed(Map<String, dynamic> data, int? playedAt) {
    final previous = data['lastPlayedAt'];
    if (playedAt == null || (previous is int && previous >= playedAt)) {
      return false;
    }
    data['lastPlayedAt'] = playedAt;
    data['accessed'] = playedAt;
    return true;
  }

  /// 先原子移出可读索引，再等最后一个租约归还。标记也用于进程重启后的恢复。
  Future<bool> _retire(
    File record,
    File file,
    Map<String, dynamic> data,
  ) async {
    if (!_pendingDeletes.containsKey(file.path)) {
      final marker = await record.rename(_deleteMarker(record).path);
      _pendingDeletes[file.path] = marker;
      _removeRecordFromIndex(record, data);
      _forgetPendingMetadata(_recordKeys(data));
      _verified.remove(file.path);
      changes.add(null);
    }
    return _deleteRetired(file.path);
  }

  Future<bool> _deleteRetired(String path) async {
    final marker = _pendingDeletes[path];
    if (marker == null || _leases.containsKey(path)) return false;
    final file = File(path);
    if (await file.exists()) await file.delete();
    _setStoredLength(path, 0);
    if (await marker.exists()) await marker.delete();
    _pendingDeletes.remove(path);
    changes.add(null);
    return true;
  }

  /// 归还租约后完成待删除任务；回收因租约受阻时再尝试裁剪。
  void release(String path) {
    final count = _leases[path] ?? 0;
    if (count > 1) {
      _leases[path] = count - 1;
      return;
    }
    _leases.remove(path);
    if (_pendingDeletes.containsKey(path)) {
      unawaited(
        _serial(() => _deleteRetired(path)).catchError((Object _) => false),
      );
    }
    if (_needsLeaseRelease || _trimJob != null) _scheduleTrim();
  }

  /// 为 [track] 与解析出的播放地址创建一个流式缓存音频源，并登记以便统一
  /// 管理写入开关与中断清理。[originalTrack] 记录别名曲目的身份。
  CachingAudioSource source(
    Track track,
    ResolvedTrackUrl resolved, {
    Track? originalTrack,
  }) {
    final source = CachingAudioSource(
      this,
      track,
      resolved,
      originalTrack: originalTrack,
    );
    _writers.add(source);
    return source;
  }

  /// 在后台下载、校验并缓存在线音频。队列预热可在切歌或暂停时取消。
  Future<void> cacheStream(
    Track track,
    ResolvedTrackUrl resolved, {
    required Track originalTrack,
    Duration? expectedDuration,
    CancellationSignal? cancellation,
    int? playedAt,
  }) async {
    final generation = _writeGeneration;
    final warmNext = cancellation != null;
    final background = _writers
        .where(
          (writer) =>
              writer.cacheOnly && writer.storeEnabled && !writer.cancelled,
        )
        .firstOrNull;
    if (cancellation != null &&
        !cancellation.isCancelled &&
        background != null &&
        !background.warmNext) {
      await background.close();
    }
    if (generation != _writeGeneration ||
        cancellation?.isCancelled == true ||
        _writers.any(
          (writer) =>
              writer.storeEnabled &&
              !writer.cancelled &&
              (writer.cacheOnly ||
                  (writer.track.key == track.key &&
                      writer.resolved.quality == resolved.quality)),
        )) {
      return;
    }
    final writer = CachingAudioSource(
      this,
      track,
      resolved,
      originalTrack: originalTrack,
      cacheOnly: true,
      expectedDuration: expectedDuration,
      warmNext: warmNext,
      playedAt: playedAt,
    );
    _writers.add(writer);
    try {
      final transfer = writer._startTransfer();
      if (cancellation == null) {
        await transfer;
      } else {
        await Future.any([transfer, cancellation.whenCancelled]);
      }
    } finally {
      await writer.close();
    }
  }

  /// 发布一条下载完成的音频：把 .part 临时文件重命名为正式内容文件，写出边车
  /// 记录作为原子提交凭据，合并此前暂存的元数据，登记指纹与租约并触发容量裁剪。
  /// 若源已取消或不再允许写入则不落盘。文件身份以 (曲目键, 音质, 版本指纹) 派生的哈希命名。
  Future<void> publish(
    CachingAudioSource source,
    File file,
    String checksum,
    int length,
    String extension,
  ) => _serial(() async {
    if (source.cancelled || !source.storeEnabled) return;
    final id = fingerprint(
      '${source.track.key}|${source.resolved.quality}|$checksum',
    );
    final target = File(p.join(file.parent.path, '$id.$extension'));
    if (await _hasPendingDelete(target) ||
        await _reuseFile(
          target,
          checksum,
          source.originalTrack,
          source.playedAt,
        ) ||
        _leases.containsKey(target.path)) {
      return;
    }
    // 已打开的读取句柄在重命名后仍持有同一 inode；新的区间读取使用发布后的
    // 路径。因此无需再复制出一份重复的音频文件。
    await file.rename(target.path);
    source.file = target;
    final playedAt = source.playedAt;
    await _recordFile(
      target,
      track: source.track,
      originalTrack: source.originalTrack,
      quality: source.resolved.quality,
      checksum: checksum,
      length: length,
      playedAt: playedAt,
    );
    _reservations.remove(source);
    source.publishedPath = target.path;
    final latestPlayedAt = source.playedAt;
    if (latestPlayedAt != null && latestPlayedAt != playedAt) {
      unawaited(recordPlayed(target, latestPlayedAt).catchError((Object _) {}));
    }
    changes.add(null);
    _scheduleTrim();
  });

  /// 缓存已解析为本机文件的完整音频，并为播放器保留租约。
  Future<AudioCacheLease?> cacheFile(
    Track track,
    ResolvedTrackUrl resolved, {
    Track? originalTrack,
    required bool Function() canWrite,
  }) => _serial(() async {
    if (!canWrite()) return null;
    final file = File.fromUri(Uri.parse(resolved.url));
    final length = await file.length();
    if (length <= 0 || length > maxBytes) return null;
    if (!await _canReserve(length)) {
      _scheduleTrim(requestedBytes: length);
      return null;
    }
    final extension = audioExtension(
      await file.openRead(0, min(16, length)).first,
    );
    final checksum = await audioFileChecksum(file.path);
    final id = fingerprint('${track.key}|${resolved.quality}|$checksum');
    final root = await (await directory()).create(recursive: true);
    final target = File(p.join(root.path, '$id.$extension'));
    if (!canWrite() || await _hasPendingDelete(target)) {
      return null;
    }
    if (await _reuseFile(target, checksum, originalTrack, null)) {
      _leases.update(target.path, (n) => n + 1, ifAbsent: () => 1);
      return AudioCacheLease(target, () => release(target.path));
    }
    if (_leases.containsKey(target.path)) return null;
    final temporary = File(p.join(root.path, '$id.part'));
    try {
      await file.copy(temporary.path);
      if (!canWrite()) return null;
      await temporary.rename(target.path);
      await _recordFile(
        target,
        track: track,
        originalTrack: originalTrack,
        quality: resolved.quality,
        checksum: checksum,
        length: length,
      );
      changes.add(null);
      _scheduleTrim();
      return AudioCacheLease(target, () => release(target.path));
    } finally {
      if (await temporary.exists()) await temporary.delete();
    }
  });

  /// 直链换新时复用同一版本，沿用已确认内容并补齐原曲关联。
  Future<bool> _reuseFile(
    File target,
    String checksum,
    Track? originalTrack,
    int? playedAt,
  ) async {
    final record = _recordFor(target);
    final data = await _readRecord(record);
    if (data == null || data['checksum'] != checksum) return false;
    final stat = await target.stat();
    if (stat.type != FileSystemEntityType.file || stat.size != data['length']) {
      return false;
    }
    final fingerprint = (
      stat.size,
      stat.modified.microsecondsSinceEpoch,
      stat.changed.microsecondsSinceEpoch,
    );
    if (_verified[target.path] != fingerprint &&
        await audioFileChecksum(target.path)
                .timeout(const Duration(seconds: 15)) !=
            checksum) {
      return false;
    }
    _verified[target.path] = fingerprint;
    final keys = _recordKeys(data).toSet();
    final original = originalTrack?.key.toString();
    final hasNewAlias = original != null && keys.add(original);
    if (hasNewAlias) {
      data['originalSongs'] = (keys..remove(data['song'])).toList();
    }
    final updatedTime = _touchPlayed(data, playedAt);
    final pending = _takePendingMetadata(data['song'] as String, original);
    if (pending?.coverUrl case final cover?) {
      data['coverUrl'] = cover.toString();
    }
    if (pending?.lyrics case final lyrics?) data['lyrics'] = lyrics;
    if (hasNewAlias || updatedTime || pending != null) {
      await _writeRecord(record, data);
      _indexRecord(record, data);
    }
    return true;
  }

  Future<void> _recordFile(
    File target, {
    required Track track,
    required Track? originalTrack,
    required String quality,
    required String checksum,
    required int length,
    int? playedAt,
  }) async {
    final providerPayload = _storeProviderPayload(track.providerPayload);
    final pending = _takePendingMetadata(
      track.key.toString(),
      originalTrack?.key.toString(),
    );
    final coverUrl =
        pending?.coverUrl ?? track.coverUrl ?? originalTrack?.coverUrl;
    var lyrics = pending?.lyrics;
    if (lyrics == null) {
      final existing =
          await _readCachedLyrics(track.key) ??
          (originalTrack == null || originalTrack.key == track.key
              ? null
              : await _readCachedLyrics(originalTrack.key));
      if (existing != null) lyrics = _safeEncodeLyrics(existing);
    }
    final record = _recordFor(target);
    final now = DateTime.now();
    final data = <String, dynamic>{
      'validator': 1,
      'song': track.key.toString(),
      if (originalTrack != null) 'originalSong': originalTrack.key.toString(),
      'quality': quality,
      'version': checksum,
      'file': p.basename(target.path),
      'length': length,
      'checksum': checksum,
      'status': 200,
      'coveredRanges': [
        [0, length],
      ],
      'title': track.title,
      'artists': track.artists.map((a) => a.name).toList(),
      ...?coverUrl == null ? null : {'coverUrl': coverUrl.toString()},
      ...?lyrics == null ? null : {'lyrics': lyrics},
      ...?providerPayload == null ? null : {'providerPayload': providerPayload},
      'completedAt': now.toUtc().toIso8601String(),
      'verifiedAt': now.toUtc().toIso8601String(),
      'accessed': playedAt ?? now.millisecondsSinceEpoch,
      'uses': 0,
      'lastPlayedAt': playedAt,
    };
    await _writeRecord(record, data);
    _indexRecord(record, data);
    final stat = await target.stat();
    _setStoredLength(target.path, stat.size);
    _verified[target.path] = (
      stat.size,
      stat.modified.microsecondsSinceEpoch,
      stat.changed.microsecondsSinceEpoch,
    );
    _leases.update(target.path, (n) => n + 1, ifAbsent: () => 1);
    lastError = null;
  }

  /// 以「先写临时文件再原子重命名」的方式落盘边车记录，保证读者永远只会看到
  /// 完整写入的旧版或新版，不会读到半截 JSON。
  Future<void> _writeRecord(File record, Map<String, dynamic> data) async {
    final temp = File('${record.path}.tmp');
    var bytes = utf8.encode(jsonEncode(data));
    if (bytes.length > _maxRecordBytes && data.containsKey('lyrics')) {
      data.remove('lyrics');
      bytes = utf8.encode(jsonEncode(data));
    }
    await temp.writeAsBytes(bytes, flush: true);
    await temp.rename(record.path);
  }

  /// 取出并移除某曲目的暂存元数据，资源键与原曲键二者取较完整的一份（字段级回退）。
  _PendingCacheMetadata? _takePendingMetadata(
    String resourceKey,
    String? originalKey,
  ) {
    final resource = _pendingMetadata.remove(resourceKey);
    final original = originalKey == null
        ? null
        : _pendingMetadata.remove(originalKey);
    if (resource == null) return original;
    if (original == null) return resource;
    return _PendingCacheMetadata(
      coverUrl: resource.coverUrl ?? original.coverUrl,
      lyrics: resource.lyrics ?? original.lyrics,
    );
  }

  void _forgetPendingMetadata(Iterable<String> keys) {
    for (final key in keys) {
      _pendingMetadata.remove(key);
      _metadataHints.remove(key);
    }
  }

  /// 已落盘的缓存及仍由写入任务持有的暂存字节。
  Future<int> usedBytes() => _serial(() async {
    await _ensureRecordIndex();
    return _storedBytes + _reservedBytes - _unwrittenBytes;
  });

  /// 多个回收请求共享同一任务。每批结束后允许前台读取文件和租约。
  Future<void> trim() {
    _trimRequested = true;
    return _trimJob ??= _runTrims();
  }

  Future<void> _runTrims() async {
    try {
      while (_trimRequested) {
        _trimRequested = false;
        await _trim();
      }
    } finally {
      _trimJob = null;
    }
  }

  void _scheduleTrim({int requestedBytes = 0}) {
    _requestedBytes = max(_requestedBytes, requestedBytes);
    unawaited(trim().catchError((Object _) {}));
  }

  Future<int> _spaceShortfall(int additionalBytes) async {
    final read = readAvailableBytes;
    if (read == null) return 0;
    try {
      final available = await read();
      return available == null
          ? 0
          : max(
              0,
              _minFreeBytes + _unwrittenBytes + additionalBytes - available,
            );
    } catch (_) {
      return 0;
    }
  }

  Future<bool> _canReserve(int bytes) async {
    await _ensureRecordIndex();
    final other = await otherUsedBytes?.call() ?? 0;
    return _storedBytes + _reservedBytes + other + bytes <= maxBytes &&
        await _spaceShortfall(bytes) == 0;
  }

  Future<bool> _reserve(CachingAudioSource source, int bytes) =>
      _serial(() async {
        if (source.cancelled || bytes <= 0 || bytes > maxBytes) return false;
        if (!await _canReserve(bytes)) {
          _scheduleTrim(requestedBytes: bytes);
          return false;
        }
        if (source.cancelled) return false;
        _reservations[source] = bytes;
        return true;
      });

  /// 移除指定缓存曲目的各音质版本。正在播放的文件在归还租约后再删除。
  Future<Set<SongKey>> removeTracks(Set<SongKey> tracks) => _serial(() async {
    final keys = {for (final key in tracks) key.toString(): key};
    final failures = <SongKey>{};
    if (keys.isEmpty) return failures;
    await _ensureRecordIndex();
    _forgetPendingMetadata(keys.keys);

    for (final writer in _writers) {
      if (tracks.contains(writer.track.key)) writer._disableStore();
    }
    for (final (record, data) in await _entries()) {
      final key = keys[data['song']];
      if (key == null) continue;
      try {
        await _retire(record, _audioFile(record, data), data);
      } on FileSystemException {
        failures.add(key);
      }
    }
    return failures;
  });

  // 新条目明确区分预热和播放。旧条目以最后访问时间过渡到新策略。
  int _playOrder(Map<String, dynamic> data) => switch (data) {
    {'lastPlayedAt': final int playedAt} => playedAt,
    {'lastPlayedAt': null} => -1,
    _ => data['accessed'] as int,
  };

  /// 达到高水位或写入空间不足时，分批淘汰未播放和最久未播放的音频。
  Future<void> _trim() async {
    final plan = await _serial(() async {
      await _ensureRecordIndex();
      for (final path in _pendingDeletes.keys.toList()) {
        await _deleteRetired(path).catchError((Object _) => false);
      }
      final requested = _requestedBytes;
      _requestedBytes = 0;
      final other = await otherUsedBytes?.call() ?? 0;
      bool shouldTrim(int used, int missing) =>
          CacheWatermarks.shouldTrim(used, maxBytes) ||
          (_needsLeaseRelease && used > CacheWatermarks.target(maxBytes)) ||
          used + requested > maxBytes ||
          missing > 0;
      var used = _storedBytes + _reservedBytes + other;
      var missing = requested == 0 ? 0 : await _spaceShortfall(requested);
      if (!shouldTrim(used, missing)) {
        _needsLeaseRelease = false;
        return null;
      }
      if (missing > 0) {
        for (final writer in _writers) {
          if (writer.cacheOnly) writer._disableStore();
        }
      }
      await _reconcileFiles();
      used = _storedBytes + _reservedBytes + other;
      missing = requested == 0 ? 0 : await _spaceShortfall(requested);
      if (!shouldTrim(used, missing)) {
        _needsLeaseRelease = false;
        return null;
      }
      final target = min(
        CacheWatermarks.target(maxBytes),
        min(maxBytes - requested, used - missing),
      ).clamp(0, maxBytes);
      final entries = await _entries();
      entries.sort((a, b) {
        final age = _playOrder(a.$2).compareTo(_playOrder(b.$2));
        return age != 0
            ? age
            : (b.$2['length'] as int).compareTo(a.$2['length'] as int);
      });
      return (target: target, other: other, entries: entries);
    });
    if (plan == null) return;
    final (:target, :other, :entries) = plan;
    const batchSize = 16;
    var skippedLease = false;
    for (var start = 0; start < entries.length; start += batchSize) {
      final done = await _serial(() async {
        for (final (record, previous) in entries.skip(start).take(batchSize)) {
          if (_storedBytes + _reservedBytes + other <= target) return true;
          final file = _audioFile(record, previous);
          if (_leases.containsKey(file.path)) {
            skippedLease = true;
            continue;
          }
          if (_pendingDeletes.containsKey(file.path)) continue;
          final current = await _readRecord(record);
          if (current == null ||
              current['checksum'] != previous['checksum'] ||
              _playOrder(current) != _playOrder(previous)) {
            continue;
          }
          await _retire(record, file, current).catchError((Object _) => false);
        }
        return false;
      });
      if (done) break;
    }
    final audioBytes = _storedBytes + _reservedBytes;
    _needsLeaseRelease = audioBytes + other > target && skippedLease;
    if (audioBytes + other > target && trimOtherCache != null) {
      await trimOtherCache!((target - audioBytes).clamp(0, maxBytes));
    }
  }

  /// 清空整个离线缓存：关闭所有在写源的落盘开关，删除无租约的记录与文件，
  /// 有租约的标记为释放后再删，最后重置索引与暂存元数据。
  Future<void> clear() => _serial(() async {
    // 取消发布新缓存，但允许正在播放的流继续读完。
    disableWrites();
    await _ensureRecordIndex();
    FileSystemException? failure;
    for (final (record, data) in await _entries()) {
      try {
        await _retire(record, _audioFile(record, data), data);
      } on FileSystemException catch (error) {
        failure ??= error;
      }
    }
    _pendingMetadata.clear();
    _metadataHints.clear();
    if (failure != null) throw failure;
  });

  /// 关闭所有在写源的落盘开关，用于离线模式等场景：仍可播放但不再新增缓存。
  void disableWrites() {
    _writeGeneration++;
    for (final writer in _writers) {
      writer._disableStore();
    }
  }

  /// 清理上次进程被中断时残留的临时/孤立文件：跳过仍在写入的文件与有记录凭据
  /// 的正式内容，删除其余既无活动写入也无边车记录的非 .json 文件。
  Future<void> cleanupInterrupted() => _serial(_reconcileFiles);

  Future<void> _reconcileFiles() async {
    await _ensureRecordIndex();
    final root = await directory();
    final files = await root.exists()
        ? await root
              .list(followLinks: false)
              .where((entry) => entry is File)
              .cast<File>()
              .toList()
        : const <File>[];
    final existing = files.map((file) => file.path).toSet();
    for (final path in _storedLengths.keys.toList()) {
      if (existing.contains(path)) continue;
      _setStoredLength(path, 0);
      _verified.remove(path);
      final file = File(path);
      final record = _recordFor(file);
      final data = await _readRecord(record);
      if (data != null) {
        await _retire(record, file, data).catchError((Object _) => false);
      }
    }
    for (final marker in files) {
      if (!marker.path.endsWith('.json$_deleteSuffix')) continue;
      final data = await _readRecord(marker);
      if (data == null) {
        await marker.delete().catchError((Object _) => marker);
        continue;
      }
      final file = _audioFile(marker, data);
      final stat = await file.stat();
      if (stat.type == FileSystemEntityType.file) {
        _setStoredLength(file.path, stat.size);
      }
      _pendingDeletes[file.path] = marker;
      await _deleteRetired(file.path).catchError((Object _) => false);
    }
    final active = _writers.map((s) => s.file?.path).toSet();
    for (final file in files) {
      if (!_managedPayload.hasMatch(p.basename(file.path)) ||
          active.contains(file.path) ||
          _leases.containsKey(file.path) ||
          _pendingDeletes.containsKey(file.path) ||
          await _recordFor(file).exists() ||
          !await file.exists()) {
        continue;
      }
      try {
        await file.delete();
        _setStoredLength(file.path, 0);
      } on FileSystemException {
        final stat = await file.stat();
        _setStoredLength(file.path, stat.size);
      }
    }
  }
}

/// 一条记录发布前暂存的元数据片段（封面、已编码歌词），待发布时合并进正式记录。
final class _PendingCacheMetadata {
  const _PendingCacheMetadata({this.coverUrl, this.lyrics});

  final Uri? coverUrl;
  final Map<String, dynamic>? lyrics;
}

/// 从记录字段解析并校验可对外使用的公共封面 URL，非法或空值返回 null。
Uri? _coverUrl(Object? value) {
  if (value is! String || value.trim().isEmpty) return null;
  try {
    final uri = Uri.parse(value);
    return validatePublicCatalogUri(uri, 'cache.coverUrl');
  } catch (_) {
    return null;
  }
}

/// 判断记录是否归属于 [key]：匹配歌曲键或其原曲别名键皆算命中。
Iterable<String> _recordKeys(Map<String, dynamic> data) sync* {
  yield data['song'] as String;
  if (data['originalSong'] case final String original) yield original;
  if (data['originalSongs'] case final List<dynamic> aliases) {
    yield* aliases.whereType<String>();
  }
}

bool _recordMatches(Map<String, dynamic> data, SongKey key) =>
    _recordKeys(data).contains(key.toString());

/// 将歌词文档序列化为可写入缓存记录的 Map（毫秒时间戳 + 文本）。
Map<String, dynamic> _encodeLyrics(LyricsDocument lyrics) => {
  'fetchedAt': lyrics.fetchedAt.toIso8601String(),
  'sourceCode': lyrics.sourceCode?.value,
  'lines': _encodeLyricLines(lyrics.lines),
  'translatedLines': _encodeLyricLines(lyrics.translatedLines),
  'romanizedLines': _encodeLyricLines(lyrics.romanizedLines),
};

/// 编码歌词并在超出安全阈值时放弃，确保整条音频缓存记录仍可读。
Map<String, dynamic>? _safeEncodeLyrics(LyricsDocument lyrics) {
  if (lyrics.lines.isEmpty) return null;
  final encoded = _encodeLyrics(lyrics);
  // 让缓存记录保持在 _readRecord 的 256 KiB 安全上限之内。过大的译文绝不能
  // 导致整个音频条目变得不可用。
  return utf8.encode(jsonEncode(encoded)).length <= 200 * 1024 ? encoded : null;
}

/// 将歌词行列表序列化为字段 Map 列表，仅在存在结束时间时写入 endMs。
List<Map<String, dynamic>> _encodeLyricLines(List<LyricLine> lines) => [
  for (final line in lines)
    {
      'startMs': line.start.inMilliseconds,
      if (line.end != null) 'endMs': line.end!.inMilliseconds,
      'text': line.text,
    },
];

/// 从记录字段反序列化歌词文档；缺失关键时间戳或主歌词为空时返回 null。
LyricsDocument? _decodeLyrics(Object? raw, SongKey key) {
  if (raw is! Map) return null;
  try {
    final value = Map<String, dynamic>.from(raw);
    final fetchedAt = DateTime.tryParse(value['fetchedAt'] as String? ?? '')
        ?.toUtc();
    if (fetchedAt == null) return null;
    List<LyricLine> decodeLines(Object? rawLines) {
      if (rawLines is! List) return const [];
      return [
        for (final rawLine in rawLines)
          if (rawLine is Map)
            LyricLine(
              start: Duration(milliseconds: rawLine['startMs'] as int),
              end: rawLine['endMs'] == null
                  ? null
                  : Duration(milliseconds: rawLine['endMs'] as int),
              text: rawLine['text'] as String,
            ),
      ];
    }

    final lines = decodeLines(value['lines']);
    if (lines.isEmpty) return null;
    final source = value['sourceCode'] as String?;
    return LyricsDocument(
      trackKey: key,
      lines: lines,
      translatedLines: decodeLines(value['translatedLines']),
      romanizedLines: decodeLines(value['romanizedLines']),
      sourceCode: source == null ? null : SourceCode(source),
      fetchedAt: fetchedAt,
    );
  } catch (_) {
    return null;
  }
}

/// 一次「缓存转下载」的结果：已复制到目标目录的临时文件与资源元数据，
/// 提交时才删除原缓存条目，保证下载失败不破坏既有缓存。
class CachedDownloadTransfer {
  /// 创建转存结果。[_commit] 是提交回调，负责删除原缓存记录/文件并广播变更。
  CachedDownloadTransfer(
    this.file,
    this.quality,
    this.resourceTrack,
    this._commit, {
    this.lyrics,
  });
  final File file;
  final String quality;
  final Track resourceTrack;
  final LyricsDocument? lyrics;

  /// 资源实际所属平台的来源标识。
  String get source => resourceTrack.key.sourceCode.value;
  final Future<void> Function() _commit;

  /// 提交转存：删除被提升的缓存条目，使下载文件成为唯一副本。
  Future<void> commit() => _commit();
}

/// 缓存文件的一次性租约：在引用计数保护下持有可播放文件，[release] 归还后才能被清理。
class AudioCacheLease {
  /// 创建租约。[_release] 在归还时递减缓存层的引用计数。
  AudioCacheLease(this.file, this._release, {this.resourceTrack});
  final File file;
  final Track? resourceTrack;
  final void Function() _release;
  bool _released = false;
  /// 归还租约，重复调用无副作用，避免误减引用计数导致提前删除仍在播放的文件。
  void release() {
    if (!_released) {
      _released = true;
      _release();
    }
  }
}

/// 通过原生方法通道校验音频文件的容器完整性与时长，30 秒超时兜底防止挂起。
Future<void> _validateNativeAudio(File file, Duration? expected) async {
  await const MethodChannel('noramusic/audio_cache')
      .invokeMethod<void>('validate', {
        'path': file.path,
        'expectedDurationMs': expected?.inMilliseconds,
        'deadline': DateTime.now().millisecondsSinceEpoch + 30000,
      })
      .timeout(const Duration(seconds: 30));
}

/// 普通缓存准入失败时，播放器仍可用在线地址直接播放。
final class _CacheWriteSkipped implements Exception {
  const _CacheWriteSkipped();
}

/// 单次顺序 HTTP 传输写入磁盘暂存区，可同时为播放器提供字节区间。
/// 区间读取使用同一份暂存数据，拖动进度条不会混用不同版本的资源。
class CachingAudioSource extends StreamAudioSource {
  /// 创建缓存音频源。[cache] 是所属缓存，[track] 为待播曲目，[resolved] 为解析出的
  /// 播放地址，[originalTrack] 记录别名曲目的原始身份。
  CachingAudioSource(
    this.cache,
    this.track,
    this.resolved, {
    this.originalTrack,
    this.cacheOnly = false,
    this.expectedDuration,
    this.warmNext = false,
    this.playedAt,
  });
  final AudioFileCache cache;
  final Track track;
  final ResolvedTrackUrl resolved;
  final Track? originalTrack;
  final bool cacheOnly;
  final Duration? expectedDuration;
  final bool warmNext;
  int? playedAt;
  static const _maxAudioBytes = 512 * 1024 * 1024;
  static const _preloadBytes = 16 * 1024 * 1024;
  static const _unknownLengthBytes = 32 * 1024 * 1024;
  final _http = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 30),
      followRedirects: false,
    ),
  );
  final _token = CancelToken();
  final _headers = Completer<void>();
  Completer<void> _changed = Completer<void>();
  File? file;
  String? publishedPath;
  int received = 0;
  int? length;
  String contentType = 'application/octet-stream';
  Object? failure;
  bool finished = false;
  bool cancelled = false;
  bool storeEnabled = true;
  Future<void>? _transfer;
  Future<void> _startTransfer() => _transfer ??= _run();

  /// 等到响应头及暂存配额就绪后，播放器才使用这个音频源。
  Future<bool> prepareForPlayback() async {
    unawaited(_startTransfer());
    await _headers.future.timeout(
      const Duration(seconds: 12),
      onTimeout: () {},
    );
    return _headers.isCompleted && !cancelled && failure == null;
  }

  void markPlayed(int time) {
    playedAt = time;
    final path = publishedPath;
    if (path != null) {
      unawaited(cache.recordPlayed(File(path), time).catchError((Object _) {}));
    }
  }

  /// 传输完成信号：尚未开始时立即完成，否则等待实际传输结束。
  Future<void> get completion => _transfer ?? Future<void>.value();
  Timer? _deadline;
  final _diagnosticElapsed = Stopwatch()..start();
  bool _requestLogged = false;
  bool _headersLogged = false;
  bool _firstBytesLogged = false;

  /// 向诊断服务上报一条带相对耗时的事件；未配置诊断服务时静默跳过。
  void _diagnostic(String message, {String details = ''}) {
    cache.diagnostics?.record(
      '音频缓存',
      message,
      elapsedMs: _diagnosticElapsed.elapsedMilliseconds,
      details: details,
    );
  }

  /// 唤醒所有等待新增字节的可读区间：换上一个新的完成信号并完结旧信号。
  void _notify() {
    final old = _changed;
    _changed = Completer<void>();
    if (!old.isCompleted) old.complete();
  }

  /// 传输被取消时抛出异常，作为各读写步骤的统一取消检查点。
  void _check() {
    if (cancelled) throw StateError('Audio transfer cancelled');
  }

  /// 播放器请求音频区间：惰性启动传输，等待响应头就绪后按 [start]/[end] 返回
  /// 流式响应。区间基于暂存区实际收到的字节，随下载推进逐步可读。
  @override
  Future<StreamAudioResponse> request([int? start, int? end]) async {
    if (!_requestLogged) {
      _requestLogged = true;
      _diagnostic(
        'CachingAudioSource 请求开始',
        details:
            'quality=${resolved.quality}; range=${start ?? 0}-${end ?? 'eof'}',
      );
    }
    unawaited(_startTransfer());
    await _headers.future;
    _check();
    if (failure != null) throw failure!;
    final from = start ?? 0;
    final to = length == null ? end : min(end ?? length!, length!);
    if (from < 0 || (to != null && from >= to)) {
      throw RangeError('Invalid audio range');
    }
    return StreamAudioResponse(
      rangeRequestsSupported: length != null,
      sourceLength: length,
      contentLength: to == null ? null : to - from,
      offset: from,
      contentType: contentType,
      stream: _read(from, to),
    );
  }

  /// 从暂存文件的 [from] 位置流式读取至 [to]（为空读到结尾）。当目标字节尚未
  /// 下载到位时挂起等待下一次 [_notify]，使边下边播与拖动进度条能安全协同；
  /// 每轮循环重新检查取消与失败，读取句柄在 finally 中确保关闭。
  Stream<List<int>> _read(int from, int? to) async* {
    final handle = await cache._serial(() => file!.open());
    var offset = from;
    try {
      while (to == null || offset < to) {
        _check();
        if (failure != null) throw failure!;
        final signal = _changed.future;
        final available = min(received, to ?? received) - offset;
        if (available > 0) {
          await handle.setPosition(offset);
          final bytes = await handle.read(min(64 * 1024, available));
          offset += bytes.length;
          yield bytes;
        } else if (finished) {
          break;
        } else {
          await signal;
        }
      }
    } finally {
      await handle.close();
    }
  }

  /// 执行核心传输：手动跟随重定向（每跳都重新校验目标 URI 防 SSRF），写入 .part
  /// 暂存文件时推进可读字节并增量计算校验和。完整落盘后探测容器扩展名并做原生
  /// 校验。允许写入时，以已知字节长度或独立缓存的预期时长验证完整性再发布。
  /// 失败时记录错误并广播，供上层回退到重新解析。
  Future<void> _run() async {
    _deadline = Timer(
      const Duration(minutes: 3),
      () => _token.cancel('Audio deadline'),
    );
    var phase = '传输';
    try {
      var uri = Uri.parse(resolved.url);
      Response<ResponseBody>? response;
      for (var i = 0; i <= 5; i++) {
        validatePublicCatalogUri(uri, 'audio-cache');
        response = await _http.getUri<ResponseBody>(
          uri,
          cancelToken: _token,
          options: Options(
            responseType: ResponseType.stream,
            headers: {'Accept-Encoding': 'identity'},
            validateStatus: (s) => s != null && s < 400,
          ),
        );
        _check();
        if (response.statusCode == 200) break;
        await response.data!.stream.listen(null).cancel();
        final location = response.headers.value('location');
        if (response.statusCode! < 300 || location == null || i == 5) {
          throw const FormatException('Invalid audio response');
        }
        uri = uri.resolve(location);
      }
      final audioResponse = response!;
      length = int.tryParse(
        audioResponse.headers.value('content-length') ?? '',
      );
      contentType =
          audioResponse.headers.value('content-type')?.split(';').first ??
          'application/octet-stream';
      if (!_headersLogged) {
        _headersLogged = true;
        _diagnostic(
          '收到音频响应头',
          details:
              'status=${audioResponse.statusCode}; contentType=$contentType; length=${length ?? 'unknown'}',
        );
      }
      if (contentType.startsWith('text/') || contentType.contains('json')) {
        await audioResponse.data!.stream.listen(null).cancel();
        throw const FormatException('Not an audio response');
      }
      final budget = length ?? (warmNext ? _preloadBytes : _unknownLengthBytes);
      final limit = warmNext ? _preloadBytes : _maxAudioBytes;
      if (budget > limit ||
          (!cacheOnly && length == null) ||
          !await cache._reserve(this, budget)) {
        await audioResponse.data!.stream.listen(null).cancel();
        throw const _CacheWriteSkipped();
      }
      final root = await cache.directory();
      await root.create(recursive: true);
      _check();
      file = File(
        p.join(
          root.path,
          '${AudioFileCache.fingerprint('${track.key}-${DateTime.now().microsecondsSinceEpoch}')}.part',
        ),
      );
      final digest = AccumulatorSink<Digest>();
      // iOS 独立缓存分块响应时，以已知的播放时长和原生解码共同校验完整性。
      final duration = expectedDuration ?? track.duration;
      final canVerify =
          length != null ||
          (cacheOnly && (duration ?? Duration.zero) > Duration.zero);
      final hash = storeEnabled && canVerify
          ? sha256.startChunkedConversion(digest)
          : null;
      final writer = await file!.open(mode: FileMode.write);
      _headers.complete();
      try {
        await for (final chunk in audioResponse.data!.stream) {
          _check();
          if (received + chunk.length > budget) {
            throw const _CacheWriteSkipped();
          }
          await writer.writeFrom(chunk);
          if (storeEnabled) hash?.add(chunk);
          received += chunk.length;
          if (!_firstBytesLogged && chunk.isNotEmpty) {
            _firstBytesLogged = true;
            _diagnostic(
              '收到第一批音频字节',
              details: 'bytes=${chunk.length}; received=$received',
            );
          }
          _notify();
        }
        await writer.flush();
      } finally {
        hash?.close();
        await writer.close();
      }
      _check();
      if (received == 0 || (length != null && received != length)) {
        throw const FormatException('Incomplete audio transfer');
      }
      finished = true;
      _notify();
      if (storeEnabled && hash != null) {
        phase = '校验';
        final checksum = digest.events.single.toString();
        final reader = await file!.open();
        late String extension;
        try {
          extension = audioExtension(await reader.read(16));
        } finally {
          await reader.close();
        }
        if (cacheOnly) {
          // AVAudioFile 需要正确的扩展名。这仍是暂存文件，由边车记录决定是否发布。
          await cache._serial(() async {
            _check();
            file = await file!.rename('${file!.path}.$extension');
          });
        }
        await Future.any<void>([
          cache.validate(file!, duration),
          _token.whenCancel.then<void>(
            (_) => throw StateError('Audio validation cancelled'),
          ),
        ]);
        _check();
        if (storeEnabled) {
          phase = '发布';
          await cache.publish(this, file!, checksum, received, extension);
          if (publishedPath != null) {
            _diagnostic('音频缓存已写入', details: 'bytes=$received');
          }
        }
      }
    } catch (error) {
      if (!finished) failure = error;
      if (!cancelled && error is! _CacheWriteSkipped) {
        final reason = switch (error) {
          DioException(:final response, :final type) =>
            response?.statusCode?.toString() ?? type.name,
          PlatformException(:final code) => code,
          _ => error.runtimeType.toString(),
        };
        _diagnostic(
          '音频缓存写入失败',
          details: '阶段=$phase; bytes=$received; error=$reason',
        );
        if (!warmNext) {
          cache.lastError = '音频缓存失败，可重新播放重试';
          cache.changes.add(null);
        }
      }
    } finally {
      finished = true;
      if (!_headers.isCompleted) _headers.complete();
      _notify();
      _deadline?.cancel();
      _http.close(force: true);
    }
  }

  Future<void>? _closing;

  void _disableStore() {
    storeEnabled = false;
    if (cacheOnly) {
      cancelled = true;
      _token.cancel();
    }
  }

  /// 关闭音频源，幂等：多次调用复用同一次关闭流程。
  Future<void> close() => _closing ??= _close();

  /// 标记取消、中断 HTTP 传输并等待其结束：若已发布则归还缓存租约，否则删除残留
  /// 暂存文件，最后把自己从缓存的在写源集合中移除。
  Future<void> _close() async {
    cancelled = true;
    _token.cancel();
    _notify();
    try {
      await _transfer;
      final published = publishedPath;
      if (published != null) {
        publishedPath = null;
        cache.release(published);
      } else if (file != null && await file!.exists()) {
        await file!.delete();
      }
    } finally {
      cache._reservations.remove(this);
      cache._writers.remove(this);
    }
  }
}
