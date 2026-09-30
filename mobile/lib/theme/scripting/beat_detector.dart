import 'dart:collection';
import 'dart:math' as math;
import 'dart:typed_data';

/// 节拍检测器
///
/// 基于能量包络分析检测音频中的节拍
class BeatDetector {
  BeatDetector({
    this.historySize = 43, // ~1秒历史（假设 23ms 更新间隔）
    this.threshold = 1.5, // 阈值系数
    this.minTimeBetweenBeats = 0.3, // 最小节拍间隔（秒）
  });

  final int historySize;
  final double threshold;
  final double minTimeBetweenBeats;

  final Queue<double> _energyHistory = Queue();
  DateTime? _lastBeatTime;

  /// 检测当前帧是否有节拍
  ///
  /// [currentEnergy] 当前帧的能量值
  /// 返回 (isDetected, intensity)
  (bool, double) detectBeat(double currentEnergy) {
    // 添加到历史
    _energyHistory.add(currentEnergy);
    if (_energyHistory.length > historySize) {
      _energyHistory.removeFirst();
    }

    // 需要足够的历史数据
    if (_energyHistory.length < historySize ~/ 2) {
      return (false, 0.0);
    }

    // 检查时间间隔
    final now = DateTime.now();
    if (_lastBeatTime != null) {
      final timeSinceLastBeat =
          now.difference(_lastBeatTime!).inMilliseconds / 1000.0;
      if (timeSinceLastBeat < minTimeBetweenBeats) {
        return (false, 0.0);
      }
    }

    // 计算平均值和方差
    final average = _calculateAverage();
    final variance = _calculateVariance(average);

    // 动态阈值：平均值 + 阈值系数 * 方差
    final dynamicThreshold = average + threshold * variance;

    // 检测节拍
    if (currentEnergy > dynamicThreshold) {
      _lastBeatTime = now;

      // 计算强度（相对于阈值）
      final intensity = ((currentEnergy - dynamicThreshold) / dynamicThreshold)
          .clamp(0.0, 1.0);

      return (true, intensity);
    }

    return (false, 0.0);
  }

  /// 从频谱计算能量
  ///
  /// 主要关注低频能量（bass）
  double calculateEnergy(Float32List spectrum) {
    if (spectrum.isEmpty) return 0.0;

    // 只取前 20% 的频段（低频）
    final lowFreqCount = (spectrum.length * 0.2).ceil();
    double sum = 0.0;

    for (int i = 0; i < lowFreqCount; i++) {
      sum += spectrum[i] * spectrum[i]; // 能量 = 幅度平方
    }

    return math.sqrt(sum / lowFreqCount);
  }

  /// 计算平均能量
  double _calculateAverage() {
    if (_energyHistory.isEmpty) return 0.0;

    double sum = 0.0;
    for (final energy in _energyHistory) {
      sum += energy;
    }

    return sum / _energyHistory.length;
  }

  /// 计算能量方差
  double _calculateVariance(double average) {
    if (_energyHistory.isEmpty) return 0.0;

    double sum = 0.0;
    for (final energy in _energyHistory) {
      final diff = energy - average;
      sum += diff * diff;
    }

    return math.sqrt(sum / _energyHistory.length);
  }

  /// 重置检测器状态
  void reset() {
    _energyHistory.clear();
    _lastBeatTime = null;
  }

  /// 获取当前平均能量
  double get averageEnergy =>
      _energyHistory.isEmpty ? 0.0 : _calculateAverage();

  /// 获取距离上次节拍的时间（秒）
  double? get timeSinceLastBeat {
    if (_lastBeatTime == null) return null;
    return DateTime.now().difference(_lastBeatTime!).inMilliseconds / 1000.0;
  }
}

/// BPM 估计器
///
/// 根据检测到的节拍估算歌曲的 BPM（每分钟节拍数）
class BPMEstimator {
  BPMEstimator({
    this.minBeatsForEstimate = 4,
    this.maxBeatHistory = 16,
  });

  final int minBeatsForEstimate;
  final int maxBeatHistory;

  final Queue<DateTime> _beatTimes = Queue();

  /// 记录一次节拍
  void recordBeat() {
    _beatTimes.add(DateTime.now());

    // 限制历史大小
    if (_beatTimes.length > maxBeatHistory) {
      _beatTimes.removeFirst();
    }
  }

  /// 估算 BPM
  ///
  /// 返回 null 如果节拍数不足
  double? estimateBPM() {
    if (_beatTimes.length < minBeatsForEstimate) {
      return null;
    }

    // 计算所有相邻节拍的时间间隔
    final intervals = <double>[];
    for (int i = 1; i < _beatTimes.length; i++) {
      final interval =
          _beatTimes.elementAt(i).difference(_beatTimes.elementAt(i - 1));
      final seconds = interval.inMilliseconds / 1000.0;

      // 过滤异常值（太快或太慢）
      if (seconds > 0.3 && seconds < 2.0) {
        intervals.add(seconds);
      }
    }

    if (intervals.isEmpty) {
      return null;
    }

    // 计算平均间隔
    double sum = 0.0;
    for (final interval in intervals) {
      sum += interval;
    }
    final avgInterval = sum / intervals.length;

    // 转换为 BPM
    final bpm = 60.0 / avgInterval;

    // 合理范围检查（60-180 BPM）
    if (bpm < 60.0 || bpm > 180.0) {
      return null;
    }

    return bpm;
  }

  /// 获取当前节拍间隔的方差（用于判断稳定性）
  double? getVariance() {
    if (_beatTimes.length < minBeatsForEstimate) {
      return null;
    }

    final intervals = <double>[];
    for (int i = 1; i < _beatTimes.length; i++) {
      final interval =
          _beatTimes.elementAt(i).difference(_beatTimes.elementAt(i - 1));
      intervals.add(interval.inMilliseconds / 1000.0);
    }

    if (intervals.isEmpty) {
      return null;
    }

    // 计算平均值
    double sum = 0.0;
    for (final interval in intervals) {
      sum += interval;
    }
    final avg = sum / intervals.length;

    // 计算方差
    double varianceSum = 0.0;
    for (final interval in intervals) {
      final diff = interval - avg;
      varianceSum += diff * diff;
    }

    return math.sqrt(varianceSum / intervals.length);
  }

  /// 判断节拍是否稳定
  ///
  /// 方差小于 0.1 秒认为稳定
  bool get isStable {
    final variance = getVariance();
    return variance != null && variance < 0.1;
  }

  /// 重置估计器
  void reset() {
    _beatTimes.clear();
  }

  /// 获取记录的节拍数
  int get beatCount => _beatTimes.length;
}

/// 综合音频分析器
///
/// 集成节拍检测和 BPM 估计
class AudioAnalyzer {
  AudioAnalyzer({
    BeatDetector? beatDetector,
    BPMEstimator? bpmEstimator,
  })  : beatDetector = beatDetector ?? BeatDetector(),
        bpmEstimator = bpmEstimator ?? BPMEstimator();

  final BeatDetector beatDetector;
  final BPMEstimator bpmEstimator;

  /// 分析当前帧
  ///
  /// [spectrum] 频谱数据
  /// 返回 (beatDetected, beatIntensity, estimatedBPM)
  (bool, double, double?) analyze(Float32List spectrum) {
    // 计算能量
    final energy = beatDetector.calculateEnergy(spectrum);

    // 检测节拍
    final (beatDetected, intensity) = beatDetector.detectBeat(energy);

    // 记录节拍
    if (beatDetected) {
      bpmEstimator.recordBeat();
    }

    // 估算 BPM
    final bpm = bpmEstimator.estimateBPM();

    return (beatDetected, intensity, bpm);
  }

  /// 重置分析器
  void reset() {
    beatDetector.reset();
    bpmEstimator.reset();
  }

  /// 获取分析统计信息
  Map<String, dynamic> getStats() {
    return {
      'averageEnergy': beatDetector.averageEnergy,
      'timeSinceLastBeat': beatDetector.timeSinceLastBeat,
      'beatCount': bpmEstimator.beatCount,
      'isStable': bpmEstimator.isStable,
      'variance': bpmEstimator.getVariance(),
      'estimatedBPM': bpmEstimator.estimateBPM(),
    };
  }
}
