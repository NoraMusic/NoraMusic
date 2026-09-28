final class SourceCode {
  SourceCode(String value) : value = _validate(value);

  const SourceCode._(this.value);

  static const kw = SourceCode._('kw');
  static const local = SourceCode._('local');

  final String value;

  static String _validate(String value) {
    if (!RegExp(r'^[a-z0-9_-]{1,32}$').hasMatch(value)) {
      throw FormatException('Invalid source code');
    }
    return value;
  }

  @override
  bool operator ==(Object other) => other is SourceCode && other.value == value;

  @override
  int get hashCode => value.hashCode;

  @override
  String toString() => value;
}

final class SongKey {
  SongKey({required this.sourceCode, required this.remoteSongId}) {
    if (remoteSongId.trim().isEmpty) {
      throw FormatException('Remote song ID is required');
    }
  }

  final SourceCode sourceCode;
  final String remoteSongId;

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

  @override
  String toString() =>
      '${sourceCode.value}:${Uri.encodeComponent(remoteSongId)}';

  @override
  bool operator ==(Object other) =>
      other is SongKey &&
      other.sourceCode == sourceCode &&
      other.remoteSongId == remoteSongId;

  @override
  int get hashCode => Object.hash(sourceCode, remoteSongId);
}

final class SourceScriptId {
  SourceScriptId(String value) : value = _validate(value);

  final String value;

  static String _validate(String value) {
    if (!RegExp(
      r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
    ).hasMatch(value)) {
      throw FormatException('Invalid script UUID');
    }
    return value;
  }

  @override
  bool operator ==(Object other) =>
      other is SourceScriptId && other.value == value;

  @override
  int get hashCode => value.hashCode;

  @override
  String toString() => value;
}
