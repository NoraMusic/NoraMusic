import 'package:noramusic/domain/models/song_key.dart';

/// 单行歌词时间轴。无歌词、加载失败、权限限制和解析失败必须使用不同状态，
/// 不能用空文档混为一谈。
final class LyricLine {
  /// 创建一行歌词；[start] 不可为负，[end] 若给出不得早于 [start]。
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

  /// 按起始、结束时间与文本逐字段比较歌词行是否相等。
  @override
  bool operator ==(Object other) =>
      other is LyricLine &&
      other.start == start &&
      other.end == end &&
      other.text == text;

  /// 基于起始、结束时间与文本计算哈希值，与 [==] 保持一致。
  @override
  int get hashCode => Object.hash(start, end, text);
}

/// 某曲目的完整歌词文档：原文、译文、音译三套时间轴行及其来源与抓取时间。
final class LyricsDocument {
  /// 创建歌词文档；各时间轴须按 [LyricLine.start] 升序排列，[fetchedAt] 须为 UTC。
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

  /// 校验时间为 UTC，否则抛出格式异常。
  static DateTime _requireUtc(DateTime value) {
    if (!value.isUtc) throw FormatException('fetchedAt must be UTC');
    return value;
  }

  /// 校验歌词行按起始时间升序排列，否则按 [field] 抛出格式异常。
  static void _requireOrdered(List<LyricLine> value, String field) {
    for (var i = 1; i < value.length; i++) {
      if (value[i].start < value[i - 1].start) {
        throw FormatException('$field must be ordered by start');
      }
    }
  }
}
