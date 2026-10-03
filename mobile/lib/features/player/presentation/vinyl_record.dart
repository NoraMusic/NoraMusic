import 'dart:math' as math;

import 'package:flutter/material.dart';

/// 黑胶唱片装饰组件，带旋转动画和唱臂
class VinylRecord extends StatelessWidget {
  const VinylRecord({
    super.key,
    required this.size,
    required this.child,
    required this.playing,
    required this.rotationDuration,
    required this.tonearmEnabled,
    required this.tonearmRotationAngle,
    this.progress = 0.0,
  });

  final double size;
  final Widget child;
  final bool playing;
  final int rotationDuration;
  final bool tonearmEnabled;
  final double tonearmRotationAngle;
  final double progress;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        clipBehavior: Clip.none,
        children: [
          // 旋转的黑胶唱片
          _RotatingVinyl(
            size: size,
            playing: playing,
            duration: rotationDuration,
            child: child,
          ),
          // 唱臂装饰
          if (tonearmEnabled)
            Positioned(
              top: size * 0.08,
              right: size * 0.05,
              child: _Tonearm(
                playing: playing,
                rotationAngle: tonearmRotationAngle,
                progress: progress,
                size: size,
              ),
            ),
        ],
      ),
    );
  }
}

/// 旋转的黑胶唱片层
class _RotatingVinyl extends StatefulWidget {
  const _RotatingVinyl({
    required this.size,
    required this.playing,
    required this.duration,
    required this.child,
  });

  final double size;
  final bool playing;
  final int duration;
  final Widget child;

  @override
  State<_RotatingVinyl> createState() => _RotatingVinylState();
}

class _RotatingVinylState extends State<_RotatingVinyl>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: widget.duration),
    );
    if (widget.playing) {
      _controller.repeat();
    }
  }

  @override
  void didUpdateWidget(_RotatingVinyl old) {
    super.didUpdateWidget(old);
    if (widget.playing != old.playing) {
      if (widget.playing) {
        _controller.repeat();
      } else {
        _controller.stop();
      }
    }
    if (widget.duration != old.duration) {
      _controller.duration = Duration(milliseconds: widget.duration);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RotationTransition(
      turns: _controller,
      child: Container(
        width: widget.size,
        height: widget.size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.3),
              blurRadius: 24,
              spreadRadius: -4,
              offset: const Offset(0, 10),
            ),
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.14),
              blurRadius: 48,
              spreadRadius: -12,
              offset: const Offset(0, 22),
            ),
          ],
        ),
        child: CustomPaint(
          size: Size(widget.size, widget.size),
          painter: _VinylPainter(),
          child: Center(
            child: SizedBox(
              width: widget.size * 0.50,
              height: widget.size * 0.50,
              child: widget.child,
            ),
          ),
        ),
      ),
    );
  }
}

/// 黑胶唱片纹理绘制 - 真实沟槽、边缘渐变与高光反射
class _VinylPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2;

    // 1. 黑胶底色 - 中心略亮、边缘沉下去的径向渐变
    final vinylPaint = Paint()
      ..shader = RadialGradient(
        colors: const [
          Color(0xFF28282D),
          Color(0xFF1A1A1E),
          Color(0xFF101013),
          Color(0xFF0A0A0C),
        ],
        stops: const [0.0, 0.45, 0.8, 1.0],
      ).createShader(Rect.fromCircle(center: center, radius: radius));
    canvas.drawCircle(center, radius, vinylPaint);

    // 2. 唱片沟槽 - 密集同心圆,透明度随半径起伏,并留出音轨分隔带
    final grooveStart = radius * 0.52;
    final grooveEnd = radius - 4;
    final groovePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;
    for (double r = grooveStart; r < grooveEnd; r += 2.2) {
      final t = (r - grooveStart) / (grooveEnd - grooveStart);
      // 周期性留出更宽的音轨间隔
      if ((t * 6) % 1 > 0.92) {
        continue;
      }
      // 增加细微疏密变化
      final density = 0.5 + 0.3 * math.sin(r * 1.2);
      if (density < 0.35) continue;

      final wave = 0.5 + 0.5 * math.sin(r * 0.9);
      // 增加轻微明暗层次
      final baseAlpha = 0.038 + 0.068 * wave * (1 - t * 0.4);
      final layerVariation = 0.015 * math.sin(t * 12);
      final alpha = (baseAlpha + layerVariation).clamp(0.0, 0.12);
      groovePaint.color = Colors.white.withValues(alpha: alpha);
      canvas.drawCircle(center, r, groovePaint);
    }

    // 3. 高光反射 - 两道斜向弧形光泽,模拟灯光扫过沟槽
    final sheenPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.butt
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10);
    sheenPaint.color = const Color(0x12FFFFFF);
    sheenPaint.strokeWidth = radius * 0.2;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius * 0.84),
      -math.pi * 0.78,
      math.pi * 0.42,
      false,
      sheenPaint,
    );
    sheenPaint.color = const Color(0x0AFFFFFF);
    sheenPaint.strokeWidth = radius * 0.14;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius * 0.8),
      math.pi * 0.28,
      math.pi * 0.34,
      false,
      sheenPaint,
    );

    // 4. 边缘 - 外圈暗环收边 + 内侧一圈细高光,形成立体倒角
    final rimPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.0
      ..color = Colors.black.withValues(alpha: 0.6);
    canvas.drawCircle(center, radius - 1.5, rimPaint);

    final rimLightPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..color = Colors.white.withValues(alpha: 0.07);
    canvas.drawCircle(center, radius - 4.5, rimLightPaint);

    // 5. 封面边缘柔和阴影 + 细描边,让圆形封面嵌入唱片
    final coverRadius = radius * 0.50;
    final coverShadowPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..color = Colors.black.withValues(alpha: 0.45)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);
    canvas.drawCircle(center, coverRadius + 2, coverShadowPaint);

    final coverEdgePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0
      ..color = Colors.white.withValues(alpha: 0.1);
    canvas.drawCircle(center, coverRadius + 0.5, coverEdgePaint);

    // 6. 中心圆孔
    final holePaint = Paint()
      ..color = const Color(0xFF000000)
      ..style = PaintingStyle.fill;
    canvas.drawCircle(center, radius * 0.045, holePaint);
    final holeRingPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0
      ..color = Colors.white.withValues(alpha: 0.16);
    canvas.drawCircle(center, radius * 0.045, holeRingPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// 唱臂装饰 - 金属唱臂,播放时落下、暂停时抬起
class _Tonearm extends StatefulWidget {
  const _Tonearm({
    required this.playing,
    required this.rotationAngle,
    required this.progress,
    required this.size,
  });

  final bool playing;
  final double rotationAngle;
  final double progress;
  final double size;

  @override
  State<_Tonearm> createState() => _TonearmState();
}

class _TonearmState extends State<_Tonearm>
    with SingleTickerProviderStateMixin {
  late AnimationController _vibrateController;
  late Animation<double> _vibrateAnimation;

  @override
  void initState() {
    super.initState();
    _vibrateController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 120),
    );
    _vibrateAnimation = TweenSequence<double>([
      TweenSequenceItem(tween: Tween(begin: 0.0, end: 0.4), weight: 1),
      TweenSequenceItem(tween: Tween(begin: 0.4, end: -0.3), weight: 1),
      TweenSequenceItem(tween: Tween(begin: -0.3, end: 0.2), weight: 1),
      TweenSequenceItem(tween: Tween(begin: 0.2, end: 0.0), weight: 1),
    ]).animate(CurvedAnimation(
      parent: _vibrateController,
      curve: Curves.easeInOut,
    ));

    if (widget.playing) {
      _vibrateController.repeat();
    }
  }

  @override
  void didUpdateWidget(_Tonearm old) {
    super.didUpdateWidget(old);
    if (widget.playing != old.playing) {
      if (widget.playing) {
        _vibrateController.repeat();
      } else {
        _vibrateController.stop();
        _vibrateController.value = 0;
      }
    }
  }

  @override
  void dispose() {
    _vibrateController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _vibrateAnimation,
      builder: (context, child) {
        // 唱针位置计算
        // 暂停态：停靠在右上角外侧（顺时针）
        // 播放态：落在黑胶沟槽区域（逆时针或顺时针都可以）

        const parkedAngle = 25.0;  // 暂停：顺时针25°（右上角外侧）
        const playingOuterAngle = -20.0;  // 播放外圈：逆时针20°
        const playingInnerAngle = -10.0;  // 播放内圈：逆时针10°

        // 根据播放进度在外圈到内圈之间插值
        final progressAngle = playingOuterAngle +
            (playingInnerAngle - playingOuterAngle) * widget.progress;

        // 暂停时显示停靠位置，播放时显示进度位置
        final displayAngle = widget.playing ? progressAngle : parkedAngle;

        // 调试输出
        debugPrint('🎵 Tonearm: playing=${widget.playing}, progress=${widget.progress.toStringAsFixed(2)}, '
                   'progressAngle=${progressAngle.toStringAsFixed(1)}, displayAngle=${displayAngle.toStringAsFixed(1)}');

        // 转换为turns单位
        final baseTurns = displayAngle / 360.0;
        final vibrateTurns = widget.playing ? _vibrateAnimation.value / 360 : 0.0;

        return AnimatedRotation(
          turns: baseTurns,
          duration: const Duration(milliseconds: 600),
          curve: Curves.easeInOutCubic,
          alignment: const Alignment(0.72, -0.92),
          child: Transform.rotate(
            angle: vibrateTurns * 2 * 3.14159,
            alignment: const Alignment(0.72, -0.92),
            child: child,
          ),
        );
      },
      child: CustomPaint(
        size: Size(widget.size * 0.22, widget.size * 0.35),
        painter: _TonearmPainter(),
      ),
    );
  }
}

/// 唱臂绘制 - 金属渐变臂杆、支点轴结构与唱头
class _TonearmPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final pivot = Offset(size.width * 0.82, size.height * 0.08);
    final head = Offset(size.width * 0.15, size.height * 0.85);
    final control = Offset(size.width * 0.52, size.height * 0.42);

    Path armPath() => Path()
      ..moveTo(pivot.dx, pivot.dy)
      ..quadraticBezierTo(control.dx, control.dy, head.dx, head.dy);

    // 1. 唱臂投影
    final shadowPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round
      ..color = Colors.black.withValues(alpha: 0.3)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3);
    canvas.save();
    canvas.translate(1.5, 3);
    canvas.drawPath(armPath(), shadowPaint);
    canvas.restore();

    // 2. 唱臂主体 - 银色金属渐变
    final armPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4.0
      ..strokeCap = StrokeCap.round
      ..shader = LinearGradient(
        colors: const [
          Color(0xFFE9EBEF),
          Color(0xFFB4B9C2),
          Color(0xFFD8DCE2),
          Color(0xFF8D939E),
        ],
        stops: const [0.0, 0.4, 0.75, 1.0],
        begin: Alignment.topRight,
        end: Alignment.bottomLeft,
      ).createShader(Rect.fromLTWH(0, 0, size.width, size.height));
    canvas.drawPath(armPath(), armPaint);

    // 3. 唱臂上缘高光
    final highlightPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1
      ..strokeCap = StrokeCap.round
      ..color = Colors.white.withValues(alpha: 0.38);
    canvas.save();
    canvas.translate(-0.6, -0.6);
    canvas.drawPath(armPath(), highlightPaint);
    canvas.restore();

    // 4. 唱头基座 - 沿臂杆末端角度倾斜的金属壳
    final armAngle = math.atan2(head.dy - control.dy, head.dx - control.dx);
    canvas.save();
    canvas.translate(head.dx, head.dy);
    canvas.rotate(armAngle);

    final shellRect = Rect.fromCenter(
      center: Offset.zero,
      width: 16,
      height: 9,
    );
    final shellPaint = Paint()
      ..shader = LinearGradient(
        colors: const [Color(0xFF4A4E56), Color(0xFF26292F)],
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
      ).createShader(shellRect);
    canvas.drawRRect(
      RRect.fromRectAndRadius(shellRect, const Radius.circular(3)),
      shellPaint,
    );
    final shellEdgePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8
      ..color = Colors.white.withValues(alpha: 0.18);
    canvas.drawRRect(
      RRect.fromRectAndRadius(shellRect, const Radius.circular(3)),
      shellEdgePaint,
    );

    // 5. 唱针 - 唱头下方细针尖
    final stylusPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.3
      ..strokeCap = StrokeCap.round
      ..color = const Color(0xFF1B1D21);
    canvas.drawLine(
      Offset(-shellRect.width / 2 + 2.5, -shellRect.height / 2 + 0.5),
      Offset(-shellRect.width / 2 - 2, -shellRect.height / 2 - 9),
      stylusPaint,
    );
    final stylusTipPaint = Paint()
      ..color = const Color(0xFFB9BFC9)
      ..style = PaintingStyle.fill;
    canvas.drawCircle(
      Offset(-shellRect.width / 2 - 2, -shellRect.height / 2 - 9),
      1.1,
      stylusTipPaint,
    );
    canvas.restore();

    // 6. 支点轴结构 - 底座圆盘 + 轴承 + 轴心
    final basePaint = Paint()
      ..shader = RadialGradient(
        colors: const [Color(0xFF565C66), Color(0xFF2E3238)],
      ).createShader(Rect.fromCircle(center: pivot, radius: 12));
    canvas.drawCircle(pivot, 12, basePaint);

    final baseRingPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0
      ..color = Colors.white.withValues(alpha: 0.22);
    canvas.drawCircle(pivot, 11.5, baseRingPaint);

    final bearingPaint = Paint()
      ..shader = RadialGradient(
        colors: const [Color(0xFFD5D9E0), Color(0xFF7A808B)],
        stops: const [0.0, 1.0],
      ).createShader(Rect.fromCircle(center: pivot, radius: 6.5));
    canvas.drawCircle(pivot, 6.5, bearingPaint);

    final spindlePaint = Paint()..color = const Color(0xFF2A2D33);
    canvas.drawCircle(pivot, 2.5, spindlePaint);

    final pivotGlintPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.5)
      ..style = PaintingStyle.fill;
    canvas.drawCircle(pivot + const Offset(-1.8, -1.8), 1.1, pivotGlintPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
