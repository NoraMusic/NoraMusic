import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/song_key.dart';

/// 音源脚本的导入方式：本机文件或 URL 拉取。
enum SourceImportType { localFile, url }

/// `imported` 只表示脚本字节已落库，不表示能解析任何歌；
/// `ready` 只表示本代次握手成功，进程重启后必须重新握手。
enum SourceRuntimeStatus { imported, initializing, ready, failed }

/// 一条已导入脚本记录。
///
/// 身份是 [id]（本机 UUID）与 [scriptSha256]（导入字节哈希）。
/// [scriptVersion] 与 [displayName] 由脚本作者声明，不可信且不唯一，
/// 不能作为记录主键，也不能用于判断"是否同一个脚本"。
final class SourceRecord {
  /// 创建脚本记录；校验展示名非空、SHA-256 为 64 位小写十六进制、脚本文件名为
  /// 私有目录内相对路径、时间戳为 UTC、代次非负，并就绪/失败状态与能力、错误、
  /// 激活时间保持一致约束。
  SourceRecord({
    required this.id,
    required String displayName,
    String? scriptVersion,
    required this.scriptSha256,
    required this.scriptFileName,
    required this.importType,
    required this.importedAt,
    this.runtimeStatus = SourceRuntimeStatus.imported,
    this.capabilities = const {},
    this.runtimeGeneration = 0,
    this.activatedAt,
    this.lastCheckedAt,
    this.error,
  }) : displayName = _clamp(displayName, maxDisplayNameLength),
       scriptVersion = _normalizeVersion(scriptVersion) {
    if (this.displayName.isEmpty) {
      throw FormatException('Source display name is required');
    }
    if (!_sha256.hasMatch(scriptSha256)) {
      throw FormatException('scriptSha256 must be 64 lowercase hex characters');
    }
    _validateScriptFileName(scriptFileName);
    if (!importedAt.isUtc) {
      throw FormatException('importedAt must be UTC');
    }
    if (activatedAt != null && !activatedAt!.isUtc) {
      throw FormatException('activatedAt must be UTC');
    }
    if (lastCheckedAt != null && !lastCheckedAt!.isUtc) {
      throw FormatException('lastCheckedAt must be UTC');
    }
    if (runtimeGeneration < 0) {
      throw FormatException('runtimeGeneration must not be negative');
    }
    if (runtimeStatus == SourceRuntimeStatus.ready && activatedAt == null) {
      throw FormatException('A ready source must record when it was activated');
    }
    if (runtimeStatus == SourceRuntimeStatus.ready && capabilities.isEmpty) {
      throw FormatException('A ready source must declare capabilities');
    }
    if (runtimeStatus == SourceRuntimeStatus.failed && error == null) {
      throw FormatException('A failed source must carry a structured error');
    }
  }

  /// 展示名截断上限（字符数）。
  static const maxDisplayNameLength = 80;
  /// 脚本未声明版本号时使用的占位值。
  static const unknownScriptVersion = 'unknown';

  static final _sha256 = RegExp(r'^[0-9a-f]{64}$');

  /// 宿主生成的私有目录相对文件名，不使用作者路径。
  final String scriptFileName;

  final SourceScriptId id;
  final String displayName;
  final String scriptVersion;
  final String scriptSha256;
  final SourceImportType importType;
  final DateTime importedAt;
  final SourceRuntimeStatus runtimeStatus;
  final Map<SourceCode, SourceCapability> capabilities;
  final int runtimeGeneration;
  final DateTime? activatedAt;
  final DateTime? lastCheckedAt;
  final AppError? error;

  /// 是否已完成本代次握手（运行时状态为就绪）。
  bool get isHandshaked => runtimeStatus == SourceRuntimeStatus.ready;

  /// 脚本声称支持的平台集合，仅用于展示与能力交集，不表示每首歌都可解析。
  Set<SourceCode> get declaredPlatforms => capabilities.keys.toSet();

  /// 去除首尾空白并截断到 [max] 长度。
  static String _clamp(String value, int max) {
    final trimmed = value.trim();
    return trimmed.length <= max ? trimmed : trimmed.substring(0, max);
  }

  /// 规范化脚本作者声明的版本号，缺失或空白记为 [unknownScriptVersion]。
  static String _normalizeVersion(String? declared) {
    if (declared == null) return unknownScriptVersion;
    final trimmed = declared.trim();
    return trimmed.isEmpty ? unknownScriptVersion : trimmed;
  }

  /// 校验脚本文件名为私有目录内的相对路径：非空、不以根或反斜杠开头、
  /// 无空段或 `.`、不含 `..` 逃逸且保留 `.js` 扩展名。
  static void _validateScriptFileName(String value) {
    if (value.isEmpty) {
      throw FormatException('scriptFileName is required');
    }
    if (value.startsWith('/') || value.startsWith(r'\')) {
      throw FormatException(
        'scriptFileName must be relative to the private dir',
      );
    }
    if (value.contains(r'\')) {
      throw FormatException('scriptFileName must not contain backslashes');
    }
    final segments = value.split('/');
    if (segments.any((segment) => segment.isEmpty || segment == '.')) {
      throw FormatException('scriptFileName has an empty path segment');
    }
    if (segments.contains('..')) {
      throw FormatException('scriptFileName must not escape the private dir');
    }
    if (!segments.last.endsWith('.js')) {
      throw FormatException('scriptFileName must keep the .js extension');
    }
  }

  /// 返回应用给定字段的可变副本；[clearActivatedAt]、[clearError] 用于显式清空
  /// 对应可空字段，身份字段（ID、哈希、文件名、导入信息）保持不变。
  SourceRecord copyWith({
    String? displayName,
    String? scriptVersion,
    SourceRuntimeStatus? runtimeStatus,
    Map<SourceCode, SourceCapability>? capabilities,
    int? runtimeGeneration,
    DateTime? activatedAt,
    DateTime? lastCheckedAt,
    AppError? error,
    bool clearActivatedAt = false,
    bool clearError = false,
  }) => SourceRecord(
    id: id,
    displayName: displayName ?? this.displayName,
    scriptVersion: scriptVersion ?? this.scriptVersion,
    scriptSha256: scriptSha256,
    scriptFileName: scriptFileName,
    importType: importType,
    importedAt: importedAt,
    runtimeStatus: runtimeStatus ?? this.runtimeStatus,
    capabilities: capabilities ?? this.capabilities,
    runtimeGeneration: runtimeGeneration ?? this.runtimeGeneration,
    activatedAt: clearActivatedAt ? null : (activatedAt ?? this.activatedAt),
    lastCheckedAt: lastCheckedAt ?? this.lastCheckedAt,
    error: clearError ? null : (error ?? this.error),
  );

  /// 进程重启后从数据库恢复。
  ///
  /// 数据库里的 `ready` 只证明上一代次握手成功，不证明当前进程还能解析；
  /// 恢复时必须降级为 `imported`、清空能力并撤销激活时间，等待重新握手。
  SourceRecord demotedForProcessRestart() {
    if (runtimeStatus == SourceRuntimeStatus.imported && capabilities.isEmpty) {
      return this;
    }
    return SourceRecord(
      id: id,
      displayName: displayName,
      scriptVersion: scriptVersion,
      scriptSha256: scriptSha256,
      scriptFileName: scriptFileName,
      importType: importType,
      importedAt: importedAt,
      runtimeStatus: runtimeStatus == SourceRuntimeStatus.failed
          ? SourceRuntimeStatus.failed
          : SourceRuntimeStatus.imported,
      capabilities: const {},
      runtimeGeneration: runtimeGeneration,
      lastCheckedAt: lastCheckedAt,
      error: error,
    );
  }

  /// 脚本记录以本机 UUID [id] 为唯一身份进行比较。
  @override
  bool operator ==(Object other) => other is SourceRecord && other.id == id;

  /// 基于 [id] 计算哈希，与 [==] 一致。
  @override
  int get hashCode => id.hashCode;

  /// 输出含 ID、展示名、哈希前缀、状态与代次的简要文本。
  @override
  String toString() =>
      'SourceRecord(${id.value}, $displayName, sha256=${scriptSha256.substring(0, 8)}, '
      '${runtimeStatus.name}, gen=$runtimeGeneration)';
}
