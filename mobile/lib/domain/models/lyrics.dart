import 'package:noramusic/domain/models/song_key.dart';

/// 单行歌词时间轴。无歌词、加载失败、权限限制和解析失败必须使用不同状态，
/// 不能用空文档混为一谈。
final class LyricLine {
  LyricLine({required this.start, this.end, required this.text}) {
    if (start.isNegative) {
      throw FormatException('LyricLine start must not be negative');
    }
    if (end != null && end! < start) {
      throw FormatException('LyricLine end must not precede start');
    }
  }

  final Duration start;
  final Duration? end;
  final String text;

  @override
  bool operator ==(Object other) =>
      other is LyricLine &&
      other.start == start &&
      other.end == end &&
      other.text == text;

  @override
  int get hashCode => Object.hash(start, end, text);
}

final class LyricsDocument {
  LyricsDocument({
    required this.trackKey,
    required List<LyricLine> lines,
    List<LyricLine> translatedLines = const [],
    List<LyricLine> romanizedLines = const [],
    this.sourceCode,
    required DateTime fetchedAt,
  }) : lines = List.unmodifiable(lines),
       translatedLines = List.unmodifiable(translatedLines),
       romanizedLines = List.unmodifiable(romanizedLines),
       fetchedAt = _requireUtc(fetchedAt) {
    _requireOrdered(this.lines, 'lines');
    _requireOrdered(translatedLines, 'translatedLines');
    _requireOrdered(romanizedLines, 'romanizedLines');
  }

  final SongKey trackKey;
  final List<LyricLine> lines;
  final List<LyricLine> translatedLines;
  final List<LyricLine> romanizedLines;
  final SourceCode? sourceCode;
  final DateTime fetchedAt;

  static DateTime _requireUtc(DateTime value) {
    if (!value.isUtc) throw FormatException('fetchedAt must be UTC');
    return value;
  }

  static void _requireOrdered(List<LyricLine> value, String field) {
    for (var i = 1; i < value.length; i++) {
      if (value[i].start < value[i - 1].start) {
        throw FormatException('$field must be ordered by start');
      }
    }
  }
}
