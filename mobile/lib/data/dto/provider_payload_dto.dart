import 'package:json_annotation/json_annotation.dart';
import 'package:noramusic/domain/models/provider_payload.dart';
import 'package:noramusic/domain/models/song_key.dart';

part 'provider_payload_dto.g.dart';

@JsonSerializable()
class ProviderPayloadDto {
  const ProviderPayloadDto({
    required this.schemaVersion,
    required this.sourceCode,
    required this.remoteSongId,
    required this.fetchedAt,
    required this.completeness,
    required this.musicInfo,
  });

  factory ProviderPayloadDto.fromJson(Map<String, dynamic> json) {
    ProviderPayload.validateSize(json);
    return _$ProviderPayloadDtoFromJson(json);
  }

  factory ProviderPayloadDto.fromDomain(ProviderPayload payload) =>
      ProviderPayloadDto(
        schemaVersion: ProviderPayload.schemaVersion,
        sourceCode: payload.key.sourceCode.value,
        remoteSongId: payload.key.remoteSongId,
        fetchedAt: payload.fetchedAt,
        completeness: payload.completeness.name,
        musicInfo: payload.musicInfo,
      );

  final int schemaVersion;
  final String sourceCode;
  final String remoteSongId;
  final DateTime fetchedAt;
  final String completeness;
  final Map<String, dynamic> musicInfo;

  Map<String, dynamic> toJson() => _$ProviderPayloadDtoToJson(this);

  ProviderPayload toDomain() {
    if (schemaVersion != ProviderPayload.schemaVersion) {
      throw FormatException('MetadataIncompatible');
    }
    final parsedCompleteness = PayloadCompleteness.values
        .where((value) => value.name == completeness)
        .firstOrNull;
    if (parsedCompleteness == null) {
      throw FormatException('MetadataIncompatible');
    }
    return ProviderPayload(
      key: SongKey(
        sourceCode: SourceCode(sourceCode),
        remoteSongId: remoteSongId,
      ),
      fetchedAt: fetchedAt,
      completeness: parsedCompleteness,
      musicInfo: musicInfo,
    );
  }
}
