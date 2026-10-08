import 'dart:async';

enum DownloadPhase { transferring, verifying, installing }

/// A snapshot of bytes transferred, independent of the download's UI.
class DownloadProgress {
  const DownloadProgress({
    required this.receivedBytes,
    required this.totalBytes,
    this.bytesPerSecond = 0,
    this.phase = DownloadPhase.transferring,
  });

  final int receivedBytes;
  final int totalBytes;
  final double bytesPerSecond;
  final DownloadPhase phase;

  Duration? get remaining {
    if (phase != DownloadPhase.transferring || bytesPerSecond <= 0) return null;
    return Duration(
      seconds: ((totalBytes - receivedBytes).clamp(0, totalBytes) /
              bytesPerSecond)
          .ceil(),
    );
  }

  String get sizeLabel =>
      '${formatDownloadBytes(receivedBytes)} / ${formatDownloadBytes(totalBytes)}';
  String get speedLabel => '${formatDownloadBytes(bytesPerSecond)}/s';
  String get timeLabel {
    if (phase == DownloadPhase.verifying) return '正在校验文件…';
    if (phase == DownloadPhase.installing) return '正在安装…';
    if (receivedBytes >= totalBytes) return '下载完成，正在处理…';
    final duration = remaining;
    if (duration == null) {
      return receivedBytes == 0 ? '正在连接，剩余时间待估算' : '等待数据，剩余时间待估算';
    }
    final seconds = duration.inSeconds;
    if (seconds < 60) return '预计剩余 $seconds 秒';
    if (seconds < 3600) {
      return '预计剩余 ${seconds ~/ 60} 分 ${seconds % 60} 秒';
    }
    return '预计剩余 ${seconds ~/ 3600} 小时 ${(seconds % 3600) ~/ 60} 分';
  }
}

String formatDownloadBytes(num bytes) {
  var value = bytes.toDouble();
  const units = ['B', 'KB', 'MB', 'GB'];
  var unit = 0;
  while (value >= 1024 && unit < units.length - 1) {
    value /= 1024;
    unit++;
  }
  return '${value.toStringAsFixed(unit == 0 ? 0 : 2)} ${units[unit]}';
}

typedef DownloadProgressCallback = void Function(DownloadProgress progress);

/// Publishes at most twice per second and samples the last three seconds, so
/// speed drops to zero when a connection stalls. Resumed bytes don't count as
/// newly transferred bytes; a fallback request starts a fresh speed sample.
class DownloadProgressTracker {
  DownloadProgressTracker(this.totalBytes, this.onProgress);

  final int totalBytes;
  final DownloadProgressCallback? onProgress;
  final _clock = Stopwatch();
  final _samples = <({int micros, int bytes})>[];
  Timer? _timer;
  int _received = 0;
  DownloadPhase _phase = DownloadPhase.transferring;

  void restart({int receivedBytes = 0}) {
    _timer?.cancel();
    _received = receivedBytes.clamp(0, totalBytes).toInt();
    _phase = DownloadPhase.transferring;
    _clock.reset();
    _clock.start();
    _samples
      ..clear()
      ..add((micros: 0, bytes: _received));
    _emit();
    if (onProgress != null) {
      _timer = Timer.periodic(const Duration(milliseconds: 500), (_) => _emit());
    }
  }

  void update(int receivedBytes) {
    _received = receivedBytes.clamp(0, totalBytes).toInt();
  }

  void setPhase(DownloadPhase phase) {
    _timer?.cancel();
    _phase = phase;
    _emit();
  }

  void _emit() {
    final now = _clock.elapsedMicroseconds;
    // Keep one sample at or just before the rolling window boundary.
    while (_samples.length > 1 && _samples[1].micros <= now - 3000000) {
      _samples.removeAt(0);
    }
    final first = _samples.first;
    final elapsed = now - first.micros;
    final speed = elapsed > 0 && _phase == DownloadPhase.transferring
        ? (_received - first.bytes) * 1000000 / elapsed
        : 0.0;
    _samples.add((micros: now, bytes: _received));
    onProgress?.call(DownloadProgress(
      receivedBytes: _received,
      totalBytes: totalBytes,
      bytesPerSecond: speed.clamp(0, double.infinity).toDouble(),
      phase: _phase,
    ));
  }

  void dispose() {
    _timer?.cancel();
    _clock.stop();
  }
}
