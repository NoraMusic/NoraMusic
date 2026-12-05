import 'package:noramusic/domain/models/catalog_uri.dart';
import 'package:noramusic/domain/models/song_key.dart';

/// 平台响应与既有封面数据的统一封面 URL 归一化：补协议、升级 http、
/// 展开尺寸占位并过滤非法或带凭据的地址。
abstract final class CatalogCoverParser {
  static final _kuwoPlaylistThumbnail = RegExp(
    r'^(/star/userpl2015/\d+/\d+/\d+_\d+)(?:_\d+|b)(\.jpg)$',
  );
  static final _kuwoAlbumThumbnail = RegExp(r'^/star/albumcover/[1-9]\d{1,3}/');
  static final _kugouThumbnail = RegExp(
    r'^(/(?:soft/collection|custom|mcommon|stdmusic)/)[1-9]\d*(/\d{8}/[^/]+)$',
  );
  static final _qqPlaylistCover = RegExp(r'^(/music_cover/[^/]+/)(\d{1,4})$');
  static final _qqUserPlaylistThumbnail = RegExp(
    r'^imageView2/4/w/([1-9]\d{0,3})/h/\1$',
  );
  static final _qqAlbumThumbnail = RegExp(
    r'^(/music/photo_new/T002R)(?:90x90|150x150|300x300|500x500)(M000[A-Za-z0-9]+\.jpg)$',
  );
  static final _neteaseThumbnailSize = RegExp(r'^\d+y\d+$');
  static final _neteaseImageViewThumbnail = RegExp(
    r'((?:^|%7C)imageView=1&thumbnail=)([1-9]\d{0,3})y\2(?=&?$)',
    caseSensitive: false,
  );
  static final _miguSmallCover = RegExp(r'_s(\.(?:webp|jpg|png))$');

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
      // 酷我旧专题的专辑封面仍带有 81 端口，同一文件可从默认端口获取。
      if (uri.scheme == 'http' &&
          uri.host == 'img1.kwcdn.kuwo.cn' &&
          uri.port == 81 &&
          uri.path.startsWith('/star/albumcover/')) {
        uri = uri.replace(port: 80);
      }
      if (upgrade && uri.scheme == 'http') {
        uri = uri.replace(scheme: 'https');
      }
      return validatePublicCatalogUri(uri, 'cover');
    } on FormatException {
      return null;
    }
  }

  /// 对已知图床的缩略图返回同一封面的高清地址。
  /// 平台直接提供的原图和固定榜单海报没有可替换的尺寸时返回空。
  static Uri? highResolutionUri(Uri uri) {
    final host = uri.host;
    final path = uri.path;
    if (host.endsWith('.kuwo.cn')) {
      final thumbnail = _kuwoPlaylistThumbnail.firstMatch(path);
      if (thumbnail != null) {
        return uri.replace(path: '${thumbnail[1]}_${thumbnail[2]}');
      }
      if (_kuwoAlbumThumbnail.hasMatch(path)) {
        return kuwoOriginalCoverUri(uri);
      }
    }

    if (host.endsWith('.kugou.com') || host.endsWith('.kgimg.com')) {
      final thumbnail = _kugouThumbnail.firstMatch(path);
      if (thumbnail != null) {
        return uri.replace(path: '${thumbnail[1]}0${thumbnail[2]}');
      }
    }

    const qqPlaylistSize = 1000;
    if (host == 'qpic.y.qq.com') {
      final cover = _qqPlaylistCover.firstMatch(path);
      // QQ 歌单的 /0 会返回通用占位图，1000 是图床支持的大尺寸。
      if (cover != null && int.parse(cover[2]!) < qqPlaylistSize) {
        return uri.replace(path: '${cover[1]}$qqPlaylistSize');
      }
    }
    if (host == 'music-file.y.qq.com' && path.startsWith('/songlist/')) {
      final thumbnail = _qqUserPlaylistThumbnail.firstMatch(uri.query);
      if (thumbnail != null && int.parse(thumbnail[1]!) < qqPlaylistSize) {
        return uri.replace(
          query: 'imageView2/4/w/$qqPlaylistSize/h/$qqPlaylistSize',
        );
      }
    }

    if (host == 'y.gtimg.cn') {
      final thumbnail = _qqAlbumThumbnail.firstMatch(path);
      if (thumbnail != null) {
        return uri.replace(path: '${thumbnail[1]}800x800${thumbnail[2]}');
      }
    }

    if (host.endsWith('.music.126.net')) {
      const size = 600;
      final thumbnail = _neteaseImageViewThumbnail.firstMatch(uri.query);
      if (thumbnail != null && int.parse(thumbnail[2]!) < size) {
        // 只调整最后一步缩略尺寸，保留前面的封面文字、水印和处理顺序。
        return uri.replace(
          query: uri.query.replaceRange(
            thumbnail.start,
            thumbnail.end,
            '${thumbnail[1]}${size}y$size',
          ),
        );
      }
      if (_neteaseThumbnailSize.hasMatch(uri.queryParameters['param'] ?? '')) {
        final query = {...uri.queryParametersAll}..remove('param');
        return query.isEmpty
            ? Uri.parse(uri.toString().replaceFirst('?${uri.query}', ''))
            : uri.replace(queryParameters: query);
      }
    }

    if (host == 'd.musicapp.migu.cn' && path.startsWith('/data/oss/')) {
      final thumbnail = _miguSmallCover.firstMatch(path);
      if (thumbnail != null) {
        return uri.replace(
          path: '${path.substring(0, thumbnail.start)}_m${thumbnail[1]}',
        );
      }
    }
    return null;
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
