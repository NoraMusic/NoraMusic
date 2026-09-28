// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'provider_payload_dto.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

ProviderPayloadDto _$ProviderPayloadDtoFromJson(Map<String, dynamic> json) =>
    ProviderPayloadDto(
      schemaVersion: (json['schemaVersion'] as num).toInt(),
      sourceCode: json['sourceCode'] as String,
      remoteSongId: json['remoteSongId'] as String,
      fetchedAt: DateTime.parse(json['fetchedAt'] as String),
      completeness: json['completeness'] as String,
      musicInfo: json['musicInfo'] as Map<String, dynamic>,
    );

Map<String, dynamic> _$ProviderPayloadDtoToJson(ProviderPayloadDto instance) =>
    <String, dynamic>{
      'schemaVersion': instance.schemaVersion,
      'sourceCode': instance.sourceCode,
      'remoteSongId': instance.remoteSongId,
      'fetchedAt': instance.fetchedAt.toIso8601String(),
      'completeness': instance.completeness,
      'musicInfo': instance.musicInfo,
    };
