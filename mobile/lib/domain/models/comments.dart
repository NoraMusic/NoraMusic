import 'package:noramusic/domain/models/song_key.dart';

/// 评论区排序方式：热门优先或最新优先。
enum CommentSort { hot, newest }

/// 单条评论的回复。
final class CommentReply {
  /// 创建一个评论回复。
  const CommentReply({
    required this.id,
    required this.userName,
    required this.text,
    required this.time,
    this.likes = 0,
  });

  final String id;
  final String userName;
  final String text;
  final String time;
  final int likes;
}

/// 曲目的单条评论（含其回复列表）。
final class CommentItem {
  /// 创建一条评论。
  const CommentItem({
    required this.id,
    required this.userName,
    required this.text,
    required this.time,
    this.likes = 0,
    this.replies = const [],
  });

  final String id;
  final String userName;
  final String text;
  final String time;
  final int likes;
  final List<CommentReply> replies;
}

/// 某曲目一次抓取到的完整评论文档（评论列表、总数、排序与抓取时间）。
final class CommentsDocument {
  /// 创建评论文档；[total] 不可为负，[fetchedAt] 必须为 UTC 时间。
  CommentsDocument({
    required this.trackKey,
    required List<CommentItem> items,
    required this.total,
    required this.sort,
    required DateTime fetchedAt,
  }) : items = List.unmodifiable(items),
       fetchedAt = _utc(fetchedAt) {
    if (total < 0) throw FormatException('Comment total must not be negative');
  }

  final SongKey trackKey;
  final List<CommentItem> items;
  final int total;
  final CommentSort sort;
  final DateTime fetchedAt;

  /// 校验时间戳为 UTC，否则抛出格式异常。
  static DateTime _utc(DateTime value) {
    if (!value.isUtc) throw FormatException('fetchedAt must be UTC');
    return value;
  }
}
