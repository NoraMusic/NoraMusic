import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/models/catalog_uri.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/source_record.dart';

/// 脚本头部块注释中作者声明的元数据。
///
/// 全部字段都是不可信文本：只用于展示，不作为身份，不用于判断唯一性，
/// 也不决定脚本能做什么。
final class SourceScriptHeader {
  /// 创建脚本头部元数据；缺省即作者未声明。
  const SourceScriptHeader({
    this.name,
    this.description,
    this.author,
    this.homepage,
    this.version,
  });

  static const empty = SourceScriptHeader();

  final String? name;
  final String? description;
  final String? author;
  final Uri? homepage;
  final String? version;

  /// 是否没有任何已声明的头部字段。
  bool get isEmpty =>
      name == null &&
      description == null &&
      author == null &&
      homepage == null &&
      version == null;
}

/// 通过导入校验、等待落库的脚本草稿。
///
/// 最终私有目录文件名由宿主在写临时文件并复核哈希后生成，不在草稿里。
final class SourceImportDraft {
  /// 创建待落库的脚本草稿；字段应已在校验阶段完成清洗。
  const SourceImportDraft({
    required this.displayName,
    required this.scriptVersion,
    required this.scriptSha256,
    required this.byteLength,
    required this.importType,
    this.description,
    this.author,
    this.homepage,
    this.header = SourceScriptHeader.empty,
    this.truncatedFields = const {},
    this.droppedFields = const {},
  });

  final String displayName;
  final String scriptVersion;
  final String? description;
  final String? author;
  final Uri? homepage;
  final SourceScriptHeader header;
  final String scriptSha256;
  final int byteLength;
  final SourceImportType importType;

  /// 超长而被截断的不可信字段。
  final Set<String> truncatedFields;

  /// 非法而被丢弃的字段，例如非 HTTP(S) 的 homepage。
  final Set<String> droppedFields;

  /// 显示名是否来自文件名兜底，而不是作者声明。
  bool get displayNameFromFileName => header.name == null;

  /// 生成待落库记录。
  ///
  /// [scriptFileName] 必须是宿主在写临时文件并复核哈希后生成的私有目录
  /// 相对文件名，不能沿用用户选择器给出的作者路径。导入后状态是
  /// `imported`，不自动激活。
  SourceRecord toRecord({
    required SourceScriptId id,
    required String scriptFileName,
    required DateTime importedAt,
  }) => SourceRecord(
    id: id,
    displayName: displayName,
    scriptVersion: scriptVersion,
    scriptSha256: scriptSha256,
    scriptFileName: scriptFileName,
    importType: importType,
    importedAt: importedAt,
  );
}

/// 脚本导入校验。
///
/// 只做字节级与文本级校验，不解析也不执行 JavaScript：语法错误、缺失
/// `inited`、未知平台都在激活握手阶段判定，不在导入阶段。
final class SourceScriptValidator {
  /// 创建脚本校验器（无状态，可复用）。
  const SourceScriptValidator();

  /// 流式读取上限。9,000,000 字节允许，9,000,001 拒绝。
  static const int maxScriptBytes = 9000000;

  static const int maxNameLength = SourceRecord.maxDisplayNameLength;
  static const int maxDescriptionLength = 200;
  static const int maxAuthorLength = 80;
  static const int maxVersionLength = 40;

  static const _bom = 0xFEFF;
  static final _blockCommentEnd = RegExp(r'\*\/');
  static final _headerTag = RegExp(r'^@([A-Za-z][A-Za-z0-9_-]*)\s*(.*)$');
  static final _htmlMarker = RegExp(
    r'<!doctype\s+html|<html[\s>]|<head[\s>]|<body[\s>]',
    caseSensitive: false,
  );

  /// 校验原始字节并生成草稿：拒绝空文件、超限、非法编码与 HTML 页面；
  /// 头部不可信字段按长度截断（记入 truncatedFields），非法 homepage 丢弃
  /// （记入 droppedFields）而不是拒绝整个脚本；产出含 SHA-256 的 [SourceImportDraft]。
  SourceImportDraft validate({
    required Uint8List bytes,
    required String pickedFileName,
    SourceImportType importType = SourceImportType.localFile,
  }) {
    if (bytes.isEmpty) {
      throw _rejected('empty', '脚本文件为空');
    }
    if (bytes.length > maxScriptBytes) {
      throw _rejected(
        'tooLarge',
        '脚本超过 $maxScriptBytes 字节上限',
        {'byteLength': '${bytes.length}'},
      );
    }

    final String text;
    try {
      text = utf8.decode(bytes);
    } on FormatException {
      throw _rejected('malformedEncoding', '脚本不是合法 UTF-8 文本');
    }

    final withoutBom = text.codeUnits.isNotEmpty && text.codeUnitAt(0) == _bom
        ? text.substring(1)
        : text;
    final body = withoutBom.trimLeft();
    if (body.isEmpty) {
      throw _rejected('empty', '脚本只有空白字符');
    }
    if (body.startsWith('<') || _htmlMarker.hasMatch(_head(body))) {
      throw _rejected('htmlDocument', '脚本内容是 HTML 页面，不是音源脚本');
    }

    final fileName = _displayNameFallback(pickedFileName);
    final header = _readHeader(body);
    final truncated = <String>{};
    final dropped = <String>{};

    final declaredName = header.name;
    final displayName =
        declaredName == null
            ? fileName
            : _clamp(declaredName, maxNameLength, 'name', truncated);

    final declaredVersion = header.version;
    final scriptVersion =
        declaredVersion == null || declaredVersion.trim().isEmpty
            ? SourceRecord.unknownScriptVersion
            : _clamp(declaredVersion, maxVersionLength, 'version', truncated);

    String? description;
    if (header.description != null) {
      description = _clamp(
        header.description!,
        maxDescriptionLength,
        'description',
        truncated,
      );
    }

    String? author;
    if (header.author != null) {
      author = _clamp(header.author!, maxAuthorLength, 'author', truncated);
    }

    // homepage 只在用户显式打开时使用，且限 HTTP(S)；非法值丢弃而不是拒绝整个脚本。
    Uri? homepage = header.homepage;
    if (homepage != null) {
      try {
        homepage = validatePublicCatalogUri(homepage, 'homepage');
      } on FormatException {
        homepage = null;
        dropped.add('homepage');
      }
    }

    return SourceImportDraft(
      displayName: displayName.isEmpty ? fileName : displayName,
      scriptVersion: scriptVersion,
      description: description,
      author: author,
      homepage: homepage,
      header: header,
      scriptSha256: sha256.convert(bytes).toString(),
      byteLength: bytes.length,
      importType: importType,
      truncatedFields: Set.unmodifiable(truncated),
      droppedFields: Set.unmodifiable(dropped),
    );
  }

  /// 原始脚本字节的 SHA-256，小写十六进制。内容身份只认这个值。
  static String hashOf(Uint8List bytes) => sha256.convert(bytes).toString();

  /// 取开头 512 字符用于 HTML 探测，避免对全文做正则。
  static String _head(String body) =>
      body.length <= 512 ? body : body.substring(0, 512);

  /// 用文件名兜底显示名：拒绝空名与含路径分隔符的名字，去掉 .js 扩展名。
  static String _displayNameFallback(String pickedFileName) {
    final trimmed = pickedFileName.trim();
    if (trimmed.isEmpty) {
      throw _rejected('fileName', '缺少可用的脚本文件名');
    }
    if (trimmed.contains('/') || trimmed.contains(r'\')) {
      throw _rejected('fileName', '脚本文件名不能包含路径分隔符');
    }
    final withoutExtension = trimmed.endsWith('.js')
        ? trimmed.substring(0, trimmed.length - 3)
        : trimmed;
    final name = _clampRaw(withoutExtension, maxNameLength).trim();
    if (name.isEmpty) {
      throw _rejected('fileName', '脚本文件名去掉扩展名后为空');
    }
    return name;
  }

  /// 读取 BOM/开头空白后的首个块注释。没有块注释不是错误：
  /// 缺名用文件名，缺版用 unknown。
  static SourceScriptHeader _readHeader(String body) {
    if (!body.startsWith('/*')) return SourceScriptHeader.empty;
    final end = _blockCommentEnd.firstMatch(body);
    if (end == null) return SourceScriptHeader.empty;
    final comment = body.substring(2, end.start);

    String? name;
    String? description;
    String? author;
    String? version;
    Uri? homepage;

    for (final rawLine in comment.split('\n')) {
      final line = rawLine.trim().replaceFirst(RegExp(r'^\*+\s?'), '');
      final match = _headerTag.firstMatch(line);
      if (match == null) continue;
      final tag = match.group(1)!.toLowerCase();
      final value = match.group(2)!.trim();
      if (value.isEmpty) continue;
      switch (tag) {
        case 'name':
          name ??= value;
        case 'description':
          description ??= value;
        case 'author':
          author ??= value;
        case 'version':
          version ??= value;
        case 'homepage':
          homepage ??= Uri.tryParse(value);
      }
    }

    return SourceScriptHeader(
      name: name,
      description: description,
      author: author,
      homepage: homepage,
      version: version,
    );
  }

  /// 截断超长不可信字段，并把被截断的字段名登记到 [truncated]。
  static String _clamp(
    String value,
    int max,
    String field,
    Set<String> truncated,
  ) {
    final clamped = _clampRaw(value, max);
    if (clamped != value.trim()) truncated.add(field);
    return clamped;
  }

  /// 去空白并按上限硬截断；只用于不可信展示字段，不追求语义完整。
  static String _clampRaw(String value, int max) {
    final trimmed = value.trim();
    if (trimmed.length <= max) return trimmed;
    return trimmed.substring(0, max);
  }

  /// 构造导入拒绝异常；reason 放入 fieldErrors 供诊断定位拒绝原因。
  static SourceException _rejected(
    String reason,
    String message, [
    Map<String, String> extra = const {},
  ]) => SourceException(
    AppError(
      code: ErrorCodes.sourceImportRejected,
      message: message,
      kind: AppErrorKind.validation,
      retryable: false,
      fieldErrors: {'reason': reason, ...extra},
    ),
  );
}
