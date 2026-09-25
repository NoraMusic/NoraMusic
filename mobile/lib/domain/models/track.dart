import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:noramusic/domain/models/provider_payload.dart';
import 'package:noramusic/domain/models/song_key.dart';

part 'track.freezed.dart';

enum AudioQuality { standard, high, lossless, hires }

@freezed
abstract class ArtistRef with _$ArtistRef {
  const factory ArtistRef({
    required String name,
    SourceCode? sourceCode,
    String? remoteId,
  }) = _ArtistRef;

  static const unknown = ArtistRef(name: 'Unknown');
}

@freezed
abstract class AlbumRef with _$AlbumRef {
  const factory AlbumRef({
    required String title,
    SourceCode? sourceCode,
    String? remoteId,
  }) = _AlbumRef;
}

final class Track {
  Track({
    required this.key,
    required String title,
    required List<ArtistRef> artists,
    this.album,
    this.duration,
    this.coverUrl,
    this.explicit = false,
    required String sourceLabel,
    List<AudioQuality> qualityHints = const [],
    this.metadataVersion = 1,
    this.providerPayload,
    required this.createdAt,
    required this.updatedAt,
  }) : title = title.trim(),
       artists = List.unmodifiable(artists),
       sourceLabel = sourceLabel.trim(),
       qualityHints = List.unmodifiable(qualityHints) {
    if (title.trim().isEmpty || sourceLabel.trim().isEmpty) {
      throw FormatException('Track title and source label are required');
    }
    if (artists.isEmpty ||
        artists.any((artist) => artist.name.trim().isEmpty)) {
      throw FormatException('At least one artist or Unknown is required');
    }
    if (duration != null && duration!.isNegative || metadataVersion < 1) {
      throw FormatException('Invalid duration or metadata version');
    }
    if (providerPayload != null && providerPayload!.key != key) {
      throw FormatException('Provider payload belongs to a different song');
    }
    if (coverUrl != null &&
        (!{'http', 'https'}.contains(coverUrl!.scheme.toLowerCase()) ||
            coverUrl!.userInfo.isNotEmpty ||
            coverUrl!.queryParameters.keys.any(_isCredential))) {
      throw FormatException('Invalid cover URL');
    }
  }

  final SongKey key;
  final String title;
  final List<ArtistRef> artists;
  final AlbumRef? album;
  final Duration? duration;
  final Uri? coverUrl;
  final bool explicit;
  final String sourceLabel;
  final List<AudioQuality> qualityHints;
  final int metadataVersion;
  final ProviderPayload? providerPayload;
  final DateTime createdAt;
  final DateTime updatedAt;
}

bool _isCredential(String key) => RegExp(
  r'token|cookie|password|secret|api[_-]?key|auth',
  caseSensitive: false,
).hasMatch(key);
