import 'dart:math' as math;
import 'dart:typed_data';

import 'package:fft/fft.dart';
import 'package:complex/complex.dart';

/// 音频 FFT 处理器
///
/// 负责将 PCM 音频数据转换为频谱数据
class AudioFFTProcessor {
  AudioFFTProcessor({
    this.fftSize = 512,
    this.sampleRate = 44100,
  });

  final int fftSize;
  final int sampleRate;

  /// 窗函数缓存
  Float32List? _hanningWindow;

  /// 频谱历史（用于平滑）
  Float32List? _previousSpectrum;

  /// 处理 PCM 数据并返回归一化的频谱
  ///
  /// [pcmData] 原始 PCM 数据（时域）
  /// [smoothing] 平滑系数（0.0-1.0），默认 0.7
  /// 返回归一化的频谱数据（0.0-1.0）
  Float32List process(Float32List pcmData, {double smoothing = 0.7}) {
    // 确保数据长度匹配 FFT 大小
    if (pcmData.length < fftSize) {
      // 填充零
      final padded = Float32List(fftSize);
      padded.setRange(0, pcmData.length, pcmData);
      pcmData = padded;
    } else if (pcmData.length > fftSize) {
      // 截断
      pcmData = Float32List.sublistView(pcmData, 0, fftSize);
    }

    // 1. 应用汉宁窗
    final windowed = _applyHanningWindow(pcmData);

    // 2. 执行 FFT (使用 fft 0.5.1 的静态方法)
    final frequencyData = FFT.Transform(windowed.toList());

    // 3. 计算幅度谱
    final magnitude = _calculateMagnitude(frequencyData);

    // 4. 归一化
    final normalized = _normalize(magnitude);

    // 5. 平滑处理
    final smoothed = _smooth(normalized, smoothing);

    return smoothed;
  }

  /// 应用汉宁窗函数
  ///
  /// 汉宁窗可以减少频谱泄漏，改善频谱分析质量
  Float32List _applyHanningWindow(Float32List data) {
    // 生成或复用窗函数
    _hanningWindow ??= _generateHanningWindow(fftSize);

    final result = Float32List(data.length);
    for (int i = 0; i < data.length; i++) {
      result[i] = data[i] * _hanningWindow![i];
    }

    return result;
  }

  /// 生成汉宁窗
  Float32List _generateHanningWindow(int size) {
    final window = Float32List(size);
    for (int i = 0; i < size; i++) {
      window[i] = 0.5 * (1.0 - math.cos(2.0 * math.pi * i / (size - 1)));
    }
    return window;
  }

  /// 计算幅度谱
  ///
  /// 将复数形式的 FFT 结果转换为实数幅度
  Float32List _calculateMagnitude(List<Complex> frequencyData) {
    // 只取前一半（奈奎斯特频率以下）
    final halfSize = fftSize ~/ 2;
    final magnitude = Float32List(halfSize);

    for (int i = 0; i < halfSize && i < frequencyData.length; i++) {
      final complex = frequencyData[i];

      // 幅度 = sqrt(real^2 + imag^2)
      magnitude[i] = math.sqrt(
        complex.real * complex.real + complex.imaginary * complex.imaginary
      );
    }

    return magnitude;
  }

  /// 归一化频谱数据到 0.0-1.0 范围
  Float32List _normalize(Float32List magnitude) {
    // 找到最大值
    double maxValue = 0.0;
    for (final value in magnitude) {
      if (value > maxValue) {
        maxValue = value;
      }
    }

    // 避免除以零
    if (maxValue < 1e-10) {
      return Float32List(magnitude.length);
    }

    // 归一化
    final normalized = Float32List(magnitude.length);
    for (int i = 0; i < magnitude.length; i++) {
      normalized[i] = magnitude[i] / maxValue;
    }

    return normalized;
  }

  /// 平滑处理（时间域平滑）
  ///
  /// 使用指数移动平均减少抖动
  Float32List _smooth(Float32List current, double smoothing) {
    if (_previousSpectrum == null ||
        _previousSpectrum!.length != current.length) {
      _previousSpectrum = Float32List.fromList(current);
      return current;
    }

    final smoothed = Float32List(current.length);
    for (int i = 0; i < current.length; i++) {
      smoothed[i] = _previousSpectrum![i] * smoothing +
          current[i] * (1.0 - smoothing);
    }

    _previousSpectrum = smoothed;
    return smoothed;
  }

  /// 从频谱数据计算指定频率范围的平均能量
  ///
  /// [spectrum] 频谱数据
  /// [freqStart] 起始频率（Hz）
  /// [freqEnd] 结束频率（Hz）
  double calculateEnergyInRange(
    Float32List spectrum,
    double freqStart,
    double freqEnd,
  ) {
    // 计算频率对应的索引
    final binSize = sampleRate / (2 * fftSize);
    final startBin = (freqStart / binSize).floor().clamp(0, spectrum.length - 1);
    final endBin = (freqEnd / binSize).ceil().clamp(startBin, spectrum.length - 1);

    if (startBin >= endBin) {
      return 0.0;
    }

    // 计算平均值
    double sum = 0.0;
    for (int i = startBin; i <= endBin; i++) {
      sum += spectrum[i];
    }

    return sum / (endBin - startBin + 1);
  }

  /// 计算低音能量（20-250 Hz）
  double calculateBass(Float32List spectrum) {
    return calculateEnergyInRange(spectrum, 20.0, 250.0);
  }

  /// 计算中音能量（250-2000 Hz）
  double calculateMid(Float32List spectrum) {
    return calculateEnergyInRange(spectrum, 250.0, 2000.0);
  }

  /// 计算高音能量（2000-20000 Hz）
  double calculateTreble(Float32List spectrum) {
    return calculateEnergyInRange(spectrum, 2000.0, 20000.0);
  }

  /// 重新采样频谱数据到指定大小
  ///
  /// 用于将高分辨率频谱转换为可视化所需的较小数组
  Float32List resample(Float32List spectrum, int targetSize) {
    if (spectrum.length == targetSize) {
      return spectrum;
    }

    final result = Float32List(targetSize);
    final ratio = spectrum.length / targetSize;

    for (int i = 0; i < targetSize; i++) {
      // 计算源区间
      final srcStart = (i * ratio).floor();
      final srcEnd = ((i + 1) * ratio).ceil().clamp(srcStart + 1, spectrum.length);

      // 平均值
      double sum = 0.0;
      for (int j = srcStart; j < srcEnd; j++) {
        sum += spectrum[j];
      }
      result[i] = sum / (srcEnd - srcStart);
    }

    return result;
  }

  /// 应用对数缩放（更符合人耳感知）
  Float32List applyLogScale(Float32List spectrum) {
    final result = Float32List(spectrum.length);
    for (int i = 0; i < spectrum.length; i++) {
      // 对数缩放 + 避免 log(0)
      result[i] = math.log(1.0 + spectrum[i] * 10.0) / math.log(11.0);
    }
    return result;
  }

  /// 重置处理器状态
  void reset() {
    _previousSpectrum = null;
    _hanningWindow = null;
  }

  /// 获取频率对应的索引
  int getFrequencyBin(double frequency) {
    final binSize = sampleRate / (2 * fftSize);
    return (frequency / binSize).round().clamp(0, fftSize ~/ 2 - 1);
  }

  /// 获取索引对应的频率
  double getBinFrequency(int bin) {
    final binSize = sampleRate / (2 * fftSize);
    return bin * binSize;
  }
}
