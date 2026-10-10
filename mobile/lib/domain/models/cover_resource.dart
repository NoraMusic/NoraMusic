import 'package:noramusic/domain/models/catalog_uri.dart';
import 'package:noramusic/domain/models/song_key.dart';

/// 封面是目录资源，不是播放器资源。[uri] 不携带云 Token，也不能被
/// `PlayableResource` 当作音频地址。时间/ETag 是对应 `PlatformCacheEntry`
/// 的只读投影，不在这里维护第二套 TTL。
final class CoverResource {
  /// 创建封面资源；校验 URI 可公开访问、远程 ID 与缓存键非空、尺寸为正、
  /// 过期时间晚于抓取时间，且时间为 UTC。
  CoverResource({
    required this.sourceCode,
    required this.remoteId,
    required Uri uri,
    this.width,
    this.height,
    required DateTime fetchedAt,
    required DateTime expiresAt,
    this.etag,
    required this.cacheKey,
  }) : uri = validatePublicCatalogUri(uri, 'CoverResource.uri'),
       fetchedAt = _requireUtc(fetchedAt, 'fetchedAt'),
       expiresAt = _requireUtc(expiresAt, 'expiresAt') {
    if (remoteId.trim().isEmpty) {
      throw FormatException('CoverResource remoteId is required');
    }
    if (cacheKey.trim().isEmpty) {
      throw FormatException('CoverResource cacheKey is required');
    }
    if (width != null && width! < 1 || height != null && height! < 1) {
      throw FormatException('Cover dimensions must be positive');
    }
    if (!expiresAt.isAfter(this.fetchedAt)) {
      throw FormatException('CoverResource expiresAt must be after fetchedAt');
    }
  }

  final SourceCode sourceCode;
  final String remoteId;
  final Uri uri;
  final int? width;
  final int? height;
  final DateTime fetchedAt;
  final DateTime expiresAt;
  final String? etag;
  final String cacheKey;

  /// 判断在 [now] 时刻封面缓存是否仍未过期。
  bool isFreshAt(DateTime now) => now.toUtc().isBefore(expiresAt);

  /// 校验时间为 UTC，否则按 [field] 抛出格式异常。
  static DateTime _requireUtc(DateTime value, String field) {
    if (!value.isUtc) throw FormatException('$field must be UTC');
    return value;
  }
}
