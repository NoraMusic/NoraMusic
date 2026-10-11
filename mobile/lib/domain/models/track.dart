import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:noramusic/domain/models/provider_payload.dart';
import 'package:noramusic/domain/models/song_key.dart';

part 'track.freezed.dart';

/// 音频音质档位，由低到高：标准、高品、无损、Hi-Res。
enum AudioQuality { standard, high, lossless, hires }

/// 歌手引用：曲目关联的歌手名及其在原平台的来源与 ID（本地曲目可为空）。
@freezed
abstract class ArtistRef with _$ArtistRef {
  const factory ArtistRef({
    required String name,
    SourceCode? sourceCode,
    String? remoteId,
  }) = _ArtistRef;

  /// 未知歌手占位引用，用于缺失歌手信息的曲目。
  static const unknown = ArtistRef(name: 'Unknown');
}

/// 专辑引用：曲目所属专辑标题及其在原平台的来源与 ID（可为空）。
@freezed
abstract class AlbumRef with _$AlbumRef {
  const factory AlbumRef({
    required String title,
    SourceCode? sourceCode,
    String? remoteId,
  }) = _AlbumRef;
}

/// 曲目领域模型：目录、搜索与播放共用的歌曲元数据，含来源、音质提示与时间戳。
final class Track {
  /// 创建曲目；标题与来源标签去空格后不可为空，至少含一名歌手，时长非负、
  /// 元数据版本 >= 1，音源载荷须与同一首歌曲匹配，封面 URL 须为无凭据的 HTTP(S)。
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
    this.importSource,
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
  final SourceCode? importSource;
  final DateTime createdAt;
  final DateTime updatedAt;

  /// 标记曲目是否需经"其他来源"匹配流程补全音源（如聚合来源 qs 或导入失败曲目）。
  bool get requiresSourceMatching =>
      importSource?.value == 'qs' ||
      key.sourceCode.value == 'qs' ||
      (key.sourceCode.value == 'import_unavailable' &&
          key.remoteSongId.startsWith('qs:'));

  /// 返回附带指定导入来源的同一曲目副本。
  Track withImportSource(SourceCode source) => Track(
    key: key,
    title: title,
    artists: artists,
    album: album,
    duration: duration,
    coverUrl: coverUrl,
    explicit: explicit,
    sourceLabel: sourceLabel,
    qualityHints: qualityHints,
    metadataVersion: metadataVersion,
    providerPayload: providerPayload,
    importSource: source,
    createdAt: createdAt,
    updatedAt: updatedAt,
  );

  /// 返回附带公开目录封面的同一曲目副本。
  ///
  /// 部分搜索/详情响应会刻意省略封面，改由目录封面接口稍后解析补全。把这层
  /// 补全留在领域模型上，可让播放与媒体会话元数据共用完全相同的曲目身份，
  /// 而无需在调用处逐字段拷贝。
  Track withCoverUrl(Uri? value) => Track(
    key: key,
    title: title,
    artists: artists,
    album: album,
    duration: duration,
    coverUrl: value,
    explicit: explicit,
    sourceLabel: sourceLabel,
    qualityHints: qualityHints,
    metadataVersion: metadataVersion,
    providerPayload: providerPayload,
    importSource: importSource,
    createdAt: createdAt,
    updatedAt: updatedAt,
  );
}

/// 判断参数名是否属于凭据类敏感键（token、cookie、密码、密钥等）。
bool _isCredential(String key) => RegExp(
  r'token|cookie|password|secret|api[_-]?key|auth',
  caseSensitive: false,
).hasMatch(key);
