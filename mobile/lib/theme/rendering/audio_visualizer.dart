import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:noramusic/theme/scripting/audio_data_provider.dart';

/// 音频可视化样式
enum VisualizerStyle {
  bars, // 柱状图
  circle, // 圆形频谱
  wave, // 波形
}

/// 频谱平滑器
class SpectrumSmoother {
  Float32List? _previous;
  final double _smoothingFactor;
  final double _peakDecayRate;
  final List<double> _peaks;

  SpectrumSmoother({
    double smoothingFactor = 0.7,
    double peakDecayRate = 0.95,
  })  : _smoothingFactor = smoothingFactor,
        _peakDecayRate = peakDecayRate,
        _peaks = [];

  /// 平滑处理频谱数据
  Float32List smooth(Float32List current) {
    if (_previous == null || _previous!.length != current.length) {
      _previous = Float32List.fromList(current);
      _peaks.clear();
      _peaks.addAll(List.filled(current.length, 0.0));
      return current;
    }

    final result = Float32List(current.length);

    for (int i = 0; i < current.length; i++) {
      // 线性插值平滑
      result[i] = _previous![i] * _smoothingFactor +
          current[i] * (1.0 - _smoothingFactor);

      // 峰值保持和衰减
      if (result[i] > _peaks[i]) {
        _peaks[i] = result[i];
      } else {
        _peaks[i] *= _peakDecayRate;
      }
    }

    _previous = result;
    return result;
  }

  /// 获取峰值数据
  List<double> get peaks => _peaks;

  /// 重置平滑器
  void reset() {
    _previous = null;
    _peaks.clear();
  }
}

/// 音频可视化组件
class AudioVisualizer extends StatefulWidget {
  final AudioDataProvider audioProvider;
  final VisualizerStyle style;
  final Color color;
  final Color? secondaryColor;
  final double barWidth;
  final int barCount;
  final double smoothing;
  final bool showPeaks;
  final bool mirror;
  final double strokeWidth;

  const AudioVisualizer({
    super.key,
    required this.audioProvider,
    this.style = VisualizerStyle.bars,
    this.color = Colors.blue,
    this.secondaryColor,
    this.barWidth = 4.0,
    this.barCount = 64,
    this.smoothing = 0.7,
    this.showPeaks = true,
    this.mirror = false,
    this.strokeWidth = 2.0,
  });

  @override
  State<AudioVisualizer> createState() => _AudioVisualizerState();
}

class _AudioVisualizerState extends State<AudioVisualizer>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late SpectrumSmoother _smoother;
  Float32List _spectrum = Float32List(0);

  @override
  void initState() {
    super.initState();
    _smoother = SpectrumSmoother(smoothingFactor: widget.smoothing);
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 50),
    )..repeat();

    _controller.addListener(_updateSpectrum);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _updateSpectrum() {
    final raw = widget.audioProvider.getSpectrum(fftSize: widget.barCount * 2);
    setState(() {
      _spectrum = _smoother.smooth(raw);
    });
  }

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _createPainter(),
      child: Container(),
    );
  }

  CustomPainter _createPainter() {
    switch (widget.style) {
      case VisualizerStyle.bars:
        return BarVisualizerPainter(
          spectrum: _spectrum,
          peaks: widget.showPeaks ? _smoother.peaks : null,
          color: widget.color,
          secondaryColor: widget.secondaryColor,
          barWidth: widget.barWidth,
          barCount: widget.barCount,
          mirror: widget.mirror,
        );
      case VisualizerStyle.circle:
        return CircleVisualizerPainter(
          spectrum: _spectrum,
          color: widget.color,
          secondaryColor: widget.secondaryColor,
          barWidth: widget.barWidth,
          barCount: widget.barCount,
          strokeWidth: widget.strokeWidth,
        );
      case VisualizerStyle.wave:
        return WaveVisualizerPainter(
          spectrum: _spectrum,
          color: widget.color,
          secondaryColor: widget.secondaryColor,
          strokeWidth: widget.strokeWidth,
          mirror: widget.mirror,
        );
    }
  }
}

/// 柱状图可视化绘制器
class BarVisualizerPainter extends CustomPainter {
  final Float32List spectrum;
  final List<double>? peaks;
  final Color color;
  final Color? secondaryColor;
  final double barWidth;
  final int barCount;
  final bool mirror;

  BarVisualizerPainter({
    required this.spectrum,
    this.peaks,
    required this.color,
    this.secondaryColor,
    required this.barWidth,
    required this.barCount,
    required this.mirror,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (spectrum.isEmpty) return;

    final barCount = math.min(this.barCount, spectrum.length);
    final spacing = size.width / barCount;
    final centerY = mirror ? size.height / 2 : size.height;
    final maxHeight = mirror ? size.height / 2 : size.height;

    // 创建渐变画笔
    final gradient = secondaryColor != null
        ? ui.Gradient.linear(
            Offset(0, centerY),
            Offset(0, centerY - maxHeight),
            [secondaryColor!, color],
          )
        : null;

    final paint = Paint()
      ..style = PaintingStyle.fill
      ..strokeCap = StrokeCap.round;

    final peakPaint = Paint()
      ..color = color.withOpacity(0.8)
      ..style = PaintingStyle.fill
      ..strokeCap = StrokeCap.round;

    for (int i = 0; i < barCount; i++) {
      final x = i * spacing + spacing / 2;
      final normalizedValue = i < spectrum.length ? spectrum[i].clamp(0.0, 1.0) : 0.0;
      final barHeight = normalizedValue * maxHeight;

      // 设置颜色或渐变
      if (gradient != null) {
        paint.shader = gradient;
      } else {
        paint.color = color;
      }

      // 绘制主柱
      final rect = RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(x, centerY - barHeight / 2),
          width: barWidth,
          height: barHeight,
        ),
        Radius.circular(barWidth / 2),
      );
      canvas.drawRRect(rect, paint);

      // 镜像
      if (mirror) {
        final mirrorRect = RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset(x, centerY + barHeight / 2),
            width: barWidth,
            height: barHeight,
          ),
          Radius.circular(barWidth / 2),
        );
        canvas.drawRRect(mirrorRect, paint);
      }

      // 绘制峰值指示器
      if (peaks != null && i < peaks!.length) {
        final peakValue = peaks![i].clamp(0.0, 1.0);
        final peakHeight = peakValue * maxHeight;

        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(
              center: Offset(x, centerY - peakHeight),
              width: barWidth,
              height: 2,
            ),
            const Radius.circular(1),
          ),
          peakPaint,
        );

        if (mirror) {
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromCenter(
                center: Offset(x, centerY + peakHeight),
                width: barWidth,
                height: 2,
              ),
              const Radius.circular(1),
            ),
            peakPaint,
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(BarVisualizerPainter oldDelegate) {
    return spectrum != oldDelegate.spectrum || peaks != oldDelegate.peaks;
  }
}

/// 圆形频谱可视化绘制器
class CircleVisualizerPainter extends CustomPainter {
  final Float32List spectrum;
  final Color color;
  final Color? secondaryColor;
  final double barWidth;
  final int barCount;
  final double strokeWidth;

  CircleVisualizerPainter({
    required this.spectrum,
    required this.color,
    this.secondaryColor,
    required this.barWidth,
    required this.barCount,
    required this.strokeWidth,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (spectrum.isEmpty) return;

    final center = Offset(size.width / 2, size.height / 2);
    final radius = math.min(size.width, size.height) / 3;
    final barCount = math.min(this.barCount, spectrum.length);
    final angleStep = 2 * math.pi / barCount;

    final paint = Paint()
      ..style = PaintingStyle.fill
      ..strokeCap = StrokeCap.round;

    // 绘制中心圆
    final centerPaint = Paint()
      ..color = color.withOpacity(0.3)
      ..style = PaintingStyle.fill;
    canvas.drawCircle(center, radius * 0.8, centerPaint);

    for (int i = 0; i < barCount; i++) {
      final angle = i * angleStep - math.pi / 2; // 从顶部开始
      final normalizedValue = i < spectrum.length ? spectrum[i].clamp(0.0, 1.0) : 0.0;
      final barLength = normalizedValue * radius;

      // 渐变色
      final t = i / barCount;
      paint.color = secondaryColor != null
          ? Color.lerp(color, secondaryColor, t)!
          : color;

      // 起点和终点
      final startX = center.dx + math.cos(angle) * radius;
      final startY = center.dy + math.sin(angle) * radius;
      final endX = center.dx + math.cos(angle) * (radius + barLength);
      final endY = center.dy + math.sin(angle) * (radius + barLength);

      // 绘制径向条
      canvas.drawLine(
        Offset(startX, startY),
        Offset(endX, endY),
        paint..strokeWidth = barWidth,
      );

      // 绘制端点圆
      canvas.drawCircle(
        Offset(endX, endY),
        barWidth / 2,
        paint..style = PaintingStyle.fill,
      );
    }

    // 绘制外圆框
    final borderPaint = Paint()
      ..color = color.withOpacity(0.5)
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;
    canvas.drawCircle(center, radius, borderPaint);
  }

  @override
  bool shouldRepaint(CircleVisualizerPainter oldDelegate) {
    return spectrum != oldDelegate.spectrum;
  }
}

/// 波形可视化绘制器
class WaveVisualizerPainter extends CustomPainter {
  final Float32List spectrum;
  final Color color;
  final Color? secondaryColor;
  final double strokeWidth;
  final bool mirror;

  WaveVisualizerPainter({
    required this.spectrum,
    required this.color,
    this.secondaryColor,
    required this.strokeWidth,
    required this.mirror,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (spectrum.isEmpty) return;

    final centerY = mirror ? size.height / 2 : size.height / 2;
    final maxAmplitude = mirror ? size.height / 4 : size.height / 2;

    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final path = Path();
    final mirrorPath = Path();

    // 使用贝塞尔曲线绘制平滑波形
    final points = <Offset>[];
    final step = size.width / (spectrum.length - 1);

    for (int i = 0; i < spectrum.length; i++) {
      final x = i * step;
      final normalizedValue = spectrum[i].clamp(0.0, 1.0);
      final y = centerY - normalizedValue * maxAmplitude;
      points.add(Offset(x, y));
    }

    // 绘制主波形
    if (points.isNotEmpty) {
      path.moveTo(points.first.dx, points.first.dy);

      for (int i = 0; i < points.length - 1; i++) {
        final p0 = points[i];
        final p1 = points[i + 1];

        // 控制点（平滑曲线）
        final controlX = (p0.dx + p1.dx) / 2;
        path.quadraticBezierTo(controlX, p0.dy, controlX, (p0.dy + p1.dy) / 2);
        path.quadraticBezierTo(controlX, p1.dy, p1.dx, p1.dy);
      }

      canvas.drawPath(path, paint);

      // 填充渐变
      if (secondaryColor != null) {
        final fillPath = Path.from(path);
        fillPath.lineTo(size.width, centerY);
        fillPath.lineTo(0, centerY);
        fillPath.close();

        final gradient = ui.Gradient.linear(
          Offset(0, centerY - maxAmplitude),
          Offset(0, centerY),
          [color.withOpacity(0.5), secondaryColor!.withOpacity(0.1)],
        );

        canvas.drawPath(
          fillPath,
          Paint()
            ..shader = gradient
            ..style = PaintingStyle.fill,
        );
      }
    }

    // 镜像波形
    if (mirror && points.isNotEmpty) {
      mirrorPath.moveTo(points.first.dx, 2 * centerY - points.first.dy);

      for (int i = 0; i < points.length - 1; i++) {
        final p0 = points[i];
        final p1 = points[i + 1];

        final mirrorY0 = 2 * centerY - p0.dy;
        final mirrorY1 = 2 * centerY - p1.dy;

        final controlX = (p0.dx + p1.dx) / 2;
        mirrorPath.quadraticBezierTo(
            controlX, mirrorY0, controlX, (mirrorY0 + mirrorY1) / 2);
        mirrorPath.quadraticBezierTo(controlX, mirrorY1, p1.dx, mirrorY1);
      }

      canvas.drawPath(mirrorPath, paint..color = color.withOpacity(0.6));

      // 镜像填充
      if (secondaryColor != null) {
        final fillPath = Path.from(mirrorPath);
        fillPath.lineTo(size.width, centerY);
        fillPath.lineTo(0, centerY);
        fillPath.close();

        final gradient = ui.Gradient.linear(
          Offset(0, centerY),
          Offset(0, centerY + maxAmplitude),
          [secondaryColor!.withOpacity(0.1), color.withOpacity(0.5)],
        );

        canvas.drawPath(
          fillPath,
          Paint()
            ..shader = gradient
            ..style = PaintingStyle.fill,
        );
      }
    }

    // 绘制中心线
    final centerLinePaint = Paint()
      ..color = color.withOpacity(0.3)
      ..strokeWidth = 1;
    canvas.drawLine(
      Offset(0, centerY),
      Offset(size.width, centerY),
      centerLinePaint,
    );
  }

  @override
  bool shouldRepaint(WaveVisualizerPainter oldDelegate) {
    return spectrum != oldDelegate.spectrum;
  }
}
