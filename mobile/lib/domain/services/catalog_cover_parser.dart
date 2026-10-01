import 'package:noramusic/domain/models/catalog_uri.dart';
import 'package:noramusic/domain/models/song_key.dart';

/// Shared normalization for provider responses and previously saved artwork.
abstract final class CatalogCoverParser {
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
    // Downloaded/imported snapshots may no longer retain the original source.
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
}
