import 'package:noramusic/domain/models/shared_track_snapshot.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/features/library/application/library_persistence.dart';
import 'package:noramusic/features/player/domain/playback_queue_item.dart';

/// 播放模式的稳定名称同时用于本机恢复与设备备份。
enum PlaybackMode { sequence, listLoop, shuffle, singleLoop }

/// 一台设备的个人播放记录；不包含播放地址、引擎状态或一起听会话。
class PlaybackSession {
  PlaybackSession({
    required List<PlaybackQueueItem> queue,
    required this.currentId,
    required this.mode,
    required this.updatedAt,
  }) : queue = List.unmodifiable(queue);

  final List<PlaybackQueueItem> queue;
  final String? currentId;
  final PlaybackMode mode;
  final DateTime updatedAt;

  PlaybackQueueItem? get current =>
      queue.where((item) => item.id == currentId).firstOrNull;

  Map<String, Track> get catalogTracks => {
    for (final item in queue) item.id: ?item.catalogTrack,
  };

  Map<String, dynamic> toJson() => {
    'schemaVersion': 1,
    'queue': [
      for (final item in queue)
        {
          'track': storeLibraryTrack(item.catalogTrack ?? item.track),
          'catalog': item.catalogTrack != null,
        },
    ],
    'currentId': currentId,
    'mode': mode.name,
    'updatedAt': updatedAt.toUtc().toIso8601String(),
  };

  factory PlaybackSession.fromJson(Map<String, dynamic> json) {
    if (json['schemaVersion'] != 1) {
      throw const FormatException('Unsupported playback session');
    }
    final queue = <PlaybackQueueItem>[];
    final ids = <String>{};
    for (final value in json['queue'] as List) {
      final row = Map<String, dynamic>.from(value as Map);
      final track = restoreLibraryTrack(
        Map<String, dynamic>.from(row['track'] as Map),
      );
      if (!ids.add(track.key.toString())) {
        throw const FormatException('Duplicate playback queue item');
      }
      queue.add(
        PlaybackQueueItem(
          track: track,
          catalogTrack: row['catalog'] == true ? track : null,
        ),
      );
    }
    final currentId = json['currentId'] as String?;
    return PlaybackSession(
      queue: queue,
      currentId: ids.contains(currentId) ? currentId : null,
      mode: PlaybackMode.values.byName(json['mode'] as String),
      updatedAt: DateTime.parse(json['updatedAt'] as String).toUtc(),
    );
  }

  /// 云端只保存公开曲目快照；本地文件与平台私有载荷始终留在设备上。
  Map<String, dynamic> toCloudJson(String deviceId) {
    final publicQueue = queue
        .where(
          (item) =>
              !{'local', 'demo'}.contains(item.track.key.sourceCode.value),
        )
        .toList();
    return {
      'schemaVersion': 1,
      'deviceId': deviceId,
      'queue': [
        for (final item in publicQueue)
          SharedTrackSnapshot.fromTrack(item.catalogTrack ?? item.track)
              .toJson(),
      ],
      'currentId': publicQueue.any((item) => item.id == currentId)
          ? currentId
          : null,
      'mode': mode.name,
      'updatedAt': updatedAt.toUtc().toIso8601String(),
    };
  }

  factory PlaybackSession.fromCloudJson(
    Map<String, dynamic> json, {
    required String deviceId,
  }) {
    if (json['schemaVersion'] != 1 || json['deviceId'] != deviceId) {
      throw const FormatException('Playback backup belongs to another device');
    }
    final rows = <Map<String, dynamic>>[];
    for (final value in json['queue'] as List) {
      final row = Map<String, dynamic>.from(value as Map);
      final snapshot = SharedTrackSnapshot.fromJson(row);
      if ({'local', 'demo'}.contains(snapshot.key.sourceCode.value)) {
        throw const FormatException('Private playback backup');
      }
      rows.add({'track': row, 'catalog': true});
    }
    return PlaybackSession.fromJson({...json, 'queue': rows});
  }
}
