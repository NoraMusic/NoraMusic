import 'package:noramusic/domain/models/catalog_uri.dart';
import 'package:noramusic/domain/models/song_key.dart';

/// 平台响应与既有封面数据的统一封面 URL 归一化：补协议、升级 http、
/// 展开尺寸占位并过滤非法或带凭据的地址。
abstract final class CatalogCoverParser {
  /// 依次解析候选值，返回第一个可用的封面 URI，全部无效返回 null。
  static Uri? first(
    Iterable<Object?> candidates, {
    SourceCode? source,
    bool? upgradeHttp,
  }) {
    for (final candidate in candidates) {
      final uri = parse(candidate, source: source, upgradeHttp: upgradeHttp);
      if (uri != null) return uri;
    }
    return null;
  }

  /// 将单个值（Map/字符串/URI）解析为公开封面 URI；按来源与主机决定是否把 http
  /// 升级为 https，无法解析或不合规时返回 null。
  static Uri? parse(Object? value, {SourceCode? source, bool? upgradeHttp}) {
    if (value is Map) {
      return first(
        [value['url'], value['picUrl'], value['src']],
        source: source,
        upgradeHttp: upgradeHttp,
      );
    }
    if (value is! String && value is! Uri) return null;
    var raw = value.toString().trim().replaceAll('{size}', '400');
    if (raw.isEmpty) return null;
    final host = Uri.tryParse(raw)?.host ?? '';
    // 下载/导入的快照可能已不再保留原始来源信息。
    final kuwoHost = host == 'kuwo.cn' || host.endsWith('.kuwo.cn');
    final upgrade = upgradeHttp ?? (source != SourceCode.kw && !kuwoHost);
    if (raw.startsWith('//')) {
      raw = '${upgrade ? 'https' : 'http'}:$raw';
    } else if (source?.value == 'mg' && raw.startsWith('/')) {
      raw = 'https://d.musicapp.migu.cn$raw';
    } else if (source == SourceCode.kw &&
        !raw.contains('://') &&
        raw.split('/').first.contains('.') &&
        raw.contains('/') &&
        !raw.startsWith('/')) {
      raw = 'http://$raw';
    }
    try {
      var uri = Uri.parse(raw);
      if (uri.host.isEmpty) return null;
      if (upgrade && uri.scheme == 'http') {
        uri = uri.replace(scheme: 'https');
      }
      return validatePublicCatalogUri(uri, 'cover');
    } on FormatException {
      return null;
    }
  }

  /// 酷我图床的尺寸目录使用 0 表示原图。已有原图时返回空。
  static Uri? kuwoOriginalCoverUri(Uri? uri) {
    if (uri == null) return null;
    final host = uri.host;
    if (host != 'kuwo.cn' && !host.endsWith('.kuwo.cn')) return null;
    final path = uri.path.replaceFirst(RegExp(r'/\d+(?=/)'), '/0');
    return path == uri.path ? null : uri.replace(path: path);
  }
}
