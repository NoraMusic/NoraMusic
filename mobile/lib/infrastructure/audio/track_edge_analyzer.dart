import 'package:flutter/services.dart';
import 'package:noramusic/features/player/domain/track_transition.dart';

/// 在原生后台线程读取本地文件的 PCM，跨通道仅返回 RMS 包络。
Future<List<double>?> analyzeTrackEdge(Uri uri, {required bool tail}) async {
  if (!uri.isScheme('file')) return null;
  try {
    final levels = await const MethodChannel('noramusic/audio_cache')
        .invokeListMethod<num>('analyzeEdge', {
          'path': uri.toFilePath(),
          'tail': tail,
          'windowMs': TrackTransitionPlan.analysisWindow.inMilliseconds,
          'frameMs': TrackTransitionPlan.frame.inMilliseconds,
        })
        .timeout(const Duration(seconds: 5));
    if (levels == null ||
        levels.isEmpty ||
        levels.any((level) => !level.isFinite || level < 0 || level > 1)) {
      return null;
    }
    return levels.map((level) => level.toDouble()).toList();
  } on Exception {
    return null;
  }
}
