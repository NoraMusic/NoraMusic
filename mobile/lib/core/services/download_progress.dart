import 'dart:async';

/// 下载所处阶段：传输中、校验中、安装中。
enum DownloadPhase { transferring, verifying, installing }

/// 已下载字节数与速率的瞬时快照，与具体下载的 UI 解耦。
class DownloadProgress {
  /// 创建一份进度快照。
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

  /// 按当前速率估算的剩余时间；非传输阶段或速率未知时返回 null。
  Duration? get remaining {
    if (phase != DownloadPhase.transferring || bytesPerSecond <= 0) return null;
    return Duration(
      seconds: ((totalBytes - receivedBytes).clamp(0, totalBytes) /
              bytesPerSecond)
          .ceil(),
    );
  }

  /// 「已接收 / 总量」的字节数文案。
  String get sizeLabel =>
      '${formatDownloadBytes(receivedBytes)} / ${formatDownloadBytes(totalBytes)}';
  /// 当前下载速率文案（字节/秒）。
  String get speedLabel => '${formatDownloadBytes(bytesPerSecond)}/s';
  /// 剩余时间或阶段状态文案，供下载进度 UI 直接展示。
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

/// 把字节数格式化为 B/KB/MB/GB 可读文本。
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

/// 下载进度回调签名，接收最新一份进度快照。
typedef DownloadProgressCallback = void Function(DownloadProgress progress);

/// 进度跟踪器：每秒最多对外发布两次，并按最近 3 秒的采样计算平均速率，
/// 连接停滞时速率会自然回落到零；断点续传的已有字节不计入新传输量，
/// 回退重发请求后会重新开始速率采样。
class DownloadProgressTracker {
  /// 创建跟踪器，totalBytes 为下载总量，onProgress 为可选的进度回调。
  DownloadProgressTracker(this.totalBytes, this.onProgress);

  final int totalBytes;
  final DownloadProgressCallback? onProgress;
  final _clock = Stopwatch();
  final _samples = <({int micros, int bytes})>[];
  Timer? _timer;
  int _received = 0;
  DownloadPhase _phase = DownloadPhase.transferring;

  /// 重置计时与采样并立即发布一次进度；receivedBytes 为断点续传的已有字节。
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

  /// 记录最新累计下载字节数，实际发布由周期定时器驱动。
  void update(int receivedBytes) {
    _received = receivedBytes.clamp(0, totalBytes).toInt();
  }

  /// 切换下载阶段：停止周期发布，并按新阶段立即发布一份快照。
  void setPhase(DownloadPhase phase) {
    _timer?.cancel();
    _phase = phase;
    _emit();
  }

  /// 裁剪滚动窗口外的采样点，按窗口均值计算速率并对外发布进度。
  void _emit() {
    final now = _clock.elapsedMicroseconds;
    // 保留一个落在 3 秒滚动窗口边界上（或刚越过）的采样点作为速率基准。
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

  /// 停止周期定时器与计时器，结束进度跟踪。
  void dispose() {
    _timer?.cancel();
    _clock.stop();
  }
}
