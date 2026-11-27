import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';

/// 黑胶唱片装饰组件，带旋转动画和唱臂
class VinylRecord extends StatelessWidget {
  /// 创建黑胶装饰组件；[progress] 为播放进度 0-1，用于唱臂落位插值。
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

  /// 组件边长（正方形舞台）。
  final double size;
  /// 放在唱片中心标签位置的子组件，通常是封面。
  final Widget child;
  /// 是否正在播放，驱动唱片旋转与唱臂状态。
  final bool playing;
  /// 旋转一圈的时长（毫秒）。
  final int rotationDuration;
  /// 是否显示唱臂装饰。
  final bool tonearmEnabled;
  /// 唱臂旋转角，透传给唱臂组件；实际姿态主要由播放状态与进度决定。
  final double tonearmRotationAngle;
  /// 播放进度 0-1，唱臂随之外圈向内圈移动。
  final double progress;

  /// 叠放旋转唱片与右上角唱臂。
  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: SizedBox(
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
            // 精密 S 形金属唱臂装配体（固定底座 + 旋转配重/臂管/唱头）
            if (tonearmEnabled)
              Positioned.fill(
                child: IgnorePointer(
                  child: _Tonearm(
                    playing: playing,
                    rotationAngle: tonearmRotationAngle,
                    progress: progress,
                    size: size,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// 旋转的黑胶唱片层
class _RotatingVinyl extends StatefulWidget {
  /// 创建旋转唱片层；[child] 置于盘面中心。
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

/// 负责唱片旋转动画的图层，播放时循环转动。
class _RotatingVinylState extends State<_RotatingVinyl>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;

  /// 创建旋转控制器，初始即在播放且允许动画时直接循环。
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncAnimation();
  }

  /// 创建旋转控制器。
  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: widget.duration),
    );
  }

  void _syncAnimation() {
    final animate = !MediaQuery.disableAnimationsOf(context);
    final run = widget.playing && animate;
    if (run && !_controller.isAnimating) {
      _controller.repeat();
    } else if (!run && _controller.isAnimating) {
      _controller.stop();
    }
  }

  /// 播放状态变化时启停旋转；周期变化只更新时长，保持当前角度继续转。
  @override
  void didUpdateWidget(_RotatingVinyl old) {
    super.didUpdateWidget(old);
    if (widget.duration != old.duration) {
      _controller.duration = Duration(milliseconds: widget.duration);
    }
    _syncAnimation();
  }

  /// 释放旋转控制器。
  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// 旋转盘面并把子组件缩放到中心标签区域。
  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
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
      child: RotationTransition(
        turns: _controller,
        child: RepaintBoundary(
          child: SizedBox(
            width: widget.size,
            height: widget.size,
            child: CustomPaint(
              size: Size(widget.size, widget.size),
              painter: _VinylPainter(),
              foregroundPainter: const _VinylSpindlePainter(),
              child: Center(
                child: SizedBox(
                  width: widget.size * 0.50,
                  height: widget.size * 0.50,
                  child: widget.child,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 黑胶唱片纹理绘制 - 真实沟槽、边缘渐变与高光反射
class _VinylPainter extends CustomPainter {
  /// 按底色、沟槽、高光、边缘、封面阴影、中心孔六层绘制写实盘面。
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
  }

  /// 纹理为固定几何绘制，永不重绘。
  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// 盖在圆形封面之上的黑胶标签内圈、金属套环与中心轴孔。
class _VinylSpindlePainter extends CustomPainter {
  const _VinylSpindlePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2;

    // 封面内圈压纹描边
    final labelRingPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..color = Colors.black.withValues(alpha: 0.22);
    canvas.drawCircle(center, radius * 0.50, labelRingPaint);

    // 中心金属套环
    final collarPaint = Paint()
      ..color = const Color(0xFF1E2026)
      ..style = PaintingStyle.fill;
    canvas.drawCircle(center, radius * 0.068, collarPaint);

    final collarRimPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0
      ..color = Colors.white.withValues(alpha: 0.22);
    canvas.drawCircle(center, radius * 0.068, collarRimPaint);

    // 中心轴孔
    final holePaint = Paint()
      ..color = const Color(0xFF0B0C0F)
      ..style = PaintingStyle.fill;
    canvas.drawCircle(center, radius * 0.038, holePaint);

    final holeInnerRing = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8
      ..color = Colors.white.withValues(alpha: 0.16);
    canvas.drawCircle(center, radius * 0.038, holeInnerRing);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// 唱臂装饰 - 金属唱臂,播放时落下、暂停时抬起
class _Tonearm extends StatefulWidget {
  /// 创建唱臂；[progress] 决定播放态下外圈到内圈的落位。
  const _Tonearm({
    required this.playing,
    required this.rotationAngle,
    required this.progress,
    required this.size,
  });

  /// 是否正在播放，控制唱臂落位与微振动。
  final bool playing;
  /// 预留的旋转角参数，当前姿态计算未使用。
  final double rotationAngle;
  /// 播放进度 0-1。
  final double progress;
  /// 所属黑胶舞台边长，用于按比例定位。
  final double size;

  /// 创建唱臂状态。
  @override
  State<_Tonearm> createState() => _TonearmState();
}

/// 唱臂状态：驱动唱臂抬落摆动（_cueController）与播放时的微弱循迹振动。
class _TonearmState extends State<_Tonearm> with TickerProviderStateMixin {
  late AnimationController _cueController;
  late Animation<double> _cueAnimation;
  late AnimationController _vibrateController;
  late Animation<double> _vibrateAnimation;

  @override
  void initState() {
    super.initState();
    _cueController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 650),
      value: widget.playing ? 1.0 : 0.0,
    );
    _cueAnimation = CurvedAnimation(
      parent: _cueController,
      curve: Curves.easeInOutCubic,
    );
    _vibrateController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 140),
    );
    _vibrateAnimation = TweenSequence<double>([
      TweenSequenceItem(tween: Tween(begin: 0.0, end: 0.18), weight: 1),
      TweenSequenceItem(tween: Tween(begin: 0.18, end: -0.14), weight: 1),
      TweenSequenceItem(tween: Tween(begin: -0.14, end: 0.10), weight: 1),
      TweenSequenceItem(tween: Tween(begin: 0.10, end: 0.0), weight: 1),
    ]).animate(CurvedAnimation(
      parent: _vibrateController,
      curve: Curves.easeInOut,
    ));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncAnimations();
  }

  void _syncAnimations() {
    final animate = !MediaQuery.disableAnimationsOf(context);
    if (animate) {
      if (widget.playing) {
        _cueController.forward();
      } else {
        _cueController.reverse();
      }
    } else {
      _cueController.value = widget.playing ? 1.0 : 0.0;
    }

    final runVibrate = widget.playing && animate;
    if (runVibrate && !_vibrateController.isAnimating) {
      _vibrateController.repeat();
    } else if (!runVibrate && _vibrateController.isAnimating) {
      _vibrateController.stop();
      _vibrateController.value = 0;
    }
  }

  /// 播放/暂停切换时启停落针与振动；暂停后归零避免残留偏移。
  @override
  void didUpdateWidget(_Tonearm old) {
    super.didUpdateWidget(old);
    if (widget.playing != old.playing) {
      _syncAnimations();
    }
  }

  /// 释放动画控制器。
  @override
  void dispose() {
    _cueController.dispose();
    _vibrateController.dispose();
    super.dispose();
  }

  /// 计算唱臂目标角、抬落高度与微振动，交给 [_TonearmPainter] 统一绘制。
  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([_cueAnimation, _vibrateAnimation]),
      builder: (context, _) {
        // 唱臂摆角（以右上角支点为中心，正值为顺时针向内摆动）：
        // 暂停态 -15°：稳妥停靠在唱片右外侧固定搁架上；
        // 播放态 0° ~ +14°：从外圈沟槽切向落针并随进度滑向内圈，始终避开中心封面。
        const parkedAngle = -15.0;
        const playingOuterAngle = 0.0;
        const playingInnerAngle = 14.0;

        final progressAngle =
            playingOuterAngle +
            (playingInnerAngle - playingOuterAngle) *
                widget.progress.clamp(0.0, 1.0);
        final cue = _cueAnimation.value;
        final vibrateOffset = widget.playing ? _vibrateAnimation.value : 0.0;
        final currentAngleDeg =
            lerpDouble(parkedAngle, progressAngle, cue)! + vibrateOffset;

        return CustomPaint(
          size: Size.square(widget.size),
          painter: _TonearmPainter(
            angleRadians: currentAngleDeg * math.pi / 180.0,
            liftProgress: cue,
          ),
        );
      },
    );
  }
}

/// 精密 Hi-Fi S 形金属唱臂画笔：
/// 固定底座 + 搁架、动态投影、后置配重锤与刻度环、S 形拉丝铝臂管、
/// 锁紧套环、异形唱头壳 + 银色指托 + 红色唱针指示、万向节轴承桥。
class _TonearmPainter extends CustomPainter {
  const _TonearmPainter({
    required this.angleRadians,
    required this.liftProgress,
  });

  /// 唱臂绕支点旋转角（弧度，正值为顺时针向内）。
  final double angleRadians;

  /// 落针进度（0 = 抬起停靠，1 = 落入沟槽），驱动投影高度与间距。
  final double liftProgress;

  @override
  void paint(Canvas canvas, Size size) {
    final u = size.width;
    final s = u / 290.0;
    final pivot = Offset(u * 0.93, u * 0.09);

    // ------------------------------------------------------------------
    // Layer A: 固定唱臂底座与搁架（不随唱臂旋转）
    // ------------------------------------------------------------------
    canvas.drawCircle(
      pivot + Offset(0, 4 * s),
      20.5 * s,
      Paint()
        ..color = Colors.black.withValues(alpha: 0.34)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, 7 * s),
    );

    final baseRect = Rect.fromCircle(center: pivot, radius: 20.5 * s);
    canvas.drawCircle(
      pivot,
      20.5 * s,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF3B4049), Color(0xFF1B1E24)],
        ).createShader(baseRect),
    );
    canvas.drawCircle(
      pivot,
      20.0 * s,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0 * s
        ..color = Colors.white.withValues(alpha: 0.24),
    );

    canvas.drawCircle(
      pivot,
      14.8 * s,
      Paint()..color = const Color(0xFF13151A),
    );
    canvas.drawCircle(
      pivot,
      13.0 * s,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4 * s
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFDCE1EA), Color(0xFF6C7380)],
        ).createShader(Rect.fromCircle(center: pivot, radius: 13.0 * s)),
    );

    // 停靠搁架（位于 -15° 停靠路径上）
    const parkedRad = -15.0 * math.pi / 180.0;
    canvas.save();
    canvas.translate(pivot.dx, pivot.dy);
    canvas.rotate(parkedRad);
    final restPos = Offset(-0.011 * u, 0.27 * u);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: restPos, width: 7.5 * s, height: 4.5 * s),
        Radius.circular(1.5 * s),
      ),
      Paint()..color = const Color(0xFF282C34),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: restPos + Offset(3.0 * s, 0),
          width: 2.2 * s,
          height: 5.5 * s,
        ),
        Radius.circular(1.0 * s),
      ),
      Paint()..color = const Color(0xFFB8C0CC),
    );
    canvas.restore();

    // ------------------------------------------------------------------
    // 几何路径与角度定义（以 pivot 为局部原点）
    // ------------------------------------------------------------------
    final cwEnd = Offset(0.026 * u, -0.092 * u);
    final collarPos = Offset(-0.025 * u, 0.544 * u);
    final c1 = Offset(-0.048 * u, 0.175 * u);
    final c2 = Offset(0.042 * u, 0.390 * u);

    Path sCurvePath() => Path()
      ..moveTo(0, 0)
      ..cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, collarPos.dx, collarPos.dy);

    final cwAngle = math.atan2(cwEnd.dy, cwEnd.dx) + math.pi / 2;
    final armEndAngle =
        math.atan2(collarPos.dy - c2.dy, collarPos.dx - c2.dx) - math.pi / 2;

    Path headshellPath() => Path()
      ..moveTo(-3.8 * s, 3.8 * s)
      ..lineTo(3.8 * s, 3.8 * s)
      ..quadraticBezierTo(5.6 * s, 8.5 * s, 5.6 * s, 14.5 * s)
      ..lineTo(5.0 * s, 19.5 * s)
      ..quadraticBezierTo(4.2 * s, 23.0 * s, 3.4 * s, 23.5 * s)
      ..lineTo(-3.4 * s, 23.5 * s)
      ..quadraticBezierTo(-4.2 * s, 23.0 * s, -5.0 * s, 19.5 * s)
      ..lineTo(-5.6 * s, 14.5 * s)
      ..quadraticBezierTo(-5.6 * s, 8.5 * s, -3.8 * s, 3.8 * s)
      ..close();

    // ------------------------------------------------------------------
    // Layer B: 动态 3D 悬空投影（随抬落高度插值）
    // ------------------------------------------------------------------
    final shadowOffset = Offset.lerp(
      Offset(4.5 * s, 8.5 * s),
      Offset(2.2 * s, 4.2 * s),
      liftProgress,
    )!;
    final shadowBlur = lerpDouble(5.2, 2.8, liftProgress)! * s;
    final shadowAlpha = lerpDouble(0.26, 0.36, liftProgress)!;
    final shadowMask = MaskFilter.blur(BlurStyle.normal, shadowBlur);

    canvas.save();
    canvas.translate(pivot.dx + shadowOffset.dx, pivot.dy + shadowOffset.dy);
    canvas.rotate(angleRadians);

    canvas.drawLine(
      Offset.zero,
      cwEnd,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4.0 * s
        ..strokeCap = StrokeCap.round
        ..color = Colors.black.withValues(alpha: shadowAlpha)
        ..maskFilter = shadowMask,
    );
    canvas.save();
    canvas.rotate(cwAngle);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(0, -0.060 * u),
          width: 15.2 * s,
          height: 17.5 * s,
        ),
        Radius.circular(3.2 * s),
      ),
      Paint()
        ..color = Colors.black.withValues(alpha: shadowAlpha)
        ..maskFilter = shadowMask,
    );
    canvas.restore();

    canvas.drawPath(
      sCurvePath(),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5.2 * s
        ..strokeCap = StrokeCap.round
        ..color = Colors.black.withValues(alpha: shadowAlpha)
        ..maskFilter = shadowMask,
    );

    canvas.save();
    canvas.translate(collarPos.dx, collarPos.dy);
    canvas.rotate(armEndAngle);
    canvas.drawPath(
      headshellPath(),
      Paint()
        ..color = Colors.black.withValues(alpha: shadowAlpha)
        ..maskFilter = shadowMask,
    );
    canvas.restore();
    canvas.restore();

    // ------------------------------------------------------------------
    // Layer C~F: 旋转唱臂主体装配体
    // ------------------------------------------------------------------
    canvas.save();
    canvas.translate(pivot.dx, pivot.dy);
    canvas.rotate(angleRadians);

    // Layer C: 后置配重轴与滚花配重锤 + 刻度环
    canvas.drawLine(
      Offset.zero,
      cwEnd,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.4 * s
        ..strokeCap = StrokeCap.round
        ..color = const Color(0xFFB4BCC8),
    );
    canvas.save();
    canvas.rotate(cwAngle);
    final cwRect = Rect.fromCenter(
      center: Offset(0, -0.060 * u),
      width: 15.2 * s,
      height: 17.5 * s,
    );
    final cwRRect = RRect.fromRectAndRadius(cwRect, Radius.circular(3.2 * s));
    canvas.drawRRect(
      cwRRect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [
            Color(0xFF23262D),
            Color(0xFF585F6C),
            Color(0xFF2B2F38),
            Color(0xFF16181D),
          ],
          stops: [0.0, 0.34, 0.68, 1.0],
        ).createShader(cwRect),
    );
    final scaleRingRect = Rect.fromCenter(
      center: Offset(0, -0.060 * u + 6.4 * s),
      width: 15.4 * s,
      height: 2.6 * s,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(scaleRingRect, Radius.circular(1.0 * s)),
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [Color(0xFF8C94A2), Color(0xFFEEF2F7), Color(0xFF8C94A2)],
        ).createShader(scaleRingRect),
    );
    canvas.drawRRect(
      cwRRect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.8 * s
        ..color = Colors.white.withValues(alpha: 0.24),
    );
    canvas.restore();

    // Layer D: 经典 S 形拉丝铝管（外暗边 + 银色金属芯 + 顶部镜面高光脊线）
    final armBounds = Rect.fromPoints(
      Offset(-0.08 * u, 0),
      Offset(0.08 * u, 0.56 * u),
    );
    canvas.drawPath(
      sCurvePath(),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5.2 * s
        ..strokeCap = StrokeCap.round
        ..color = const Color(0xFF4C525E),
    );
    canvas.drawPath(
      sCurvePath(),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4.0 * s
        ..strokeCap = StrokeCap.round
        ..shader = const LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [
            Color(0xFFE6E9F0),
            Color(0xFFB5BCC8),
            Color(0xFFEEF1F6),
            Color(0xFF929AA8),
          ],
          stops: [0.0, 0.35, 0.68, 1.0],
        ).createShader(armBounds),
    );
    canvas.save();
    canvas.translate(-0.65 * s, -0.25 * s);
    canvas.drawPath(
      sCurvePath(),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.05 * s
        ..strokeCap = StrokeCap.round
        ..color = Colors.white.withValues(alpha: 0.78),
    );
    canvas.restore();

    // Layer E: 锁紧套环 + 弧形指托 + 异形偏置唱头壳
    canvas.save();
    canvas.translate(collarPos.dx, collarPos.dy);
    canvas.rotate(armEndAngle);

    // 锁紧套环螺母
    final collarRect = Rect.fromCenter(
      center: Offset(0, 1.5 * s),
      width: 7.4 * s,
      height: 5.2 * s,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(collarRect, Radius.circular(1.5 * s)),
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [Color(0xFF7E8592), Color(0xFFF2F5FA), Color(0xFF7E8592)],
        ).createShader(collarRect),
    );

    // 外侧弧形银色指托（向唱片外侧伸出）
    final liftPath = Path()
      ..moveTo(4.8 * s, 9.0 * s)
      ..quadraticBezierTo(9.2 * s, 9.5 * s, 10.5 * s, 6.2 * s);
    canvas.drawPath(
      liftPath,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5 * s
        ..strokeCap = StrokeCap.round
        ..color = const Color(0xFFE4E8F0),
    );

    // 阳极氧化枪灰色唱头壳主体
    final shell = headshellPath();
    final shellBounds = shell.getBounds();
    canvas.drawPath(
      shell,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF424752), Color(0xFF1E2128)],
        ).createShader(shellBounds),
    );
    canvas.drawPath(
      shell,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.85 * s
        ..color = Colors.white.withValues(alpha: 0.22),
    );

    // 唱头壳顶部两条平行安装槽
    final slotPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0 * s
      ..strokeCap = StrokeCap.round
      ..color = Colors.black.withValues(alpha: 0.45);
    canvas.drawLine(Offset(-2.0 * s, 9.5 * s), Offset(-2.0 * s, 15.5 * s), slotPaint);
    canvas.drawLine(Offset(2.0 * s, 9.5 * s), Offset(2.0 * s, 15.5 * s), slotPaint);

    // 前缘微细绯红唱针落位指示条
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(0, 21.8 * s),
          width: 3.2 * s,
          height: 1.4 * s,
        ),
        Radius.circular(0.7 * s),
      ),
      Paint()..color = const Color(0xFFFA2D48),
    );
    canvas.restore();

    // Layer F: 万向节轴承桥（位于支点最上层）
    canvas.drawCircle(
      Offset.zero,
      9.6 * s,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF353A44), Color(0xFF1D2026)],
        ).createShader(Rect.fromCircle(center: Offset.zero, radius: 9.6 * s)),
    );
    canvas.drawCircle(
      Offset.zero,
      9.4 * s,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.8 * s
        ..color = Colors.white.withValues(alpha: 0.22),
    );

    // 两侧对称耳轴销
    final pinPaint = Paint()..color = const Color(0xFFC4CBD6);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(-9.2 * s, 0),
          width: 3.2 * s,
          height: 2.2 * s,
        ),
        Radius.circular(0.8 * s),
      ),
      pinPaint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(9.2 * s, 0),
          width: 3.2 * s,
          height: 2.2 * s,
        ),
        Radius.circular(0.8 * s),
      ),
      pinPaint,
    );

    // 拉丝银中心轴承盖与精密轴心
    canvas.drawCircle(
      Offset.zero,
      5.4 * s,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFF4F6FA), Color(0xFF8B92A0)],
        ).createShader(Rect.fromCircle(center: Offset.zero, radius: 5.4 * s)),
    );
    canvas.drawCircle(
      Offset.zero,
      1.8 * s,
      Paint()..color = const Color(0xFF1E2128),
    );
    canvas.drawCircle(
      Offset(-1.6 * s, -1.6 * s),
      0.95 * s,
      Paint()..color = Colors.white.withValues(alpha: 0.65),
    );

    canvas.restore();
  }

  @override
  bool shouldRepaint(_TonearmPainter oldDelegate) =>
      oldDelegate.angleRadians != angleRadians ||
      oldDelegate.liftProgress != liftProgress;
}
