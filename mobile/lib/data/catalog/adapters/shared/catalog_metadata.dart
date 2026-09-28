import 'package:noramusic/domain/models/comments.dart';
import 'package:noramusic/domain/models/lyrics.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';

final class CatalogLyrics {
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

final class CatalogComments {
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
