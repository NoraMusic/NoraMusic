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
import 'package:path/path.dart' as p;

/// 库持久化层的全局 provider。
final libraryPersistenceProvider = Provider<LibraryPersistence>((ref) {
  // 生产环境启动时会用已加载数据的 Drift 存储覆盖这个内存实现。
  final persistence = LibraryPersistence();
  ref.onDispose(persistence.dispose);
  return persistence;
});

/// 本地库文档存储：内存文档 + 可选 CloudStore（Drift）后端，写操作串行化。
class LibraryPersistence {
  /// [store] 为空时为纯内存实现，便于测试与降级运行。
  LibraryPersistence([this.store, this.downloadRoot]);

  final CloudStore? store;
  final String? downloadRoot;
  static const bucket = 'local-library';
  static const id = 'state';
  final _documents = <String, Map<String, dynamic>>{};
  final error = ValueNotifier<String?>(null);
  final changes = StreamController<LibraryChange>.broadcast(sync: true);
  // 所有写操作排入同一条 Future 链，保证落盘顺序与调用顺序一致。
  Future<void> _writes = Future.value();
  bool _disposed = false;

  /// 从存储加载全部文档，并在允许变更之前先做结构校验。
  ///
  /// 提前解析主文档与播放器库（含曲目还原），一旦数据损坏就在
  /// 任何写入发生前失败，避免把损坏状态放大成不可恢复的覆盖写。
  Future<void> initialize({VoidCallback? onValidate}) async {
    if (store == null) return;
    final rows = await store!
        .listDocumentValues(bucket)
        .timeout(const Duration(seconds: 10));
    onValidate?.call();
    final documents = <String, Map<String, dynamic>>{};
    for (final raw in rows) {
      final row = jsonDecode(raw) as Map<String, dynamic>;
      final key = row['key'] as String;
      final value = Map<String, dynamic>.from(row['value'] as Map);
      documents[key] = key == id
          ? _downloadPaths(value, fromDisk: true)
          : value;
    }
    // 在允许任何变更前先验证可能被损坏的文档。
    LibraryDocument.fromJson(documents[id] ?? {});
    final player = documents['player-library'];
    if (player != null) {
      for (final key in ['favorites', 'artists', 'collections', 'playlists']) {
        (player[key] as List? ?? []).cast<String>().toList();
      }
      _tracks(player['tracks']);
      _tracks(player['recent']);
    }
    _documents.addAll(documents);
  }

  /// 读取文档的深拷贝：通过 JSON 往返隔离调用方，防止外部改动污染内存状态。
  Map<String, dynamic>? read(String key) => _documents[key] == null
      ? null
      : Map<String, dynamic>.from(
          jsonDecode(jsonEncode(_documents[key])) as Map,
        );

  /// 读取收藏歌单与下载任务的聚合主文档。
  LibraryDocument load() => LibraryDocument.fromJson(read(id) ?? {});

  /// 乐观写入：先更新内存再异步落盘，调用方不必等待磁盘确认。
  Future<void> write(String key, Map<String, dynamic> value) =>
      _write(key, value, optimistic: true);

  /// 确认式写入：仅当落盘成功后才更新内存，用于不能丢的关键数据。
  Future<void> writeConfirmed(String key, Map<String, dynamic> value, {
    VoidCallback? check,
    bool fromSync = false,
  }) => _write(key, value, optimistic: false, check: check, fromSync: fromSync);

  /// 将关联文档一次性提交，失败时内存保持不变。
  /// 校验守卫在事务内部执行，因此连接变更会导致整体回滚。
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
              'value': entry.key == id ? _downloadPaths(entry.value) : entry.value,
            });
          }
          check();
        });
      }
      for (final entry in snapshot.entries) {
        final previous = read(entry.key);
        _documents[entry.key] = entry.value;
        if (!_disposed) changes.add(LibraryChange(entry.key, previous, entry.value));
      }
    });
    _writes = operation.catchError((Object _) {});
    // 不能给一个仍可能提交的事务设超时——调用方回滚新主题文件后，
    // 该事务的结果依然是有效落盘。
    return operation.catchError((Object error) {
      if (!_disposed) this.error.value = '本地保存失败，请重试；退出应用可能丢失未保存的修改';
      throw error;
    });
  }

  // 实际写入：排队到 _writes 链尾，统一处理快照隔离、超时与错误广播。
  Future<void> _write(
    String key,
    Map<String, dynamic> value, {
    required bool optimistic,
    VoidCallback? check,
    bool fromSync = false,
  }) {
    if (_disposed) return Future.error(StateError('Library store closed'));
    final snapshot = Map<String, dynamic>.from(
      jsonDecode(jsonEncode(value)) as Map,
    );
    final previous = read(key);
    if (optimistic || store == null) {
      check?.call();
      _documents[key] = snapshot;
      if (!fromSync) changes.add(LibraryChange(key, previous, snapshot));
    }
    if (store == null) return Future.value();
    final operation = _writes.then((_) async {
      check?.call();
      if (store != null) {
        await store!.transaction(() async {
          await store!.put(bucket, key, {
            'key': key,
            'value': key == id ? _downloadPaths(snapshot) : snapshot,
          });
          check?.call();
        });
      }
      if (!optimistic) {
        check?.call();
        _documents[key] = snapshot;
        if (!fromSync && !_disposed) changes.add(LibraryChange(key, previous, snapshot));
      }
    });
    // 即使调用方超时放弃，SQLite 实际操作仍保持串行执行。
    _writes = operation.catchError((Object _) {});
    return operation.timeout(const Duration(seconds: 10)).catchError((
      Object e,
    ) {
      if (!_disposed) error.value = '本地保存失败，请重试；退出应用可能丢失未保存的修改';
      throw e;
    });
  }

  // iOS 可在应用更新时更换沙盒根目录。磁盘只保存相对文件名，运行时使用绝对路径。
  Map<String, dynamic> _downloadPaths(Map<String, dynamic> document, {bool fromDisk = false}) {
    final root = downloadRoot;
    final downloads = document['downloads'];
    if (root == null || downloads is! List) return document;
    return {
      ...document,
      'downloads': downloads.map((item) {
        if (item is! Map || item['path'] is! String) return item;
        final path = item['path'] as String;
        if (fromDisk) {
          if (p.isAbsolute(path)) return item;
          final safe = path.isNotEmpty && path != '.' && path != '..' && p.basename(path) == path;
          return {...item, 'path': safe ? p.join(root, path) : null};
        }
        return p.dirname(path) == root ? {...item, 'path': p.basename(path)} : item;
      }).toList(),
    };
  }

  /// 异步保存主文档（歌单+下载），错误已通过 error 广播，此处吞掉异常。
  void save(LibraryDocument document) {
    unawaited(write(id, document.toJson()).catchError((Object _) {}));
  }

  /// 异步保存播放器库快照（收藏、艺人、最近播放等）。
  void savePlayer(Map<String, dynamic> value) {
    unawaited(write('player-library', value).catchError((Object _) {}));
  }

  /// 等待当前所有排队写完成，用于退出或断网前的收尾。
  Future<void> flush() => _writes;

  /// 保存失败后重试：把内存中的全部文档重新排队写盘。
  Future<void> retry() async {
    // 重试作为一个同步批次整体入队，保证后续编辑仍排在更后面。
    await Future.wait([
      for (final entry in Map.of(_documents).entries)
        write(entry.key, entry.value),
    ]);
    if (!_disposed) error.value = null;
  }

  /// 释放存储：标记关闭、拒绝新写入，并排队关闭底层 store。
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    unawaited(changes.close());
    error.dispose();
    unawaited(
      _writes.then((_) async => store?.close()).catchError((Object _) {}),
    );
  }
}

class LibraryChange {
  const LibraryChange(this.key, this.previous, this.value);
  final String key;
  final Map<String, dynamic>? previous;
  final Map<String, dynamic> value;
}

/// 本地库主文档：用户歌单列表与下载任务列表。
class LibraryDocument {
  /// 构造主文档；两个列表缺省为空。
  const LibraryDocument({
    this.playlists = const [],
    this.downloads = const [],
    this.playlistOrderUpdatedAtMs,
  });

  final List<StoredPlaylist> playlists;
  final List<StoredDownload> downloads;
  final int? playlistOrderUpdatedAtMs;

  /// 从 JSON 还原主文档；版本不为 1 视为不兼容数据并抛出格式错误。
  factory LibraryDocument.fromJson(Map<String, dynamic> json) {
    if (json['version'] != null && json['version'] != 1) {
      throw const FormatException('Unsupported library version');
    }
    final rawPlaylists = json['playlists'];
    final rawDownloads = json['downloads'];
    final rawOrderUpdatedAt = json['playlistOrderUpdatedAtMs'];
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
      playlistOrderUpdatedAtMs: rawOrderUpdatedAt is int && rawOrderUpdatedAt > 0
          ? rawOrderUpdatedAt
          : null,
    );
  }

  /// 序列化主文档，携带版本号供后续迁移判断。
  Map<String, dynamic> toJson() => {
    'version': 1,
    'playlists': playlists.map((item) => item.toJson()).toList(),
    'downloads': downloads.map((item) => item.toJson()).toList(),
    if (playlistOrderUpdatedAtMs != null)
      'playlistOrderUpdatedAtMs': playlistOrderUpdatedAtMs,
  };
}

/// 歌单来源：本地创建、平台收藏、外部导入，或旧版按平台前缀推断的遗留数据。
enum PlaylistOrigin { local, collected, imported, jsonImported, legacyPlatform }

/// 还原歌单来源集合；旧数据没有 origins 字段时按 ID 前缀推断遗留平台歌单。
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

/// 从遗留收藏歌单 ID（`catalog-playlist:<平台>:<ID>`）反推平台代码；非遗留格式返回 null。
String? legacyPlaylistPlatform(String id) {
  if (!id.startsWith('catalog-playlist:')) return null;
  final parts = id.split(':');
  return parts.length > 2 && parts[1].isNotEmpty ? parts[1] : null;
}

/// 持久化的一条用户歌单：ID、标题、曲目快照、来源集合与可选平台/封面。
class StoredPlaylist {
  /// 构造歌单记录；来源默认为本地创建。
  const StoredPlaylist({
    required this.id,
    required this.title,
    required this.tracks,
    this.coverUrl,
    this.origins = const {PlaylistOrigin.local},
    this.platform,
    this.createdAtMs,
  });
  final String id;
  final String title;
  final List<Track> tracks;
  final Uri? coverUrl;
  final Set<PlaylistOrigin> origins;
  final String? platform;
  final int? createdAtMs;

  /// 从 JSON 还原歌单；遗留汽水数据（platform 缺失但 ID 前缀为 qs）会补上导入来源标记。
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
    createdAtMs: json['createdAtMs'] is int && (json['createdAtMs'] as int) > 0
        ? json['createdAtMs'] as int
        : null,
  );

  /// 序列化为 JSON；曲目走库内快照格式，不持久化平台凭据。
  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'origins': origins.map((origin) => origin.name).toList(),
    if (platform != null) 'platform': platform,
    if (coverUrl != null) 'coverUrl': coverUrl.toString(),
    if (createdAtMs != null) 'createdAtMs': createdAtMs,
    'tracks': tracks.map(storeLibraryTrack).toList(),
  };
}

/// 持久化的一条下载任务：状态机、文件路径、下载规则与元数据阶段结果。
class StoredDownload {
  /// 构造下载任务记录；元数据阶段默认 idle。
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

  /// 从 JSON 还原下载任务；状态不在合法集合内视为损坏数据并抛错。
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

  // 前向兼容：旧版本存下的未知清晰度名称直接丢弃，避免 values.byName 崩溃。
  static String? _qualityName(Object? value) {
    if (value is! String) return null;
    return AudioQuality.values.any((q) => q.name == value) ? value : null;
  }

  /// 序列化为 JSON；可空字段仅在有值时写入，保持存储精简。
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

/// 把 JSON 列表还原为曲目列表；缺失时返回空列表。
List<Track> _tracks(Object? value) => value != null
    ? (value as List)
          .cast<Map>()
          .map((item) => restoreLibraryTrack(Map<String, dynamic>.from(item)))
          .toList()
    : const [];

/// 把曲目序列化为库内共享快照格式，附加清晰度提示、导入来源与平台原始载荷。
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

/// 从库内快照 JSON 还原曲目。
///
/// 时间戳按还原时刻重建（本地副本不保留原始修改时间）；平台载荷存在时直接复用，
/// 否则对旧版酷狗快照按数字 RID 构造部分载荷，供后续重新匹配资源。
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
    // 遗留酷狗快照保留了平台数字 music RID。按映射器的部分载荷契约构造，
    // 绝不臆造清晰度或专辑 ID。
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
