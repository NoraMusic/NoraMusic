// just_audio 0.10 uses the documented streaming-source API for its local proxy.
// ignore_for_file: experimental_member_use
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:just_audio/just_audio.dart';
import 'package:noramusic/domain/models/catalog_uri.dart';
import 'package:noramusic/domain/models/lyrics.dart';
import 'package:noramusic/domain/models/provider_payload.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/domain/services/track_resolver.dart';
import 'package:noramusic/features/library/application/audio_file_format.dart';
import 'package:noramusic/features/library/application/audio_file_checksum.dart';
import 'package:noramusic/domain/services/source_diagnostics_service.dart';
import 'package:path/path.dart' as p;

typedef AudioFileValidator = Future<void> Function(File, Duration?);

/// A private cache namespace. Sidecars are the atomic commit record; .part
/// files and files without evidence are never returned as offline assets.
class AudioFileCache {
  AudioFileCache({
    required this.directory,
    AudioFileValidator? validate,
    this.diagnostics,
  }) : validate = validate ?? validateAndroidAudio;
  final Future<Directory> Function() directory;
  final AudioFileValidator validate;
  final SourceDiagnosticsService? diagnostics;
  final _leases = <String, int>{};
  final _writers = <CachingAudioSource>{};
  final _deleteOnRelease = <String, File>{};
  // Cache entries are integrity checked once per filesystem fingerprint.
  // Recent playback can then reuse the verified file without hashing the
  // entire audio payload on every tap.
  final _verified = <String, (int, int, int)>{};
  // The record index avoids scanning the whole private cache directory on
  // every tap. Records are still read and validated before a lease is issued;
  // the index only narrows the candidate files.
  final _recordIndex = <String, Set<String>>{};
  final _pendingMetadata = <String, _PendingCacheMetadata>{};
  final _metadataHints = <String, Uri>{};
  bool _recordIndexReady = false;
  final changes = StreamController<void>.broadcast();
  Future<void> _queue = Future.value();
  String? lastError;
  int maxBytes = 4 * 1024 * 1024 * 1024;
  Future<int> Function()? otherUsedBytes;
  Future<void> Function(int)? trimOtherCache;

  Future<T> _serial<T>(Future<T> Function() action) {
    final result = _queue.then((_) => action());
    _queue = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

  static String fingerprint(String value) =>
      sha256.convert(utf8.encode(value)).toString();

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

  Future<Map<String, dynamic>?> _readRecord(File record) async {
    try {
      if (await record.length() > 256 * 1024) return null;
      final data =
          jsonDecode(await record.readAsString()) as Map<String, dynamic>;
      final name = data['file'] as String;
      if (!RegExp(r'^[a-f0-9]{64}\.(mp3|flac|m4a|ogg|wav|aac)$')
              .hasMatch(name) ||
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

  Future<void> _ensureRecordIndex() async {
    if (_recordIndexReady) return;
    _recordIndex.clear();
    for (final (record, data) in await _entries()) {
      final song = data['song'];
      if (song is String) {
        (_recordIndex[song] ??= <String>{}).add(record.path);
      }
    }
    _recordIndexReady = true;
  }

  void _resetRecordIndex() {
    _recordIndexReady = false;
    _recordIndex.clear();
  }

  void _indexRecord(File record, Map<String, dynamic> data) {
    final song = data['song'];
    if (song is String) {
      (_recordIndex[song] ??= <String>{}).add(record.path);
    }
  }

  Future<AudioCacheLease?> acquire(
    Track track,
    AudioQuality? preferred,
  ) => _serial(() async {
    await _ensureRecordIndex();
    final ceiling = preferred == null
        ? 4
        : TrackResolver.qualityRank(TrackResolver.qualityStrings[preferred]!);
    final entries = <(File, Map<String, dynamic>)>[];
    for (final path
        in (_recordIndex[track.key.toString()] ?? const <String>{}).toList()) {
      final record = File(path);
      final data = await _readRecord(record);
      if (data == null) {
        _recordIndex[track.key.toString()]?.remove(path);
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
      final rank = TrackResolver.qualityRank(b.$2['quality'] as String)
          .compareTo(TrackResolver.qualityRank(a.$2['quality'] as String));
      return rank != 0
          ? rank
          : (b.$2['accessed'] as int).compareTo(a.$2['accessed'] as int);
    });
    for (final (record, data) in entries) {
      final file = File(p.join(record.parent.path, data['file'] as String));
      if (_deleteOnRelease.containsKey(file.path)) continue;
      try {
        final stat = await file.stat();
        if (stat.type != FileSystemEntityType.file ||
            stat.size != data['length']) {
          _verified.remove(file.path);
          await record.delete();
          _recordIndex[track.key.toString()]?.remove(record.path);
          if (_leases.containsKey(file.path)) {
            _deleteOnRelease[file.path] = record;
          } else if (await file.exists()) {
            await file.delete();
          }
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
          _verified.remove(file.path);
          await record.delete();
          _recordIndex[track.key.toString()]?.remove(record.path);
          if (_leases.containsKey(file.path)) {
            _deleteOnRelease[file.path] = record;
          } else if (await file.exists()) {
            await file.delete();
          }
          continue;
        }
        _verified[file.path] = fingerprint;
        data['accessed'] = DateTime.now().millisecondsSinceEpoch;
        data['uses'] = (data['uses'] as int) + 1;
        await _writeRecord(record, data);
        _leases.update(file.path, (n) => n + 1, ifAbsent: () => 1);
        return AudioCacheLease(file, () => release(file.path));
      } on FileSystemException {
        if (await record.exists()) await record.delete();
      }
    }
    return null;
  });

  /// Returns the complete, verified cache inventory for the offline library.
  ///
  /// Cache records are the source of truth for the song identity and title;
  /// the payload itself is still checked before it is surfaced so an orphaned
  /// record never becomes an offline queue item.
  Future<List<Track>> cachedTracks() => _serial(() async {
    final tracks = <Track>[];
    final now = DateTime.now().toUtc();
    for (final (record, data) in await _entries()) {
      final file = File(p.join(record.parent.path, data['file'] as String));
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
        // One stale or malformed cache entry must not hide the rest.
      }
    }
    tracks.sort(
      (a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()),
    );
    return tracks;
  });

  /// Returns lyrics saved alongside a verified playback-cache entry.
  ///
  /// The lookup accepts both the requested song key and a resource key so
  /// source switching can still use lyrics that were saved for the original
  /// catalog track.
  Future<LyricsDocument?> cachedLyrics(SongKey key) => _serial(() async {
    final candidates = <(int, Map<String, dynamic>)>[];
    for (final (_, data) in await _entries()) {
      if (!_recordMatches(data, key)) continue;
      final lyrics = data['lyrics'];
      if (lyrics is! Map) continue;
      candidates.add(((data['accessed'] as int?) ?? 0, data));
    }
    candidates.sort((a, b) => b.$1.compareTo(a.$1));
    for (final (_, data) in candidates) {
      final result = _decodeLyrics(data['lyrics'], key);
      if (result != null) return result;
    }
    return null;
  });

  /// Updates metadata for all cache qualities belonging to a song.
  ///
  /// Metadata can finish loading before the audio transfer publishes its
  /// record. In that case it is held briefly and merged by [publish].
  Future<void> updateMetadata(
    Track track, {
    LyricsDocument? lyrics,
    Uri? coverUrl,
  }) => _serial(() async {
    if (lyrics == null &&
        coverUrl != null &&
        _metadataHints[track.key.toString()] == coverUrl) {
      return;
    }
    final encodedLyrics = lyrics == null ? null : _safeEncodeLyrics(lyrics);
    var updated = false;
    for (final (record, data) in await _entries()) {
      if (!_recordMatches(data, track.key)) continue;
      final next = <String, dynamic>{...data};
      if (coverUrl != null) next['coverUrl'] = coverUrl.toString();
      if (encodedLyrics != null) next['lyrics'] = encodedLyrics;
      if (next.length == data.length) continue;
      await _writeRecord(record, next);
      _indexRecord(record, next);
      updated = true;
    }
    if (!updated && (coverUrl != null || encodedLyrics != null)) {
      final previous = _pendingMetadata[track.key.toString()];
      _pendingMetadata[track.key.toString()] = _PendingCacheMetadata(
        coverUrl: coverUrl ?? previous?.coverUrl,
        lyrics: encodedLyrics ?? previous?.lyrics,
      );
      while (_pendingMetadata.length > 128) {
        _pendingMetadata.remove(_pendingMetadata.keys.first);
      }
    }
    if (coverUrl != null) _metadataHints[track.key.toString()] = coverUrl;
    if (updated) changes.add(null);
  });

  Future<CachedDownloadTransfer?> transferToDownload(
    Track track,
    AudioQuality maximum,
    Directory destination, {
    void Function()? check,
  }) => _serial(() async {
    check?.call();
    final ceiling = TrackResolver.qualityRank(
      TrackResolver.qualityStrings[maximum]!,
    );
    final entries =
        (await _entries())
            .where(
              (entry) =>
                  (entry.$2['song'] == track.key.toString() ||
                      entry.$2['originalSong'] == track.key.toString()) &&
                  TrackResolver.qualityRank(entry.$2['quality'] as String) >
                      0 &&
                  TrackResolver.qualityRank(entry.$2['quality'] as String) <=
                      ceiling,
            )
            .toList()
          ..sort(
            (a, b) => TrackResolver.qualityRank(
              b.$2['quality'] as String,
            ).compareTo(TrackResolver.qualityRank(a.$2['quality'] as String)),
          );
    for (final (record, data) in entries) {
      check?.call();
      final file = File(p.join(record.parent.path, data['file'] as String));
      if (_deleteOnRelease.containsKey(file.path)) continue;
      late Track resourceTrack;
      try {
        resourceTrack = _downloadResourceTrack(track, data);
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
        await validate(file, track.duration);
      } on FileSystemException {
        // An inaccessible cache entry must not prevent a fresh download.
        continue;
      } on FormatException {
        // Only complete, independently verified assets can be promoted.
        continue;
      } on PlatformException {
        // Native container validation failed; try the network.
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
            if (await record.exists()) await record.delete();
            if (_leases.containsKey(file.path)) {
              _deleteOnRelease[file.path] = record;
            } else if (await file.exists()) {
              await file.delete();
            }
            changes.add(null);
          }),
        );
      } catch (_) {
        if (await temporary.exists()) await temporary.delete();
        rethrow;
      }
    }
    return null;
  });

  Track _downloadResourceTrack(Track requested, Map<String, dynamic> data) {
    final key = SongKey.parse(data['song'] as String);
    if (key == requested.key) return requested;
    final title = data['title'];
    final artists = data['artists'];
    final names = artists is List
        ? artists.whereType<String>().where((name) => name.trim().isNotEmpty)
        : const <String>[];
    // The original song may be an alias for a resource on another platform.
    // Preserve that resource's key so metadata requests use the audio's source.
    // Foreign provider payloads, album IDs and thumbnail URLs must not follow it.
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
      // Cache metadata is optional; an invalid record must remain playable.
      return null;
    }
  }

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
      // Cache only the fields that catalog lyric adapters need. In
      // particular, never persist a provider's playback URL or request
      // headers alongside an audio asset.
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

  Future<AudioCacheLease?> acquireFile(Uri uri) => _serial(() async {
    if (!uri.isScheme('file')) return null;
    final file = File.fromUri(uri);
    final root = await directory();
    if (!p.equals(file.parent.absolute.path, root.absolute.path)) return null;
    final data = await _readRecord(File(p.setExtension(file.path, '.json')));
    if (data == null ||
        data['file'] != p.basename(file.path) ||
        _deleteOnRelease.containsKey(file.path)) {
      throw const FileSystemException('本地缓存已失效或未通过完整校验');
    }
    final stat = await file.stat();
    if (stat.type != FileSystemEntityType.file || stat.size != data['length']) {
      _verified.remove(file.path);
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
      _verified.remove(file.path);
      throw const FileSystemException('本地缓存已失效或未通过完整校验');
    }
    _verified[file.path] = fingerprint;
    _leases.update(file.path, (n) => n + 1, ifAbsent: () => 1);
    return AudioCacheLease(file, () => release(file.path));
  });

  void release(String path) {
    final count = _leases[path] ?? 0;
    if (count <= 1) {
      _leases.remove(path);
    } else {
      _leases[path] = count - 1;
    }
    final pending = _deleteOnRelease[path];
    if (!_leases.containsKey(path) && pending != null) {
      unawaited(
        _serial(() async {
          if (_leases.containsKey(path)) return;
          final record = _deleteOnRelease.remove(path);
          if (record != null && await record.exists()) await record.delete();
          final file = File(path);
          if (await file.exists()) await file.delete();
          changes.add(null);
        }).catchError((Object _) {}),
      );
    } else {
      unawaited(trim().catchError((Object _) {}));
    }
  }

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

  Future<void> publish(
    CachingAudioSource source,
    File file,
    String checksum,
    int length,
    String extension,
  ) => _serial(() async {
    if (source.cancelled) return;
    final version = fingerprint('${source.resolved.url}|$checksum');
    final id = fingerprint(
      '${source.track.key}|${source.resolved.quality}|$version',
    );
    final target = File(p.join(file.parent.path, '$id.$extension'));
    // Open readers keep their descriptor across rename; new range readers
    // use the published path. No duplicate audio file is needed.
    await file.rename(target.path);
    source.file = target;
    if (source.cancelled) {
      await target.delete();
      return;
    }
    final providerPayload = _storeProviderPayload(source.track.providerPayload);
    final pending = _takePendingMetadata(
      source.track.key,
      source.originalTrack?.key,
    );
    final coverUrl =
        pending?.coverUrl ??
        source.track.coverUrl ??
        source.originalTrack?.coverUrl;
    final lyrics = pending?.lyrics;
    await _writeRecord(File(p.join(file.parent.path, '$id.json')), {
      'validator': 1,
      'song': source.track.key.toString(),
      if (source.originalTrack case final original?)
        'originalSong': original.key.toString(),
      'quality': source.resolved.quality,
      'version': version,
      'file': '$id.$extension',
      'length': length,
      'checksum': checksum,
      'status': 200,
      'coveredRanges': [
        [0, length],
      ],
      'title': source.track.title,
      'artists': source.track.artists.map((a) => a.name).toList(),
      ...?coverUrl == null ? null : {'coverUrl': coverUrl.toString()},
      ...?lyrics == null ? null : {'lyrics': lyrics},
      ...?providerPayload == null ? null : {'providerPayload': providerPayload},
      'completedAt': DateTime.now().toUtc().toIso8601String(),
      'verifiedAt': DateTime.now().toUtc().toIso8601String(),
      'accessed': DateTime.now().millisecondsSinceEpoch,
      'uses': 1,
    });
    final record = File(p.join(file.parent.path, '$id.json'));
    _indexRecord(record, await _readRecord(record) ?? const {});
    final stat = await target.stat();
    _verified[target.path] = (
      stat.size,
      stat.modified.microsecondsSinceEpoch,
      stat.changed.microsecondsSinceEpoch,
    );
    source.publishedPath = target.path;
    _leases.update(target.path, (n) => n + 1, ifAbsent: () => 1);
    lastError = null;
    changes.add(null);
    await _trim();
  });

  Future<void> _writeRecord(File record, Map<String, dynamic> data) async {
    final temp = File('${record.path}.tmp');
    await temp.writeAsString(jsonEncode(data), flush: true);
    await temp.rename(record.path);
  }

  _PendingCacheMetadata? _takePendingMetadata(
    SongKey resourceKey,
    SongKey? originalKey,
  ) {
    final resource = _pendingMetadata.remove(resourceKey.toString());
    final original = originalKey == null
        ? null
        : _pendingMetadata.remove(originalKey.toString());
    if (resource == null) return original;
    if (original == null) return resource;
    return _PendingCacheMetadata(
      coverUrl: resource.coverUrl ?? original.coverUrl,
      lyrics: resource.lyrics ?? original.lyrics,
    );
  }

  Future<int> usedBytes() async {
    var bytes = 0;
    for (final (_, data) in await _entries()) {
      bytes += data['length'] as int;
    }
    return bytes;
  }

  Future<void> trim() => _serial(_trim);
  Future<void> _trim() async {
    final entries = await _entries();
    var used = entries.fold<int>(0, (sum, e) => sum + (e.$2['length'] as int));
    final other = await otherUsedBytes?.call() ?? 0;
    if ((used + other) * 10 < maxBytes * 9) return;
    entries.sort((a, b) {
      final frequency = (a.$2['uses'] as int).compareTo(b.$2['uses'] as int);
      return frequency != 0
          ? frequency
          : (a.$2['accessed'] as int).compareTo(b.$2['accessed'] as int);
    });
    for (final (record, data) in entries) {
      if ((used + other) * 2 <= maxBytes) break;
      final file = File(p.join(record.parent.path, data['file'] as String));
      if (_leases.containsKey(file.path)) continue;
      await record.delete();
      if (await file.exists()) await file.delete();
      used -= data['length'] as int;
    }
    if ((used + other) * 2 > maxBytes && trimOtherCache != null) {
      await trimOtherCache!((maxBytes ~/ 2 - used).clamp(0, maxBytes));
    }
    changes.add(null);
  }

  Future<void> clear() => _serial(() async {
    // Cancel publication, but allow the active stream to finish playing.
    for (final writer in _writers) {
      writer.storeEnabled = false;
    }
    for (final (record, data) in await _entries()) {
      final file = File(p.join(record.parent.path, data['file'] as String));
      if (_leases.containsKey(file.path)) {
        _deleteOnRelease[file.path] = record;
        continue;
      }
      await record.delete();
      if (await file.exists()) await file.delete();
    }
    _resetRecordIndex();
    _pendingMetadata.clear();
    _metadataHints.clear();
    changes.add(null);
  });

  void disableWrites() {
    for (final writer in _writers) {
      writer.storeEnabled = false;
    }
  }

  Future<void> cleanupInterrupted() => _serial(() async {
    final root = await directory();
    if (!await root.exists()) return;
    final active = _writers.map((s) => s.file?.path).toSet();
    final known = (await _entries())
        .map((e) => p.join(root.path, e.$2['file'] as String))
        .toSet();
    await for (final file in root.list(followLinks: false)) {
      if (file is File &&
          !active.contains(file.path) &&
          !known.contains(file.path) &&
          !file.path.endsWith('.json')) {
        await file.delete();
      }
    }
  });
}

final class _PendingCacheMetadata {
  const _PendingCacheMetadata({this.coverUrl, this.lyrics});

  final Uri? coverUrl;
  final Map<String, dynamic>? lyrics;
}

Uri? _coverUrl(Object? value) {
  if (value is! String || value.trim().isEmpty) return null;
  try {
    final uri = Uri.parse(value);
    return validatePublicCatalogUri(uri, 'cache.coverUrl');
  } catch (_) {
    return null;
  }
}

bool _recordMatches(Map<String, dynamic> data, SongKey key) {
  final value = key.toString();
  return data['song'] == value || data['originalSong'] == value;
}

Map<String, dynamic> _encodeLyrics(LyricsDocument lyrics) => {
  'fetchedAt': lyrics.fetchedAt.toIso8601String(),
  'sourceCode': lyrics.sourceCode?.value,
  'lines': _encodeLyricLines(lyrics.lines),
  'translatedLines': _encodeLyricLines(lyrics.translatedLines),
  'romanizedLines': _encodeLyricLines(lyrics.romanizedLines),
};

Map<String, dynamic>? _safeEncodeLyrics(LyricsDocument lyrics) {
  final encoded = _encodeLyrics(lyrics);
  // Keep the cache record below _readRecord's 256 KiB safety limit. A very
  // large translation must never make the audio entry disappear entirely.
  return utf8.encode(jsonEncode(encoded)).length <= 200 * 1024 ? encoded : null;
}

List<Map<String, dynamic>> _encodeLyricLines(List<LyricLine> lines) => [
  for (final line in lines)
    {
      'startMs': line.start.inMilliseconds,
      if (line.end != null) 'endMs': line.end!.inMilliseconds,
      'text': line.text,
    },
];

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

class CachedDownloadTransfer {
  CachedDownloadTransfer(
    this.file,
    this.quality,
    this.resourceTrack,
    this._commit,
  );
  final File file;
  final String quality;
  final Track resourceTrack;
  String get source => resourceTrack.key.sourceCode.value;
  final Future<void> Function() _commit;

  Future<void> commit() => _commit();
}

class AudioCacheLease {
  AudioCacheLease(this.file, this._release);
  final File file;
  final void Function() _release;
  bool _released = false;
  void release() {
    if (!_released) {
      _released = true;
      _release();
    }
  }
}

Future<void> validateAndroidAudio(File file, Duration? expected) async {
  await const MethodChannel('noramusic/audio_cache')
      .invokeMethod<void>('validate', {
        'path': file.path,
        'expectedDurationMs': expected?.inMilliseconds,
        'deadline': DateTime.now().millisecondsSinceEpoch + 30000,
      })
      .timeout(const Duration(seconds: 30));
}

/// One sequential HTTP transfer feeds both the player and an on-disk spool.
/// Player byte ranges read the spool, so seeks never mix resource versions.
class CachingAudioSource extends StreamAudioSource {
  CachingAudioSource(
    this.cache,
    this.track,
    this.resolved, {
    this.originalTrack,
  });
  final AudioFileCache cache;
  final Track track;
  final ResolvedTrackUrl resolved;
  final Track? originalTrack;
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
  Future<void> get completion => _transfer ?? Future<void>.value();
  Timer? _deadline;
  final _diagnosticElapsed = Stopwatch()..start();
  bool _requestLogged = false;
  bool _headersLogged = false;
  bool _firstBytesLogged = false;

  void _diagnostic(String message, {String details = ''}) {
    cache.diagnostics?.record(
      '音频缓存',
      message,
      elapsedMs: _diagnosticElapsed.elapsedMilliseconds,
      details: details,
    );
  }

  void _notify() {
    final old = _changed;
    _changed = Completer<void>();
    if (!old.isCompleted) old.complete();
  }

  void _check() {
    if (cancelled) throw StateError('Audio transfer cancelled');
  }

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
    _transfer ??= _run();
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

  Future<void> _run() async {
    _deadline = Timer(
      const Duration(minutes: 3),
      () => _token.cancel('Audio deadline'),
    );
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
      if ((length ?? 0) > 512 * 1024 * 1024 ||
          contentType.startsWith('text/') ||
          contentType.contains('json')) {
        await audioResponse.data!.stream.listen(null).cancel();
        throw const FormatException('Not an audio response');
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
      final writer = await file!.open(mode: FileMode.write);
      _headers.complete();
      try {
        await for (final chunk in audioResponse.data!.stream) {
          _check();
          if (received + chunk.length > 512 * 1024 * 1024) {
            throw const FormatException('Audio too large');
          }
          await writer.writeFrom(chunk);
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
        await writer.close();
      }
      _check();
      if (received == 0 || (length != null && received != length)) {
        throw const FormatException('Incomplete audio transfer');
      }
      finished = true;
      _notify();
      // Unknown HTTP length alone cannot prove an entire offline asset.
      if (storeEnabled && length != null) {
        final checksum = await audioFileChecksum(file!.path);
        final reader = await file!.open();
        late String extension;
        try {
          extension = audioExtension(await reader.read(16));
        } finally {
          await reader.close();
        }
        await Future.any<void>([
          cache.validate(file!, track.duration),
          _token.whenCancel.then<void>(
            (_) => throw StateError('Audio validation cancelled'),
          ),
        ]);
        _check();
        if (storeEnabled) {
          await cache.publish(this, file!, checksum, received, extension);
        }
      }
    } catch (error) {
      if (!finished) failure = error;
      if (!cancelled) {
        cache.lastError = '音频缓存失败，可重新播放重试';
        cache.changes.add(null);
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
  Future<void> close() => _closing ??= _close();
  Future<void> _close() async {
    cancelled = true;
    _token.cancel();
    _notify();
    await _transfer;
    final published = publishedPath;
    if (published != null) {
      publishedPath = null;
      cache.release(published);
    } else if (file != null && await file!.exists()) {
      await file!.delete();
    }
    cache._writers.remove(this);
  }
}
