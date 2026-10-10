import 'package:noramusic/domain/models/comments.dart';
import 'package:noramusic/domain/models/lyrics.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';

/// 跨平台歌词构建工具：把各适配器取到的 LRC 原文统一解析为 LyricsDocument。
final class CatalogLyrics {
  /// 用主歌词（可选译文/音译）构建歌词文档；主歌词解析为空时返回 null 表示无词。
  static LyricsDocument? document({
    required Track track,
    required SourceCode source,
    required DateTime fetchedAt,
    required String primary,
    String? translated,
    String? romanized,
  }) {
    final lines = parse(primary);
    if (lines.isEmpty) return null;
    return LyricsDocument(
      trackKey: track.key,
      lines: lines,
      translatedLines: parse(translated ?? ''),
      romanizedLines: parse(romanized ?? ''),
      sourceCode: source,
      fetchedAt: fetchedAt.toUtc(),
    );
  }

  /// 解析 LRC 文本：处理 [offset:] 偏移、一行多个时间标签、卡拉OK 内联时间戳的剔除，
  /// 并按开始时间排序；无时间标签的行被丢弃，空文本行不产生条目。
  static List<LyricLine> parse(String raw) {
    if (raw.trim().isEmpty) return const [];
    final lines = <LyricLine>[];
    var offsetMs = 0;
    final normalized = raw
        .replaceAll('\uFEFF', '')
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n');
    final offset = RegExp(
      r'^\s*\[offset\s*:\s*(-?\d+)\]\s*$',
      caseSensitive: false,
      multiLine: true,
    ).firstMatch(normalized);
    if (offset != null) offsetMs = int.tryParse(offset.group(1)!) ?? 0;

    final timestamp = RegExp(r'\[(\d{1,3}):(\d{2})(?:[.:](\d{1,3}))?\]');
    for (final rawLine in normalized.split('\n')) {
      final matches = timestamp.allMatches(rawLine).toList();
      if (matches.isEmpty) continue;
      final text = rawLine
          .replaceAll(timestamp, '')
          .replaceAll(RegExp(r'<\d+(?:,\d+){1,2}>'), '')
          .replaceAll(RegExp(r'\(\d+(?:,\d+){1,2}\)'), '')
          .trim();
      if (text.isEmpty) continue;
      for (final match in matches) {
        final minute = int.parse(match.group(1)!);
        final second = int.parse(match.group(2)!);
        final fraction = match.group(3);
        final milliseconds = switch (fraction?.length) {
          1 => int.parse(fraction!) * 100,
          2 => int.parse(fraction!) * 10,
          3 => int.parse(fraction!),
          _ => 0,
        };
        final total = (minute * 60 + second) * 1000 + milliseconds + offsetMs;
        lines.add(
          LyricLine(
            start: Duration(milliseconds: total < 0 ? 0 : total),
            text: text,
          ),
        );
      }
    }
    lines.sort((a, b) => a.start.compareTo(b.start));
    return List.unmodifiable(lines);
  }
}

/// 跨平台评论构建工具：把各适配器映射好的评论条目组装为 CommentsDocument。
final class CatalogComments {
  /// 组装评论文档；负数总数归零，抓取时间统一转 UTC。
  static CommentsDocument document({
    required Track track,
    required SourceCode source,
    required CommentSort sort,
    required DateTime fetchedAt,
    required List<CommentItem> items,
    required int total,
  }) => CommentsDocument(
    trackKey: track.key,
    items: items,
    total: total < 0 ? 0 : total,
    sort: sort,
    fetchedAt: fetchedAt.toUtc(),
  );
}
