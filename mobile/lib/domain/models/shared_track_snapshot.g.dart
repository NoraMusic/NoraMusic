// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'shared_track_snapshot.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

SharedTrackSnapshot _$SharedTrackSnapshotFromJson(Map<String, dynamic> json) =>
    SharedTrackSnapshot(
      key: SongKey.parse(json['key'] as String),
      title: json['title'] as String,
      artistNames: (json['artistNames'] as List<dynamic>)
          .map((e) => e as String)
          .toList(),
      albumTitle: json['albumTitle'] as String?,
      durationMs: (json['durationMs'] as num?)?.toInt(),
      coverUrl: json['coverUrl'] == null
          ? null
          : Uri.parse(json['coverUrl'] as String),
    );

Map<String, dynamic> _$SharedTrackSnapshotToJson(
  SharedTrackSnapshot instance,
) => <String, dynamic>{
  'key': _encodeKey(instance.key),
  'title': instance.title,
  'artistNames': instance.artistNames,
  'albumTitle': instance.albumTitle,
  'durationMs': instance.durationMs,
  'coverUrl': instance.coverUrl?.toString(),
};
