import 'package:json_annotation/json_annotation.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';

part 'shared_track_snapshot.g.dart';

/// 分享用曲目快照：跨设备/用户传输的精简曲目元数据，只含公开可分享字段并做
/// JSON schema 校验，封面 URL 不得携带凭据。
@JsonSerializable()
class SharedTrackSnapshot {
  /// 创建分享快照；校验标题、歌手名非空、时长非负，封面须为无凭据的 HTTP(S)。
  SharedTrackSnapshot({
    required this.key,
    required this.title,
    required List<String> artistNames,
    this.albumTitle,
    this.durationMs,
    this.coverUrl,
  }) : artistNames = List.unmodifiable(artistNames) {
    if (title.trim().isEmpty ||
        artistNames.isEmpty ||
        artistNames.any((name) => name.trim().isEmpty) ||
        (durationMs != null && durationMs! < 0)) {
      throw FormatException('Invalid shared track snapshot');
    }
    if (coverUrl != null &&
        (!{'http', 'https'}.contains(coverUrl!.scheme) ||
            coverUrl!.userInfo.isNotEmpty ||
            coverUrl!.queryParameters.keys.any(
              (key) => RegExp(
                r'token|cookie|password|secret|api[_-]?key|auth',
                caseSensitive: false,
              ).hasMatch(key),
            ))) {
      throw FormatException('Private cover URL');
    }
  }

  /// 从完整 [Track] 投影出分享快照，仅保留可分享字段。
  factory SharedTrackSnapshot.fromTrack(Track track) => SharedTrackSnapshot(
    key: track.key,
    title: track.title,
    artistNames: track.artists.map((item) => item.name).toList(),
    albumTitle: track.album?.title,
    durationMs: track.duration?.inMilliseconds,
    coverUrl: track.coverUrl,
  );

  /// 从 JSON 反序列化；拒绝未知字段与非 v1 schema 版本。
  factory SharedTrackSnapshot.fromJson(Map<String, dynamic> json) {
    const allowed = {
      'schemaVersion',
      'key',
      'title',
      'artistNames',
      'albumTitle',
      'durationMs',
      'coverUrl',
    };
    if (json.keys.any((key) => !allowed.contains(key)) ||
        json['schemaVersion'] != 1) {
      throw FormatException('Invalid shared snapshot schema');
    }
    return _$SharedTrackSnapshotFromJson(json);
  }

  @JsonKey(fromJson: SongKey.parse, toJson: _encodeKey)
  final SongKey key;
  final String title;
  final List<String> artistNames;
  final String? albumTitle;
  final int? durationMs;
  final Uri? coverUrl;

  /// 序列化为带 schema 版本标记的 JSON。
  Map<String, dynamic> toJson() => <String, dynamic>{
    'schemaVersion': 1,
    ..._$SharedTrackSnapshotToJson(this),
  };
}

/// 将曲目主键编码为其规范字符串形式。
String _encodeKey(SongKey key) => key.toString();
