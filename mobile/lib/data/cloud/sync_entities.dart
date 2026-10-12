import 'dart:convert';

import 'package:noramusic/core/services/service_support.dart';
import 'package:noramusic/domain/models/shared_track_snapshot.dart';

/// 以实体为单位同步，独立设备的新增内容互不覆盖；删除使用同一实体 ID。
class SyncEntity {
  const SyncEntity(this.type, this.id, this.payload);
  final String type;
  final String id;
  final Map<String, dynamic> payload;
  String get key => '$type/$id';
  Map<String, dynamic> toJson() => {
    'entityType': type,
    'entityId': id,
    'payload': payload,
  };
}

/// 只投影公开元数据，本地曲目、平台载荷、下载文件和房间口令留在设备上。
Map<String, dynamic>? syncTrack(Map<String, dynamic> raw) {
  final key = raw['key'];
  if (key is! String || key.startsWith('local:') || key.startsWith('demo:')) {
    return null;
  }
  final snapshot = <String, dynamic>{
    for (final name in const [
      'schemaVersion', 'key', 'title', 'artistNames', 'albumTitle',
      'durationMs', 'coverUrl',
    ])
      if (raw.containsKey(name)) name: raw[name],
  };
  SharedTrackSnapshot.fromJson(snapshot);
  return {
    ...snapshot,
    if (raw['importSource'] is String) 'importSource': raw['importSource'],
    if (raw['qualityHints'] is List) 'qualityHints': raw['qualityHints'],
  };
}

Map<String, SyncEntity> projectSyncEntities(
  String document,
  Map<String, dynamic> value, {
  String? deviceId,
}) {
  final out = <String, SyncEntity>{};
  void add(String type, String id, Map<String, dynamic> payload) {
    final entity = SyncEntity(type, id, payload);
    out[entity.key] = entity;
  }
  List<Map<String, dynamic>> objects(Object? value) =>
      (value as List? ?? const []).map((v) => Map<String, dynamic>.from(v as Map)).toList();
  if (document == 'player-library') {
    final tracks = {
      for (final raw in objects(value['tracks'])) raw['key']: raw,
    };
    for (final id in value['favorites'] as List? ?? const []) {
      final raw = tracks[id];
      if (raw == null) continue;
      final track = syncTrack(raw);
      if (track != null) add('favorite', id as String, {'track': track});
    }
    for (final field in const ['artists', 'collections', 'playlists']) {
      for (final name in value[field] as List? ?? const []) {
        add('player.$field', stableId(name as String), {'value': name});
      }
    }
    final times = value['recentPlayedAt'] as Map? ?? const {};
    var index = 0;
    for (final raw in objects(value['recent'])) {
      final track = syncTrack(raw);
      if (track != null) {
        add('recent', track['key'] as String, {
          'track': track,
          // 遗留记录只保留原有顺序，不伪造当前时间影响其它设备的新播放。
          'playedAt': times[track['key']] ??
              DateTime.fromMillisecondsSinceEpoch(1000 - index, isUtc: true).toIso8601String(),
        });
      }
      index++;
    }
  } else if (document == 'state') {
    for (final raw in objects(value['playlists'])) {
      add('library-playlist', raw['id'] as String, {
        'id': raw['id'],
        'title': raw['title'],
        'origins': raw['origins'],
        if (raw['platform'] != null) 'platform': raw['platform'],
        if (raw['coverUrl'] != null &&
            const ['http', 'https'].contains(Uri.parse(raw['coverUrl'] as String).scheme))
          'coverUrl': raw['coverUrl'],
        'tracks': [
          for (final track in objects(raw['tracks']))
            ?syncTrack(track),
        ],
      });
    }
  } else if (document == 'together-recents') {
    for (final raw in objects(value['refs'])) {
      add('room-recent', raw['roomId'] as String, {
        'roomId': raw['roomId'],
        'name': raw['name'],
        'lastSeenAt': raw['lastSeenAt'],
      });
    }
  } else if (document == 'listening-history') {
    for (final raw in objects(value['entries'])) {
      final track = syncTrack(Map<String, dynamic>.from(raw['track'] as Map));
      final day = raw['day'];
      final key = track?['key'];
      if (track == null || day is! String || key is! String) continue;
      if (deviceId == null || deviceId.isEmpty) {
        throw const FormatException('Listening sync requires a device ID');
      }
      final owner = deviceId;
      final id = stableId('$owner:$day/$key');
      add('listening', id, {
        'deviceId': owner,
        'track': track,
        'day': day,
        'milliseconds': raw['milliseconds'],
        'plays': raw['plays'],
        'lastPlayed': raw['lastPlayed'],
      });
    }
  }
  return out;
}

bool sameSyncPayload(Map<String, dynamic>? a, Map<String, dynamic>? b) =>
    jsonEncode(a) == jsonEncode(b);

/// 将账号镜像投影回当前设备的库格式；本机文件曲目与平台解析信息保留。
Map<String, dynamic> syncedPlayerDocument(
  Iterable<SyncEntity> entities,
  Map<String, dynamic> local,
) {
  final favorites = <String, Map<String, dynamic>>{};
  final recents = <SyncEntity>[];
  final fields = <String, List<String>>{
    'artists': [], 'collections': [], 'playlists': [],
  };
  final localTracks = {
    for (final raw in local['tracks'] as List? ?? const [])
      (raw as Map)['key']: Map<String, dynamic>.from(raw),
    for (final raw in local['recent'] as List? ?? const [])
      (raw as Map)['key']: Map<String, dynamic>.from(raw),
  };
  final deleted = <String>{
    for (final entity in entities)
      if (entity.payload['deleted'] == true) entity.id,
  };
  Map<String, dynamic> restore(Map<String, dynamic> raw) => {
    ...?localTracks[raw['key']], ...raw,
  };
  for (final entity in entities) {
    if (entity.payload['deleted'] == true) continue;
    if (entity.type == 'favorite') {
      favorites[entity.id] = restore(Map<String, dynamic>.from(entity.payload['track'] as Map));
    } else if (entity.type == 'recent') {
      recents.add(entity);
    } else if (entity.type.startsWith('player.')) {
      fields[entity.type.substring(7)]?.add(entity.payload['value'] as String);
    }
  }
  for (final id in local['favorites'] as List? ?? const []) {
    if ((id as String).startsWith('local:') &&
        !deleted.contains(id) &&
        localTracks[id] != null) {
      favorites[id] = localTracks[id]!;
    }
  }
  recents.sort((a, b) => DateTime.parse(b.payload['playedAt'] as String)
      .compareTo(DateTime.parse(a.payload['playedAt'] as String)));
  return {
    ...local,
    'favorites': favorites.keys.toList(),
    'tracks': favorites.values.toList(),
    ...fields,
    'recent': recents.take(200).map((e) => restore(Map<String, dynamic>.from(e.payload['track'] as Map))).toList(),
    'recentPlayedAt': {
      for (final e in recents.take(200)) e.id: e.payload['playedAt'],
    },
  };
}
