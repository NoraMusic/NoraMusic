import 'package:noramusic/domain/models/song_key.dart';

enum CommentSort { hot, newest }

final class CommentReply {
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

final class CommentItem {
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

final class CommentsDocument {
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

  static DateTime _utc(DateTime value) {
    if (!value.isUtc) throw FormatException('fetchedAt must be UTC');
    return value;
  }
}
