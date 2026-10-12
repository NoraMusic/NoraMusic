import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/provider_payload.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/domain/services/catalog_cover_parser.dart';

/// 按错误码构造目录异常，统一映射错误类别与是否可重试。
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

/// 平台响应字段与预期结构不符时抛出，终止本次映射。
Never schema() =>
    throw catalogFailure(ErrorCodes.catalogSchemaChanged, '平台返回的数据格式已变化');

/// 对整页原始行做 sha256 指纹，用于检测翻页是否停滞。
String pageFingerprint(List<dynamic> rows) =>
    sha256.convert(utf8.encode(jsonEncode(rows))).toString();

/// 取出 JSON 对象节点，非 Map 视为 schema 变化。
Map<String, dynamic> object(Object? value) {
  if (value is! Map<String, dynamic>) schema();
  return value;
}

/// 取出 JSON 数组节点，非 List 视为 schema 变化。
List<dynamic> array(Object? value) {
  if (value is! List) schema();
  return value;
}

/// 宽松取字符串：字符串/数字转文本并去空白，其余返回空串。
String text(Object? value) =>
    value is String || value is num ? '$value'.trim() : '';

/// 必填文本字段，为空即视为 schema 变化。
String requiredText(Object? value) {
  final result = text(value);
  if (result.isEmpty) schema();
  return result;
}

/// 平台原始 id：只接受非空的 int 或 String，避免精度丢失与空键。
Object originalId(Object? value) {
  if (value is! int && value is! String) schema();
  requiredText(value);
  return value!;
}

/// 可选 id：空串或 '0' 归一化为 null，其余返回文本值。
String? optionalId(Object? value) =>
    text(value).isEmpty || text(value) == '0' ? null : text(value);

/// 解析计数类字段（总数、播放量等），负数或非数字视为 schema 变化。
int count(Object? value) {
  final result = int.tryParse('$value');
  if (result == null || result < 0) schema();
  return result;
}

/// 校验平台业务码：匹配预期值放行；命中登录/风控码抛权限错误；其余视为 schema 变化。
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

/// 归一化各平台音质元数据列表：仅保留有音质类型的条目，按需带 hash 与正数 size。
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

/// 解析封面地址为 Uri，可按需把 http 升级为 https。
Uri? imageUri(Object? value, {bool upgradeHttp = true}) =>
    CatalogCoverParser.parse(value, upgradeHttp: upgradeHttp);

/// 逐行映射结果：成功条目、原始行数与单条失败降级成的警告列表。
/// 批量映射的结果容器：映射成功的条目、平台原始行数与单条失败降级出的警告。
final class MappedItems<T> {
  /// 由条目列表、原始行数与警告共同构造，条目列表通常为不可变视图。
  const MappedItems(this.items, this.rawCount, this.warnings);
  /// 映射成功的条目列表。
  final List<T> items;
  /// 映射前平台返回的原始行数，用于统计 providerRawCount。
  final int rawCount;
  /// 单条失败条目对应的非致命警告。
  final List<AppError> warnings;
}

/// 批量映射目录条目：单条失败降为警告并按 key 去重；全部失败才视为 schema 变化。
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

/// 各平台目录条目的统一 Track 构造入口：校验必填字段、归一化封面/时长/专辑，
/// 并把平台原始 meta 与音质列表封装进 providerPayload 供后续解析音源。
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
    coverUrl: CatalogCoverParser.parse(cover, source: source),
    sourceLabel: {
      'kw': '酷我',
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

/// 各平台目录条目的统一歌单构造入口；目录侧一律标记为公开推荐歌单。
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
    coverUrl: CatalogCoverParser.parse(
      cover,
      source: source,
      upgradeHttp: upgradeHttp,
    ),
    description: text(description),
    sourceCode: source,
    isPublic: true,
    createdAt: now,
    updatedAt: now,
  );
}

/// 从公开 HTML 页面中截取 `var <变量> = <JSON 字面量>`，通过括号配平提取，不执行任何 JS。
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
