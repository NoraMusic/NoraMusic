import 'package:flutter/material.dart';
import 'package:noramusic/domain/models/track.dart';

/// 播放页 UI 使用的规范化队列项。
///
/// 曲库来源与本地来源的曲目都以 [Track] 表示;该投影让队列展示层与
/// 仓储模型解耦,同时在可用时保留原始曲库条目。
final class PlaybackQueueItem {
  /// 构造队列项;[catalogTrack] 为该曲在曲库中的原始条目,可为空。
  const PlaybackQueueItem({required this.track, this.catalogTrack});

  final Track track;
  final Track? catalogTrack;

  /// 队列项稳定标识,取自曲目键。
  String get id => track.key.toString();
  /// 歌曲标题。
  String get title => track.title;
  /// 多位艺术家以顿号拼接。
  String get artist => track.artists.map((item) => item.name).join('、');
  /// 专辑名,无专辑时为 null。
  String? get album => track.album?.title;
  /// 来源展示文案。
  String get source => track.sourceLabel;
  /// 封面缺失时的兜底渐变。
  List<Color> get coverGradient => const [Color(0xFF475569), Color(0xFF0EA5E9)];
  /// 曲目时长,缺失时为零。
  Duration get duration => track.duration ?? Duration.zero;
  /// 时长按 m:ss 格式化。
  String get durationText {
    final total = duration.inSeconds;
    return '${total ~/ 60}:${(total % 60).toString().padLeft(2, '0')}';
  }

  /// 标题首字符,用于封面占位头像。
  String get firstChar => title.isEmpty ? '?' : title.characters.first;
}
