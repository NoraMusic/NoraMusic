import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/catalog_uri.dart';
import 'package:noramusic/domain/models/provider_payload.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';

CatalogException catalogFailure(String code, String message) =>
    CatalogException(
      AppError(
        code: code,
        message: message,
        kind: switch (code) {
          ErrorCodes.catalogUnsupported => AppErrorKind.unsupported,
          ErrorCodes.accessRestricted => AppErrorKind.permission,
          ErrorCodes.catalogUnavailable => AppErrorKind.network,
          _ => AppErrorKind.validation,
        },
        retryable:
            code == ErrorCodes.catalogUnavailable ||
            code == ErrorCodes.paginationStalled,
      ),
    );

Never schema() =>
    throw catalogFailure(ErrorCodes.catalogSchemaChanged, '平台返回的数据格式已变化');

String pageFingerprint(List<dynamic> rows) =>
    sha256.convert(utf8.encode(jsonEncode(rows))).toString();

Map<String, dynamic> object(Object? value) {
  if (value is! Map<String, dynamic>) schema();
  return value;
}

List<dynamic> array(Object? value) {
  if (value is! List) schema();
  return value;
}

String text(Object? value) =>
    value is String || value is num ? '$value'.trim() : '';

String requiredText(Object? value) {
  final result = text(value);
  if (result.isEmpty) schema();
  return result;
}

Object originalId(Object? value) {
  if (value is! int && value is! String) schema();
  requiredText(value);
  return value!;
}

String? optionalId(Object? value) =>
    text(value).isEmpty || text(value) == '0' ? null : text(value);

int count(Object? value) {
  final result = int.tryParse('$value');
  if (result == null || result < 0) schema();
  return result;
}

void checkCode(Map<String, dynamic> root, Object expected) {
  if (text(root['code']) == '$expected') return;
  if ({
    '301',
    '401',
    '403',
    '100001',
    '440004',
    '1000',
  }.contains(text(root['code']))) {
    throw catalogFailure(ErrorCodes.accessRestricted, '平台要求登录或限制了此请求');
  }
  schema();
}

List<Map<String, dynamic>> qualityMetadata(
  Iterable<Map<String, dynamic>> entries,
) => [
  for (final entry in entries)
    if (text(entry['type']).isNotEmpty)
      {
        'type': entry['type'],
        if (text(entry['hash']).isNotEmpty) 'hash': entry['hash'],
        if ((num.tryParse('${entry['size']}') ?? 0) > 0) 'size': entry['size'],
      },
];

Uri? imageUri(Object? value, {bool upgradeHttp = true}) {
  var raw = text(value);
  if (raw.isEmpty) return null;
  raw = raw.replaceAll('{size}', '400');
  if (raw.startsWith('//')) raw = 'https:$raw';
  try {
    final uri = Uri.parse(raw);
    if (uri.host.isEmpty) return null;
    return validatePublicCatalogUri(
      upgradeHttp && uri.scheme == 'http' ? uri.replace(scheme: 'https') : uri,
      'cover',
    );
  } on FormatException {
    return null;
  }
}

final class MappedItems<T> {
  const MappedItems(this.items, this.rawCount, this.warnings);
  final List<T> items;
  final int rawCount;
  final List<AppError> warnings;
}

MappedItems<T> mapItems<T>(
  List<dynamic> rows,
  T Function(Map<String, dynamic>) convert,
  Object Function(T) key,
) {
  final items = <Object, T>{};
  final warnings = <AppError>[];
  for (final row in rows) {
    try {
      final item = convert(object(row));
      items[key(item)] = item;
    } on CatalogException catch (error) {
      warnings.add(error.error);
    } on FormatException {
      warnings.add(
        catalogFailure(ErrorCodes.catalogSchemaChanged, '部分目录条目缺少必要字段').error,
      );
    }
  }
  if (rows.isNotEmpty && items.isEmpty) schema();
  return MappedItems(List.unmodifiable(items.values), rows.length, warnings);
}

Track makeTrack({
  required SourceCode source,
  required String id,
  required Object? title,
  required List<ArtistRef> artists,
  Object? album,
  Object? albumId,
  Object? cover,
  Object? durationMs,
  Map<String, dynamic> meta = const {},
  List<AudioQuality> qualities = const [],
  List<Map<String, dynamic>> qualitys = const [],
}) {
  if (id.isEmpty || artists.isEmpty || artists.any((a) => a.name.isEmpty)) {
    schema();
  }
  final name = requiredText(title);
  final now = DateTime.now().toUtc();
  final key = SongKey(sourceCode: source, remoteSongId: id);
  final ms = num.tryParse('$durationMs');
  return Track(
    key: key,
    title: name,
    artists: artists,
    album: text(album).isEmpty
        ? null
        : AlbumRef(
            title: text(album),
            sourceCode: source,
            remoteId: text(albumId).isEmpty ? null : text(albumId),
          ),
    duration: ms != null && ms.isFinite && ms >= 0
        ? Duration(milliseconds: ms.round())
        : null,
    coverUrl: imageUri(cover),
    sourceLabel: {
      'kg': '酷狗',
      'tx': 'QQ',
      'wy': '网易',
      'mg': '咪咕',
    }[source.value]!,
    qualityHints: qualities,
    providerPayload: ProviderPayload(
      key: key,
      fetchedAt: now,
      completeness: qualitys.isEmpty
          ? PayloadCompleteness.partial
          : PayloadCompleteness.complete,
      musicInfo: {
        'source': source.value,
        'songmid': id,
        'name': name,
        'singer': artists.map((a) => a.name).join(' / '),
        if (meta['hash'] != null) 'hash': meta['hash'],
        if (meta['strMediaMid'] != null) 'strMediaMid': meta['strMediaMid'],
        'meta': {
          'albumName': text(album),
          'albumId': text(albumId),
          ...meta,
          'qualitys': qualitys,
          '_qualitys': {for (final q in qualitys) q['type'] as String: q},
        },
      },
    ),
    createdAt: now,
    updatedAt: now,
  );
}

Playlist makePlaylist(
  SourceCode source, {
  required Object? id,
  required Object? title,
  Object? cover,
  Object? description,
  bool upgradeHttp = true,
}) {
  final now = DateTime.now().toUtc();
  return Playlist(
    id: requiredText(id),
    kind: PlaylistKind.publicRecommendation,
    title: requiredText(title),
    coverUrl: imageUri(cover, upgradeHttp: upgradeHttp),
    description: text(description),
    sourceCode: source,
    isPublic: true,
    createdAt: now,
    updatedAt: now,
  );
}

/// Extract a JSON literal assigned by a public HTML page without executing JS.
Object? assignedJson(String html, String variable) {
  final match = RegExp('\\bvar\\s+$variable\\s*=\\s*').firstMatch(html);
  if (match == null) schema();
  final start = match.end;
  var depth = 0;
  var quoted = false;
  var escaped = false;
  for (var i = start; i < html.length; i++) {
    final c = html[i];
    if (quoted) {
      if (escaped) {
        escaped = false;
      } else if (c == r'\') {
        escaped = true;
      } else if (c == '"') {
        quoted = false;
      }
      continue;
    }
    if (c == '"') {
      quoted = true;
      continue;
    }
    if (c == '[' || c == '{') depth++;
    if (c == ']' || c == '}') {
      if (--depth == 0) return jsonDecode(html.substring(start, i + 1));
    }
  }
  schema();
}
