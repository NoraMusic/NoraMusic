/// 音源编码：平台/本地等来源的稳定短标识，格式受限且不可为空。
final class SourceCode {
  /// 从字符串创建并校验音源编码。
  SourceCode(String value) : value = _validate(value);

  /// 供常量实例使用的内部构造，跳过运行时校验。
  const SourceCode._(this.value);

  /// 内置：酷我音源。
  static const kw = SourceCode._('kw');

  /// 内置：汽水音源。
  static const qs = SourceCode._('qs');

  /// 内置：本地音源。
  static const local = SourceCode._('local');

  /// 内置测试目录。该来源的曲目仅参与本机曲库。
  static const demo = SourceCode._('demo');

  final String value;

  /// 校验编码仅含小写字母、数字、下划线或短横线，长度 1–32。
  static String _validate(String value) {
    if (!RegExp(r'^[a-z0-9_-]{1,32}$').hasMatch(value)) {
      throw FormatException('Invalid source code');
    }
    return value;
  }

  /// 按编码字符串比较音源是否相同。
  @override
  bool operator ==(Object other) => other is SourceCode && other.value == value;

  /// 基于编码字符串计算哈希，与 [==] 一致。
  @override
  int get hashCode => value.hashCode;

  /// 返回编码字符串本身。
  @override
  String toString() => value;
}

/// 曲目主键：音源编码与平台内远程歌曲 ID 的组合，全局唯一标识一首歌。
final class SongKey {
  /// 创建曲目主键；[remoteSongId] 去空格后不可为空。
  SongKey({required this.sourceCode, required this.remoteSongId}) {
    if (remoteSongId.trim().isEmpty) {
      throw FormatException('Remote song ID is required');
    }
  }

  final SourceCode sourceCode;
  final String remoteSongId;

  /// 从 `source:urlEncode(remoteId)` 形式的字符串解析曲目主键；
  /// 编码非规范化或格式非法时抛出格式异常。
  factory SongKey.parse(String encoded) {
    final separator = encoded.indexOf(':');
    if (separator <= 0) throw FormatException('Invalid song key');
    final source = SourceCode(encoded.substring(0, separator));
    final remote = encoded.substring(separator + 1);
    late final String decoded;
    try {
      decoded = Uri.decodeComponent(remote);
    } on ArgumentError {
      throw FormatException('Invalid song key encoding');
    }
    if (Uri.encodeComponent(decoded) != remote) {
      throw FormatException('Non-canonical song key');
    }
    return SongKey(sourceCode: source, remoteSongId: decoded);
  }

  /// 序列化为 `source:urlEncode(remoteId)` 的规范字符串。
  @override
  String toString() =>
      '${sourceCode.value}:${Uri.encodeComponent(remoteSongId)}';

  /// 按音源编码与远程 ID 比较曲目是否相同。
  @override
  bool operator ==(Object other) =>
      other is SongKey &&
      other.sourceCode == sourceCode &&
      other.remoteSongId == remoteSongId;

  /// 基于音源编码与远程 ID 计算哈希，与 [==] 一致。
  @override
  int get hashCode => Object.hash(sourceCode, remoteSongId);
}

/// 音源脚本 ID：导入的 LX 脚本的 UUID 标识，用于跨版本追踪同一脚本。
final class SourceScriptId {
  /// 从字符串创建并校验脚本 UUID。
  SourceScriptId(String value) : value = _validate(value);

  final String value;

  /// 校验值为标准小写 UUID 格式。
  static String _validate(String value) {
    if (!RegExp(
      r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
    ).hasMatch(value)) {
      throw FormatException('Invalid script UUID');
    }
    return value;
  }

  /// 按 UUID 字符串比较脚本 ID 是否相同。
  @override
  bool operator ==(Object other) =>
      other is SourceScriptId && other.value == value;

  /// 基于 UUID 字符串计算哈希，与 [==] 一致。
  @override
  int get hashCode => value.hashCode;

  /// 返回 UUID 字符串本身。
  @override
  String toString() => value;
}
