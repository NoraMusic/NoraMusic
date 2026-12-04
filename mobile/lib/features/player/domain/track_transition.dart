import 'dart:math' as math;

/// 本机切歌过渡方式。交叉淡化仅用于已准备好的本地音频。
enum TrackTransitionMode { shortFade, adaptive, fixedThreeSeconds }

/// 过渡时长使用实际播放时间，起点使用下一首的媒体时间。
final class TrackTransitionPlan {
  const TrackTransitionPlan(this.overlap, {this.incomingStart = Duration.zero});

  static const fixed = TrackTransitionPlan(Duration(seconds: 3));
  static const frame = Duration(milliseconds: 100);
  static const analysisWindow = Duration(seconds: 12);

  final Duration overlap;
  final Duration incomingStart;

  /// 每个值为 100ms PCM 窗口的线性 RMS。跳过很低电平的连续片头，
  /// 保留起音前一帧，并根据两个边缘的电平限制重叠长度。
  static TrackTransitionPlan fromEdges(List<double> tail, List<double> head) {
    var silentFrames = 0;
    for (final level in head) {
      if (level > 0.0008 || silentFrames == 11) break;
      silentFrames++;
    }
    final trimFrames =
        silentFrames >= 3 &&
            head.skip(silentFrames).any((level) => level > 0.0008)
        ? silentFrames - 1
        : 0;
    final outgoing = _level(tail.skip(math.max(0, tail.length - 24)));
    final incoming = _level(head.skip(trimFrames).take(24));
    final softer = math.min(outgoing, incoming);
    final louder = math.max(outgoing, incoming);
    final milliseconds = switch ((softer, louder)) {
      (>= 0.09, _) => 650,
      (>= 0.045, _) => 1400,
      (_, >= 0.06) => 2600,
      _ => 1800,
    };
    return TrackTransitionPlan(
      Duration(milliseconds: milliseconds),
      incomingStart: frame * trimFrames,
    );
  }

  static double _level(Iterable<double> levels) {
    var count = 0;
    var energy = 0.0;
    for (final level in levels) {
      energy += level * level;
      count++;
    }
    return count == 0 ? 0 : math.sqrt(energy / count);
  }
}
