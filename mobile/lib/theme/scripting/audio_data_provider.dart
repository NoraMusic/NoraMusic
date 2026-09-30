import 'dart:typed_data';

import 'package:flutter/foundation.dart';

/// 音频数据提供者
///
/// 提供实时音频分析数据，用于音频可视化和响应式主题效果。
/// 所有方法都是线程安全的，可以在任意线程调用。
abstract class AudioDataProvider {
  // ========== 频谱数据 ==========

  /// 获取当前音频的频谱数据（FFT 结果）
  ///
  /// [fftSize] FFT 大小，必须是 2 的幂次（64, 128, 256, 512, 1024, 2048）
  /// 返回归一化的频谱数据（0.0 - 1.0），数组长度为 fftSize / 2
  ///
  /// 示例：
  /// ```dart
  /// final spectrum = audio.getSpectrum(fftSize: 512);
  /// // spectrum.length == 256
  /// // spectrum[0] 是最低频，spectrum[255] 是最高频
  /// ```
  Float32List getSpectrum({int fftSize = 512});

  /// 获取当前音频的波形数据
  ///
  /// [sampleCount] 采样点数量
  /// 返回归一化的波形数据（-1.0 - 1.0）
  Float32List getWaveform({int sampleCount = 256});

  // ========== 频率范围能量 ==========

  /// 获取特定频率范围的平均能量
  ///
  /// [freqStart] 起始频率（Hz）
  /// [freqEnd] 结束频率（Hz）
  /// 返回归一化的平均能量（0.0 - 1.0）
  ///
  /// 示例：
  /// ```dart
  /// final bassEnergy = audio.averageInRange(20, 250);  // 低音
  /// final midEnergy = audio.averageInRange(250, 4000); // 中音
  /// ```
  double averageInRange(int freqStart, int freqEnd);

  /// 低音能量（20-250 Hz）
  ///
  /// 归一化值（0.0 - 1.0）
  /// 适合用于驱动低音响应的动画效果
  double get bass;

  /// 中音能量（250-4000 Hz）
  ///
  /// 归一化值（0.0 - 1.0）
  /// 适合用于人声响应的效果
  double get mid;

  /// 高音能量（4000-20000 Hz）
  ///
  /// 归一化值（0.0 - 1.0）
  /// 适合用于高音响应的闪烁效果
  double get treble;

  // ========== 整体音量 ==========

  /// 当前音量（RMS）
  ///
  /// 归一化值（0.0 - 1.0）
  /// 表示整体音量大小，不区分频率
  double get volume;

  /// 峰值音量
  ///
  /// 归一化值（0.0 - 1.0）
  /// 瞬时峰值，响应速度更快
  double get peakVolume;

  // ========== 节拍检测 ==========

  /// 是否检测到节拍
  ///
  /// 基于低音能量的突变检测
  /// 可用于触发节拍同步的动画
  bool get beatDetected;

  /// 节拍事件流
  ///
  /// 每次检测到节拍时发出事件
  /// 事件包含节拍的强度和时间戳
  Stream<Beat> get onBeat;

  /// 当前 BPM（每分钟节拍数）
  ///
  /// 如果无法检测则返回 null
  double? get bpm;

  // ========== 频谱更新流 ==========

  /// 频谱数据更新流
  ///
  /// 每次频谱数据更新时发出新的数据
  /// 可用于实时可视化
  Stream<Float32List> get onSpectrumUpdate;

  /// 波形数据更新流
  Stream<Float32List> get onWaveformUpdate;
}

/// 节拍事件
class Beat {
  const Beat({
    required this.timestamp,
    required this.intensity,
  });

  /// 节拍发生的时间戳
  final DateTime timestamp;

  /// 节拍强度（0.0 - 1.0）
  final double intensity;

  @override
  String toString() => 'Beat(timestamp: $timestamp, intensity: $intensity)';
}

/// 音频数据提供者的空实现
///
/// 当没有音频播放或音频分析不可用时使用
class NullAudioDataProvider implements AudioDataProvider {
  const NullAudioDataProvider();

  static final Float32List _emptySpectrum = Float32List(256);

  @override
  Float32List getSpectrum({int fftSize = 512}) => _emptySpectrum;

  @override
  Float32List getWaveform({int sampleCount = 256}) =>
      Float32List(sampleCount);

  @override
  double averageInRange(int freqStart, int freqEnd) => 0.0;

  @override
  double get bass => 0.0;

  @override
  double get mid => 0.0;

  @override
  double get treble => 0.0;

  @override
  double get volume => 0.0;

  @override
  double get peakVolume => 0.0;

  @override
  bool get beatDetected => false;

  @override
  Stream<Beat> get onBeat => const Stream.empty();

  @override
  double? get bpm => null;

  @override
  Stream<Float32List> get onSpectrumUpdate => const Stream.empty();

  @override
  Stream<Float32List> get onWaveformUpdate => const Stream.empty();
}
