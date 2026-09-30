import 'dart:ui' as ui;
import 'package:flutter/material.dart';

/// 质量等级
enum QualityLevel {
  low, // 低质量（性能优先）
  medium, // 中等质量
  high, // 高质量（视觉优先）
}

/// 分层渲染器
///
/// 将渲染内容分为静态层和动态层，减少不必要的重绘
class LayeredRenderer {
  LayeredRenderer({
    this.staticLayerEnabled = true,
  });

  final bool staticLayerEnabled;

  /// 静态层缓存
  ui.Image? _staticLayer;
  bool _staticLayerDirty = true;

  /// 标记静态层需要更新
  void markStaticLayerDirty() {
    _staticLayerDirty = true;
  }

  /// 渲染静态层
  ///
  /// 静态内容包括：背景、纹理、不随时间变化的元素
  Future<void> renderStaticLayer(
    Canvas Function(Canvas canvas, Size size) drawStatic,
    Size size,
  ) async {
    if (!staticLayerEnabled) return;

    // 如果缓存有效，直接返回
    if (!_staticLayerDirty && _staticLayer != null) {
      return;
    }

    // 创建离屏渲染
    final recorder = ui.PictureRecorder();
    final staticCanvas = Canvas(recorder);

    // 绘制静态内容
    drawStatic(staticCanvas, size);

    // 转换为图片
    final picture = recorder.endRecording();
    _staticLayer?.dispose();
    _staticLayer = await picture.toImage(
      size.width.toInt(),
      size.height.toInt(),
    );

    _staticLayerDirty = false;
  }

  /// 渲染完整帧
  ///
  /// [canvas] 目标画布
  /// [size] 画布尺寸
  /// [drawDynamic] 动态内容绘制函数
  void render(
    Canvas canvas,
    Size size,
    void Function(Canvas canvas, Size size) drawDynamic,
  ) {
    // 绘制静态层
    if (staticLayerEnabled && _staticLayer != null) {
      canvas.drawImage(_staticLayer!, Offset.zero, Paint());
    }

    // 绘制动态层
    drawDynamic(canvas, size);
  }

  /// 释放资源
  void dispose() {
    _staticLayer?.dispose();
    _staticLayer = null;
  }

  /// 是否有有效的静态层缓存
  bool get hasValidStaticLayer => !_staticLayerDirty && _staticLayer != null;
}

/// FPS 监控器
///
/// 监控渲染性能，计算帧率
class FPSMonitor {
  FPSMonitor({
    this.sampleSize = 60, // 采样窗口大小（帧数）
  });

  final int sampleSize;
  final List<double> _frameTimes = [];
  DateTime _lastFrameTime = DateTime.now();

  /// 记录一帧
  void onFrame() {
    final now = DateTime.now();
    final dt = now.difference(_lastFrameTime).inMilliseconds.toDouble();
    _lastFrameTime = now;

    _frameTimes.add(dt);
    if (_frameTimes.length > sampleSize) {
      _frameTimes.removeAt(0);
    }
  }

  /// 当前 FPS
  double get fps {
    if (_frameTimes.isEmpty) return 60.0;

    // 计算平均帧时间
    double sum = 0.0;
    for (final dt in _frameTimes) {
      sum += dt;
    }
    final avgFrameTime = sum / _frameTimes.length;

    // 转换为 FPS
    return avgFrameTime > 0 ? 1000.0 / avgFrameTime : 60.0;
  }

  /// 平均帧时间（毫秒）
  double get averageFrameTime {
    if (_frameTimes.isEmpty) return 16.67; // ~60 FPS

    double sum = 0.0;
    for (final dt in _frameTimes) {
      sum += dt;
    }
    return sum / _frameTimes.length;
  }

  /// 最小 FPS（最差情况）
  double get minFps {
    if (_frameTimes.isEmpty) return 60.0;

    double maxFrameTime = 0.0;
    for (final dt in _frameTimes) {
      if (dt > maxFrameTime) {
        maxFrameTime = dt;
      }
    }

    return maxFrameTime > 0 ? 1000.0 / maxFrameTime : 60.0;
  }

  /// 最大 FPS（最佳情况）
  double get maxFps {
    if (_frameTimes.isEmpty) return 60.0;

    double minFrameTime = double.infinity;
    for (final dt in _frameTimes) {
      if (dt < minFrameTime) {
        minFrameTime = dt;
      }
    }

    return minFrameTime > 0 && minFrameTime < double.infinity
        ? 1000.0 / minFrameTime
        : 60.0;
  }

  /// 是否稳定（方差小）
  bool get isStable {
    if (_frameTimes.length < sampleSize ~/ 2) return false;

    final avg = averageFrameTime;
    double varianceSum = 0.0;

    for (final dt in _frameTimes) {
      final diff = dt - avg;
      varianceSum += diff * diff;
    }

    final variance = varianceSum / _frameTimes.length;
    return variance < 25.0; // 方差小于 25 ms²
  }

  /// 重置监控器
  void reset() {
    _frameTimes.clear();
    _lastFrameTime = DateTime.now();
  }

  /// 获取统计信息
  Map<String, dynamic> getStats() {
    return {
      'fps': fps,
      'avgFrameTime': averageFrameTime,
      'minFps': minFps,
      'maxFps': maxFps,
      'isStable': isStable,
      'sampleCount': _frameTimes.length,
    };
  }
}

/// 自适应质量控制器
///
/// 根据性能自动调整渲染质量
class AdaptiveQualityController {
  AdaptiveQualityController({
    this.targetFps = 50.0,
    this.lowFpsThreshold = 30.0,
    this.highFpsThreshold = 55.0,
    this.adjustmentDelay = const Duration(seconds: 2),
  }) : _fpsMonitor = FPSMonitor();

  final double targetFps;
  final double lowFpsThreshold;
  final double highFpsThreshold;
  final Duration adjustmentDelay;
  final FPSMonitor _fpsMonitor;

  QualityLevel _currentLevel = QualityLevel.high;
  DateTime _lastAdjustmentTime = DateTime.now();

  /// 当前质量等级
  QualityLevel get currentLevel => _currentLevel;

  /// FPS 监控器
  FPSMonitor get fpsMonitor => _fpsMonitor;

  /// 更新性能数据并自动调整质量
  void update() {
    _fpsMonitor.onFrame();

    // 检查是否需要调整
    final now = DateTime.now();
    if (now.difference(_lastAdjustmentTime) < adjustmentDelay) {
      return;
    }

    // 需要足够的采样
    if (_fpsMonitor._frameTimes.length < 30) {
      return;
    }

    final currentFps = _fpsMonitor.fps;

    // 性能不足，降低质量
    if (currentFps < lowFpsThreshold && _currentLevel != QualityLevel.low) {
      if (_currentLevel == QualityLevel.high) {
        _currentLevel = QualityLevel.medium;
      } else {
        _currentLevel = QualityLevel.low;
      }
      _lastAdjustmentTime = now;
      debugPrint('⚠️ Performance drop detected, lowering quality to $_currentLevel');
    }
    // 性能良好，提升质量
    else if (currentFps > highFpsThreshold &&
        _currentLevel != QualityLevel.high) {
      if (_currentLevel == QualityLevel.low) {
        _currentLevel = QualityLevel.medium;
      } else {
        _currentLevel = QualityLevel.high;
      }
      _lastAdjustmentTime = now;
      debugPrint('✅ Good performance, raising quality to $_currentLevel');
    }
  }

  /// 手动设置质量等级
  void setQualityLevel(QualityLevel level) {
    _currentLevel = level;
    _lastAdjustmentTime = DateTime.now();
  }

  /// 获取当前质量设置
  QualitySettings getQualitySettings() {
    switch (_currentLevel) {
      case QualityLevel.low:
        return const QualitySettings(
          particleCount: 50,
          fftSize: 256,
          visualizerBarCount: 32,
          enableShaders: false,
          enableParticles: true,
          smoothing: 0.8,
        );
      case QualityLevel.medium:
        return const QualitySettings(
          particleCount: 150,
          fftSize: 512,
          visualizerBarCount: 64,
          enableShaders: true,
          enableParticles: true,
          smoothing: 0.7,
        );
      case QualityLevel.high:
        return const QualitySettings(
          particleCount: 300,
          fftSize: 1024,
          visualizerBarCount: 128,
          enableShaders: true,
          enableParticles: true,
          smoothing: 0.7,
        );
    }
  }

  /// 重置控制器
  void reset() {
    _fpsMonitor.reset();
    _currentLevel = QualityLevel.high;
    _lastAdjustmentTime = DateTime.now();
  }
}

/// 质量设置
class QualitySettings {
  const QualitySettings({
    required this.particleCount,
    required this.fftSize,
    required this.visualizerBarCount,
    required this.enableShaders,
    required this.enableParticles,
    required this.smoothing,
  });

  final int particleCount;
  final int fftSize;
  final int visualizerBarCount;
  final bool enableShaders;
  final bool enableParticles;
  final double smoothing;

  @override
  String toString() {
    return 'QualitySettings('
        'particles: $particleCount, '
        'fft: $fftSize, '
        'bars: $visualizerBarCount, '
        'shaders: $enableShaders, '
        'particles: $enableParticles, '
        'smoothing: $smoothing'
        ')';
  }
}
