import 'package:json_annotation/json_annotation.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';

part 'shared_track_snapshot.g.dart';

@JsonSerializable()
class SharedTrackSnapshot {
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

  factory SharedTrackSnapshot.fromTrack(Track track) => SharedTrackSnapshot(
    key: track.key,
    title: track.title,
    artistNames: track.artists.map((item) => item.name).toList(),
    albumTitle: track.album?.title,
    durationMs: track.duration?.inMilliseconds,
    coverUrl: track.coverUrl,
  );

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

  Map<String, dynamic> toJson() => <String, dynamic>{
    'schemaVersion': 1,
    ..._$SharedTrackSnapshotToJson(this),
  };
}

String _encodeKey(SongKey key) => key.toString();
