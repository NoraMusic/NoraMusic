import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/data/cloud/cloud_store.dart';
import 'package:noramusic/domain/models/shared_track_snapshot.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/domain/models/provider_payload.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/features/library/application/download_rules.dart';

final libraryPersistenceProvider = Provider<LibraryPersistence>((ref) {
  // The production bootstrap overrides this with the hydrated Drift store.
  final persistence = LibraryPersistence();
  ref.onDispose(persistence.dispose);
  return persistence;
});

class LibraryPersistence {
  LibraryPersistence([this.store]);

  final CloudStore? store;
  static const bucket = 'local-library';
  static const id = 'state';
  final _documents = <String, Map<String, dynamic>>{};
  final error = ValueNotifier<String?>(null);
  Future<void> _writes = Future.value();
  bool _disposed = false;

  Future<void> initialize() async {
    if (store == null) return;
    final rows = await store!.list(bucket).timeout(const Duration(seconds: 10));
    for (final row in rows) {
      _documents[row['key'] as String] = Map<String, dynamic>.from(
        row['value'] as Map,
      );
    }
    // Validate before allowing any mutation of a potentially corrupt document.
    LibraryDocument.fromJson(read(id) ?? {});
    final player = read('player-library');
    if (player != null) {
      for (final key in ['favorites', 'artists', 'collections', 'playlists']) {
        (player[key] as List? ?? []).cast<String>().toList();
      }
      _tracks(player['tracks']);
      _tracks(player['recent']);
    }
  }

  Map<String, dynamic>? read(String key) => _documents[key] == null
      ? null
      : Map<String, dynamic>.from(
          jsonDecode(jsonEncode(_documents[key])) as Map,
        );

  LibraryDocument load() => LibraryDocument.fromJson(read(id) ?? {});

  Future<void> write(String key, Map<String, dynamic> value) =>
      _write(key, value, optimistic: true);

  Future<void> writeConfirmed(String key, Map<String, dynamic> value) =>
      _write(key, value, optimistic: false);

  /// Commit related documents together, keeping memory unchanged on failure.
  /// The guard runs inside the transaction so a changed connection rolls back.
  Future<void> writeConfirmedBatch(
    Map<String, Map<String, dynamic>> documents, {
    required VoidCallback check,
  }) {
    if (_disposed) return Future.error(StateError('Library store closed'));
    final snapshot = Map<String, Map<String, dynamic>>.from(
      (jsonDecode(jsonEncode(documents)) as Map).map(
        (key, value) =>
            MapEntry(key as String, Map<String, dynamic>.from(value as Map)),
      ),
    );
    final operation = _writes.then((_) async {
      check();
      if (store != null) {
        await store!.transaction(() async {
          for (final entry in snapshot.entries) {
            await store!.put(bucket, entry.key, {
              'key': entry.key,
              'value': entry.value,
            });
          }
          check();
        });
      }
      _documents.addAll(snapshot);
    });
    _writes = operation.catchError((Object _) {});
    // Do not time out a transaction which could still commit after the caller
    // rolls back its new theme files.
    return operation.catchError((Object error) {
      if (!_disposed) this.error.value = '本地保存失败，请重试；退出应用可能丢失未保存的修改';
      throw error;
    });
  }

  Future<void> _write(
    String key,
    Map<String, dynamic> value, {
    required bool optimistic,
  }) {
    if (_disposed) return Future.error(StateError('Library store closed'));
    final snapshot = Map<String, dynamic>.from(
      jsonDecode(jsonEncode(value)) as Map,
    );
    if (optimistic || store == null) _documents[key] = snapshot;
    if (store == null) return Future.value();
    final operation = _writes.then((_) async {
      if (store != null) {
        await store!.put(bucket, key, {'key': key, 'value': snapshot});
      }
      if (!optimistic) _documents[key] = snapshot;
    });
    // Keep the actual SQLite operations serialized even if a caller times out.
    _writes = operation.catchError((Object _) {});
    return operation.timeout(const Duration(seconds: 10)).catchError((
      Object e,
    ) {
      if (!_disposed) error.value = '本地保存失败，请重试；退出应用可能丢失未保存的修改';
      throw e;
    });
  }

  void save(LibraryDocument document) {
    unawaited(write(id, document.toJson()).catchError((Object _) {}));
  }

  void savePlayer(Map<String, dynamic> value) {
    unawaited(write('player-library', value).catchError((Object _) {}));
  }

  Future<void> flush() => _writes;

  Future<void> retry() async {
    // Queue the retry as one synchronous batch; later edits must stay later.
    await Future.wait([
      for (final entry in Map.of(_documents).entries)
        write(entry.key, entry.value),
    ]);
    if (!_disposed) error.value = null;
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    error.dispose();
    unawaited(
      _writes.then((_) async => store?.close()).catchError((Object _) {}),
    );
  }
}

class LibraryDocument {
  const LibraryDocument({this.playlists = const [], this.downloads = const []});

  final List<StoredPlaylist> playlists;
  final List<StoredDownload> downloads;

  factory LibraryDocument.fromJson(Map<String, dynamic> json) {
    if (json['version'] != null && json['version'] != 1) {
      throw const FormatException('Unsupported library version');
    }
    final rawPlaylists = json['playlists'];
    final rawDownloads = json['downloads'];
    return LibraryDocument(
      playlists: rawPlaylists != null
          ? (rawPlaylists as List)
                .cast<Map>()
                .map(
                  (item) =>
                      StoredPlaylist.fromJson(Map<String, dynamic>.from(item)),
                )
                .toList()
          : const [],
      downloads: rawDownloads != null
          ? (rawDownloads as List)
                .cast<Map>()
                .map(
                  (item) =>
                      StoredDownload.fromJson(Map<String, dynamic>.from(item)),
                )
                .toList()
          : const [],
    );
  }

  Map<String, dynamic> toJson() => {
    'version': 1,
    'playlists': playlists.map((item) => item.toJson()).toList(),
    'downloads': downloads.map((item) => item.toJson()).toList(),
  };
}

enum PlaylistOrigin { local, collected, imported, legacyPlatform }

Set<PlaylistOrigin> restorePlaylistOrigins(Map<String, dynamic> json) {
  if (json['origins'] case final List values) {
    final origins = values
        .map((value) => PlaylistOrigin.values.byName(value as String))
        .toSet();
    if (origins.isNotEmpty) return Set.unmodifiable(origins);
  }
  return (json['id'] as String).startsWith('catalog-playlist:')
      ? {PlaylistOrigin.legacyPlatform}
      : {PlaylistOrigin.local};
}

String? legacyPlaylistPlatform(String id) {
  if (!id.startsWith('catalog-playlist:')) return null;
  final parts = id.split(':');
  return parts.length > 2 && parts[1].isNotEmpty ? parts[1] : null;
}

class StoredPlaylist {
  const StoredPlaylist({
    required this.id,
    required this.title,
    required this.tracks,
    this.coverUrl,
    this.origins = const {PlaylistOrigin.local},
    this.platform,
  });
  final String id;
  final String title;
  final List<Track> tracks;
  final Uri? coverUrl;
  final Set<PlaylistOrigin> origins;
  final String? platform;

  factory StoredPlaylist.fromJson(Map<String, dynamic> json) => StoredPlaylist(
    id: json['id'] as String,
    title: json['title'] as String,
    tracks: _tracks(json['tracks'])
        .map(
          (track) =>
              (json['platform'] ??
                      legacyPlaylistPlatform(json['id'] as String)) ==
                  'qs'
              ? track.withImportSource(SourceCode('qs'))
              : track,
        )
        .toList(),
    origins: restorePlaylistOrigins(json),
    platform:
        json['platform'] as String? ??
        legacyPlaylistPlatform(json['id'] as String),
    coverUrl: json['coverUrl'] == null
        ? null
        : Uri.parse(json['coverUrl'] as String),
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'origins': origins.map((origin) => origin.name).toList(),
    if (platform != null) 'platform': platform,
    if (coverUrl != null) 'coverUrl': coverUrl.toString(),
    'tracks': tracks.map(storeLibraryTrack).toList(),
  };
}

class StoredDownload {
  const StoredDownload({
    required this.id,
    required this.track,
    required this.status,
    required this.message,
    this.path,
    this.rules = const DownloadRules(),
    this.createdAt,
    this.quality,
    this.resourceTrack,
    this.resolvedQuality,
    this.metadataStatus = 'idle',
    this.metadataMessage = '',
  });
  final String id;
  final Track track;
  final String status;
  final String message;
  final String? path;
  final DownloadRules rules;
  final DateTime? createdAt;
  final String? quality;
  final Track? resourceTrack;
  final String? resolvedQuality;
  final String metadataStatus;
  final String metadataMessage;

  factory StoredDownload.fromJson(Map<String, dynamic> json) {
    if (!{
      'queued',
      'resolving',
      'downloading',
      'completed',
      'failed',
      'cancelled',
    }.contains(json['status'])) {
      throw const FormatException('Invalid download status');
    }
    return StoredDownload(
      id: json['id'] as String,
      track: restoreLibraryTrack(
        Map<String, dynamic>.from(json['track'] as Map),
      ),
      status: json['status'] as String,
      message: json['message'] as String,
      path: json['path'] as String?,
      rules: json['rules'] == null
          ? const DownloadRules()
          : DownloadRules.fromJson(
              Map<String, dynamic>.from(json['rules'] as Map),
            ),
      createdAt: json['createdAt'] == null
          ? null
          : DateTime.parse(json['createdAt'] as String),
      quality: _qualityName(json['quality']),
      resourceTrack: json['resourceTrack'] == null
          ? null
          : restoreLibraryTrack(
              Map<String, dynamic>.from(json['resourceTrack'] as Map),
            ),
      resolvedQuality: json['resolvedQuality'] as String?,
      metadataStatus: json['metadataStatus'] as String? ?? 'idle',
      metadataMessage: json['metadataMessage'] as String? ?? '',
    );
  }

  static String? _qualityName(Object? value) {
    if (value is! String) return null;
    return AudioQuality.values.any((q) => q.name == value) ? value : null;
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'track': storeLibraryTrack(track),
    'status': status,
    'message': message,
    if (path != null) 'path': path,
    'rules': rules.toJson(),
    if (createdAt != null) 'createdAt': createdAt!.toIso8601String(),
    if (quality != null) 'quality': quality,
    if (resourceTrack != null)
      'resourceTrack': storeLibraryTrack(resourceTrack!),
    if (resolvedQuality != null) 'resolvedQuality': resolvedQuality,
    'metadataStatus': metadataStatus,
    'metadataMessage': metadataMessage,
  };
}

List<Track> _tracks(Object? value) => value != null
    ? (value as List)
          .cast<Map>()
          .map((item) => restoreLibraryTrack(Map<String, dynamic>.from(item)))
          .toList()
    : const [];

Map<String, dynamic> storeLibraryTrack(Track track) => {
  ...SharedTrackSnapshot.fromTrack(track).toJson(),
  'qualityHints': track.qualityHints.map((quality) => quality.name).toList(),
  if (track.importSource != null) 'importSource': track.importSource!.value,
  if (track.providerPayload case final payload?)
    'providerPayload': {
      'fetchedAt': payload.fetchedAt.toIso8601String(),
      'completeness': payload.completeness.name,
      'musicInfo': payload.musicInfo,
    },
};

Track restoreLibraryTrack(Map<String, dynamic> json) {
  final publicFields = Map<String, dynamic>.from(json)
    ..remove('providerPayload')
    ..remove('importSource')
    ..remove('qualityHints');
  final snapshot = SharedTrackSnapshot.fromJson(publicFields);
  final now = DateTime.now().toUtc();
  ProviderPayload? payload;
  if (json['providerPayload'] case final Map raw) {
    payload = ProviderPayload(
      key: snapshot.key,
      fetchedAt: DateTime.parse(raw['fetchedAt'] as String).toUtc(),
      completeness: PayloadCompleteness.values.byName(
        raw['completeness'] as String,
      ),
      musicInfo: Map<String, dynamic>.from(raw['musicInfo'] as Map),
    );
  } else if (snapshot.key.sourceCode == SourceCode.kw &&
      RegExp(r'^\d+$').hasMatch(snapshot.key.remoteSongId)) {
    // Legacy Kuwo snapshots retain the platform's numeric music RID. Use the
    // mapper's partial payload contract; never invent quality or album IDs.
    payload = ProviderPayload(
      key: snapshot.key,
      fetchedAt: now,
      completeness: PayloadCompleteness.partial,
      musicInfo: {
        'source': 'kw',
        'songmid': snapshot.key.remoteSongId,
        'name': snapshot.title,
        'singer': snapshot.artistNames.join('&'),
        'meta': {
          'songId': snapshot.key.remoteSongId,
          'albumName': snapshot.albumTitle ?? '',
          'albumId': '',
          'qualitys': <Object>[],
          '_qualitys': <String, dynamic>{},
        },
      },
    );
  }
  return Track(
    key: snapshot.key,
    title: snapshot.title,
    artists: snapshot.artistNames
        .map(
          (name) => ArtistRef(name: name, sourceCode: snapshot.key.sourceCode),
        )
        .toList(),
    album: snapshot.albumTitle == null
        ? null
        : AlbumRef(
            title: snapshot.albumTitle!,
            sourceCode: snapshot.key.sourceCode,
          ),
    duration: snapshot.durationMs == null
        ? null
        : Duration(milliseconds: snapshot.durationMs!),
    coverUrl: snapshot.coverUrl,
    sourceLabel: snapshot.key.sourceCode.value,
    providerPayload: payload,
    importSource: json['importSource'] == null
        ? null
        : SourceCode(json['importSource'] as String),
    qualityHints: [
      for (final value in json['qualityHints'] as List? ?? [])
        AudioQuality.values.byName(value as String),
    ],
    createdAt: now,
    updatedAt: now,
  );
}
