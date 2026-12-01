import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';

/// 黑胶唱片装饰组件，带物理启停惯性、固定环境光影、一体式底座唱臂与横滑切歌交互。
class VinylRecord extends StatefulWidget {
  /// 中心封面标签边长占组件总边长的比例（对应黑胶盘面约 45.6%，留出内圈退刀槽）。
  static const double labelSizeFactor = 0.44;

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
    this.haloColors = const <Color>[],
    this.trackKey,
    this.onTap,
    this.onNext,
    this.onPrevious,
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

  /// 唱臂停靠参考角（度），映射为暂停态向右侧停靠搁架的摆角。
  final double tonearmRotationAngle;

  /// 播放进度 0-1，唱臂随之外圈向内圈移动。
  final double progress;

  /// 封面取色环境光色组，用于在唱盘托盘底部渲染柔和光晕。
  final List<Color> haloColors;

  /// 当前曲目唯一标识，切换时触发换盘过渡与唱臂微抬重落。
  final Object? trackKey;

  /// 点击唱片盘面的回调。
  final VoidCallback? onTap;

  /// 左滑切换下一首的回调。
  final VoidCallback? onNext;

  /// 右滑切换上一首的回调。
  final VoidCallback? onPrevious;

  @override
  State<VinylRecord> createState() => _VinylRecordState();
}

class _VinylRecordState extends State<VinylRecord>
    with TickerProviderStateMixin {
  late final AnimationController _switchController;
  late final AnimationController _dragResetController;

  double _dragOffset = 0.0;
  double _dragResetStart = 0.0;
  double _switchDirection = 1.0;
  double _pendingDirection = 1.0;

  @override
  void initState() {
    super.initState();
    _switchController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 260),
      value: 1.0,
    );
    _dragResetController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 180),
    )..addListener(() {
        final t = Curves.easeOutCubic.transform(_dragResetController.value);
        setState(() {
          _dragOffset = _dragResetStart * (1.0 - t);
        });
      });
  }

  @override
  void didUpdateWidget(VinylRecord oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.trackKey != null &&
        oldWidget.trackKey != null &&
        widget.trackKey != oldWidget.trackKey) {
      _switchDirection = _pendingDirection;
      _pendingDirection = 1.0;
      if (!MediaQuery.disableAnimationsOf(context)) {
        _switchController.forward(from: 0.0);
      } else {
        _switchController.value = 1.0;
      }
    }
  }

  @override
  void dispose() {
    _switchController.dispose();
    _dragResetController.dispose();
    super.dispose();
  }

  bool get _canSwipe => widget.onNext != null || widget.onPrevious != null;

  void _onHorizontalDragStart(DragStartDetails details) {
    _dragResetController.stop();
  }

  void _onHorizontalDragUpdate(DragUpdateDetails details) {
    final next = (_dragOffset + details.delta.dx * 0.65).clamp(-26.0, 26.0);
    if (next != _dragOffset) {
      setState(() => _dragOffset = next);
    }
  }

  void _onHorizontalDragEnd(DragEndDetails details) {
    final velocity = details.primaryVelocity ?? 0.0;
    final triggerNext = _dragOffset <= -20.0 || velocity <= -480.0;
    final triggerPrev = _dragOffset >= 20.0 || velocity >= 480.0;
    if (triggerNext && widget.onNext != null) {
      _pendingDirection = 1.0;
      _resetDrag();
      widget.onNext!.call();
      return;
    }
    if (triggerPrev && widget.onPrevious != null) {
      _pendingDirection = -1.0;
      _resetDrag();
      widget.onPrevious!.call();
      return;
    }
    _resetDrag();
  }

  void _resetDrag() {
    if (_dragOffset.abs() < 0.5 || MediaQuery.disableAnimationsOf(context)) {
      _dragResetController.stop();
      if (_dragOffset != 0.0) {
        setState(() => _dragOffset = 0.0);
      }
      return;
    }
    _dragResetStart = _dragOffset;
    _dragResetController.forward(from: 0.0);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final discSize = widget.size * 0.964;

    Widget discStack = Stack(
      alignment: Alignment.center,
      clipBehavior: Clip.none,
      children: [
        // 1. 静态底座投影 + 封面环境光晕 + 亚克力唱盘托盘环
        RepaintBoundary(
          child: CustomPaint(
            size: Size.square(widget.size),
            painter: _VinylPlatterPainter(
              isDark: isDark,
              haloColors: widget.haloColors,
            ),
          ),
        ),
        // 2. 旋转黑胶盘面 + 中心封面标签（物理启停惯性）
        _RotatingVinyl(
          size: discSize,
          playing: widget.playing,
          duration: widget.rotationDuration,
          child: widget.child,
        ),
        // 3. 固定环境光照扇形高光（不随唱片旋转，裁切在黑胶沟槽环内）
        IgnorePointer(
          child: RepaintBoundary(
            child: CustomPaint(
              size: Size.square(discSize),
              painter: const _VinylSheenPainter(),
            ),
          ),
        ),
      ],
    );

    discStack = AnimatedBuilder(
      animation: _switchController,
      builder: (context, child) {
        final t = Curves.easeOutCubic.transform(_switchController.value);
        final switchOffset = (1.0 - t) * 18.0 * _switchDirection;
        final scale = lerpDouble(0.96, 1.0, t)!;
        return Transform.translate(
          offset: Offset(_dragOffset + switchOffset, 0),
          child: Transform.scale(scale: scale, child: child),
        );
      },
      child: discStack,
    );

    if (widget.onTap != null || _canSwipe) {
      discStack = GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: widget.onTap,
        onHorizontalDragStart: _canSwipe ? _onHorizontalDragStart : null,
        onHorizontalDragUpdate: _canSwipe ? _onHorizontalDragUpdate : null,
        onHorizontalDragEnd: _canSwipe ? _onHorizontalDragEnd : null,
        onHorizontalDragCancel: _canSwipe ? _resetDrag : null,
        child: discStack,
      );
    }

    return RepaintBoundary(
      child: SizedBox(
        width: widget.size,
        height: widget.size,
        child: Stack(
          alignment: Alignment.center,
          clipBehavior: Clip.none,
          children: [
            discStack,
            // 4. 精密 S 形金属唱臂装配体（固定一体式底座 + 动态旋转唱臂）
            if (widget.tonearmEnabled)
              Positioned.fill(
                child: IgnorePointer(
                  child: _Tonearm(
                    playing: widget.playing,
                    rotationAngle: widget.tonearmRotationAngle,
                    progress: widget.progress,
                    size: widget.size,
                    trackKey: widget.trackKey,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// 静态唱盘托盘与环境光层：底座投影 + 柔和取色光晕 + 亚克力外圈托盘。
class _VinylPlatterPainter extends CustomPainter {
  const _VinylPlatterPainter({
    required this.isDark,
    required this.haloColors,
  });

  final bool isDark;
  final List<Color> haloColors;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final platterRadius = size.width * 0.5;
    final discRadius = size.width * 0.482;

    // 1. 封面主色环境光晕（柔化纯黑圆盘与背景的边缘过渡）
    if (haloColors.isNotEmpty) {
      final primary = haloColors.first;
      final secondary = haloColors[1 % haloColors.length];
      final glowAlpha = isDark ? 0.22 : 0.14;
      final haloRadius = platterRadius * 1.18;
      canvas.drawCircle(
        center,
        haloRadius,
        Paint()
          ..shader = RadialGradient(
            colors: [
              primary.withValues(alpha: glowAlpha),
              secondary.withValues(alpha: glowAlpha * 0.45),
              primary.withValues(alpha: 0.0),
            ],
            stops: const [0.45, 0.78, 1.0],
          ).createShader(Rect.fromCircle(center: center, radius: haloRadius)),
      );
    }

    // 2. 双层软阴影（托盘下方的立体落影）
    canvas.drawCircle(
      center + Offset(0, size.width * 0.032),
      platterRadius * 0.985,
      Paint()
        ..color = Colors.black.withValues(alpha: isDark ? 0.40 : 0.22)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 22),
    );
    canvas.drawCircle(
      center + Offset(0, size.width * 0.068),
      platterRadius * 0.94,
      Paint()
        ..color = Colors.black.withValues(alpha: isDark ? 0.22 : 0.10)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 40),
    );

    // 3. 外圈半透明亚克力/金属托盘环
    final platterStrokeWidth = platterRadius - discRadius;
    final ringRadius = discRadius + platterStrokeWidth * 0.5;
    canvas.drawCircle(
      center,
      ringRadius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = platterStrokeWidth
        ..color = isDark
            ? Colors.white.withValues(alpha: 0.075)
            : Colors.black.withValues(alpha: 0.065),
    );

    // 托盘外沿细高光倒角
    canvas.drawCircle(
      center,
      platterRadius - 0.6,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: isDark
              ? [
                  Colors.white.withValues(alpha: 0.16),
                  Colors.white.withValues(alpha: 0.03),
                ]
              : [
                  Colors.white.withValues(alpha: 0.52),
                  Colors.black.withValues(alpha: 0.08),
                ],
        ).createShader(Rect.fromCircle(center: center, radius: platterRadius)),
    );

    // 深色模式下于托盘环上点缀克制的测速频闪刻度点
    if (isDark) {
      final dotPaint = Paint()
        ..color = Colors.white.withValues(alpha: 0.11)
        ..style = PaintingStyle.fill;
      const dotCount = 72;
      for (int i = 0; i < dotCount; i++) {
        final theta = (i / dotCount) * math.pi * 2;
        final pos = center +
            Offset(math.cos(theta) * ringRadius, math.sin(theta) * ringRadius);
        canvas.drawCircle(pos, 0.75, dotPaint);
      }
    }
  }

  @override
  bool shouldRepaint(_VinylPlatterPainter oldDelegate) =>
      oldDelegate.isDark != isDark ||
      !_colorListsEqual(oldDelegate.haloColors, haloColors);

  static bool _colorListsEqual(List<Color> a, List<Color> b) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}

/// 旋转的黑胶唱片层（带 Spin-up 加速与 Spin-down 阻尼滑行惯性）。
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
    with WidgetsBindingObserver {
  // 慢速盘面每 50 ms 更新一次，只有角度变化才请求新帧。
  static const _frameInterval = Duration(milliseconds: 50);

  final ValueNotifier<double> _turns = ValueNotifier<double>(0.0);

  Timer? _rotationTimer;
  bool _motionEnabled = false;
  double _speed = 0.0;
  int _lastTick = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _motionEnabled =
        TickerMode.valuesOf(context).enabled &&
        !MediaQuery.disableAnimationsOf(context);
    _syncRotation();
  }

  @override
  void didUpdateWidget(_RotatingVinyl oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncRotation();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) => _syncRotation();

  void _syncRotation() {
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    final foreground =
        lifecycle == null || lifecycle == AppLifecycleState.resumed;
    if (!_motionEnabled || !foreground || widget.duration <= 0) {
      _stopRotation();
      return;
    }
    if (_rotationTimer == null && (widget.playing || _speed > 0.0)) {
      _rotationTimer = Timer.periodic(_frameInterval, _onTick);
    }
  }

  void _stopRotation() {
    _rotationTimer?.cancel();
    _rotationTimer = null;
    _lastTick = 0;
    _speed = 0.0;
  }

  void _onTick(Timer timer) {
    final dtMs =
        (timer.tick - _lastTick).clamp(1, 2) * _frameInterval.inMilliseconds;
    _lastTick = timer.tick;

    if (widget.playing) {
      _speed = (_speed + dtMs / 480.0).clamp(0.0, 1.0);
    } else {
      _speed = (_speed - dtMs / 520.0).clamp(0.0, 1.0);
    }

    if (_speed == 0.0) {
      _stopRotation();
      return;
    }

    final effectiveSpeed = Curves.easeInOut.transform(_speed);
    final deltaTurns = (dtMs / widget.duration) * effectiveSpeed;
    _turns.value = (_turns.value + deltaTurns) % 1.0;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _stopRotation();
    _turns.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final labelSize = widget.size * (VinylRecord.labelSizeFactor / 0.964);
    final discContent = RepaintBoundary(
      child: SizedBox(
        width: widget.size,
        height: widget.size,
        child: CustomPaint(
          size: Size.square(widget.size),
          painter: const _VinylDiscPainter(),
          foregroundPainter: const _VinylSpindlePainter(),
          child: Center(
            child: SizedBox(
              width: labelSize,
              height: labelSize,
              child: widget.child,
            ),
          ),
        ),
      ),
    );

    return ValueListenableBuilder<double>(
      valueListenable: _turns,
      builder: (context, turns, child) {
        return Transform.rotate(
          angle: turns * math.pi * 2.0,
          child: child,
        );
      },
      child: discContent,
    );
  }
}

/// 黑胶盘面固有纹理绘制：深邃底色、音轨沟槽、分轨间隔、光滑退刀槽与偏心锁槽线。
class _VinylDiscPainter extends CustomPainter {
  const _VinylDiscPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2;

    // 1. 黑胶底色 - 中心略亮、边缘沉下去的径向渐变
    final vinylPaint = Paint()
      ..shader = const RadialGradient(
        colors: [
          Color(0xFF24252A),
          Color(0xFF15161A),
          Color(0xFF0D0E11),
          Color(0xFF08090B),
        ],
        stops: [0.0, 0.48, 0.84, 1.0],
      ).createShader(Rect.fromCircle(center: center, radius: radius));
    canvas.drawCircle(center, radius, vinylPaint);

    // 2. 音轨沟槽区（0.545R ~ 0.965R）
    final grooveStart = radius * 0.545;
    final grooveEnd = radius * 0.965;
    final groovePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.9;
    for (double r = grooveStart; r < grooveEnd; r += 2.15) {
      final t = (r - grooveStart) / (grooveEnd - grooveStart);
      // 周期性留出更宽的音轨分隔带
      if ((t * 5.0) % 1.0 > 0.91) {
        continue;
      }
      final density = 0.5 + 0.3 * math.sin(r * 1.2);
      if (density < 0.35) continue;

      final wave = 0.5 + 0.5 * math.sin(r * 0.9);
      final baseAlpha = 0.032 + 0.056 * wave * (1.0 - t * 0.35);
      final layerVariation = 0.012 * math.sin(t * 11.0);
      final alpha = (baseAlpha + layerVariation).clamp(0.0, 0.11);
      groovePaint.color = Colors.white.withValues(alpha: alpha);
      canvas.drawCircle(center, r, groovePaint);
    }

    // 3. 内圈光滑退刀槽（Dead Wax：0.456R ~ 0.545R）
    final labelRadius = radius * (VinylRecord.labelSizeFactor / 0.964);
    final deadWaxOuter = grooveStart;
    final deadWaxWidth = deadWaxOuter - labelRadius;
    canvas.drawCircle(
      center,
      labelRadius + deadWaxWidth * 0.5,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = deadWaxWidth
        ..color = const Color(0xFF090A0D),
    );
    // 退刀槽外沿分隔细环与极微偏心锁槽线
    canvas.drawCircle(
      center,
      deadWaxOuter,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.9
        ..color = Colors.white.withValues(alpha: 0.07),
    );
    canvas.drawCircle(
      center + const Offset(0.6, 0.2),
      labelRadius + deadWaxWidth * 0.48,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.7
        ..color = Colors.white.withValues(alpha: 0.09),
    );

    // 4. 外沿导音斜边收边
    canvas.drawCircle(
      center,
      radius - 1.5,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.0
        ..color = Colors.black.withValues(alpha: 0.65),
    );
    canvas.drawCircle(
      center,
      radius - 4.0,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0
        ..color = Colors.white.withValues(alpha: 0.07),
    );

    // 5. 封面边缘柔和内嵌阴影与细描边
    canvas.drawCircle(
      center,
      labelRadius + 2.0,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4.0
        ..color = Colors.black.withValues(alpha: 0.48)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
    );
    canvas.drawCircle(
      center,
      labelRadius + 0.5,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0
        ..color = Colors.white.withValues(alpha: 0.11),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// 固定环境光照扇形高光层：不随唱片旋转，裁切在黑胶沟槽环域内。
class _VinylSheenPainter extends CustomPainter {
  const _VinylSheenPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2;
    final innerRadius = radius * (VinylRecord.labelSizeFactor / 0.964) + 1.0;

    final discPath = Path()
      ..addOval(Rect.fromCircle(center: center, radius: radius - 1.5));
    final labelCutout = Path()
      ..addOval(Rect.fromCircle(center: center, radius: innerRadius));
    final ringPath =
        Path.combine(PathOperation.difference, discPath, labelCutout);

    canvas.save();
    canvas.clipPath(ringPath);

    // 各向异性锥形扫光（模拟左上主光源与右下辅反光）
    final sweepRect = Rect.fromCircle(center: center, radius: radius);
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..shader = const SweepGradient(
          colors: [
            Color(0x00FFFFFF),
            Color(0x16FFFFFF),
            Color(0x04FFFFFF),
            Color(0x00FFFFFF),
            Color(0x00FFFFFF),
            Color(0x0DFFFFFF),
            Color(0x02FFFFFF),
            Color(0x00FFFFFF),
          ],
          stops: [0.0, 0.11, 0.22, 0.30, 0.52, 0.62, 0.72, 1.0],
          transform: GradientRotation(-math.pi * 0.85),
        ).createShader(sweepRect),
    );

    // 固定角度的外圈高光弧线
    final arcPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7);
    arcPaint
      ..color = const Color(0x14FFFFFF)
      ..strokeWidth = radius * 0.14;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius * 0.82),
      -math.pi * 0.80,
      math.pi * 0.38,
      false,
      arcPaint,
    );
    arcPaint
      ..color = const Color(0x0BFFFFFF)
      ..strokeWidth = radius * 0.10;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius * 0.78),
      math.pi * 0.22,
      math.pi * 0.32,
      false,
      arcPaint,
    );

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// 盖在圆形封面之上的黑胶纸标压痕环、克制中心轴孔与拉丝金属转轴顶针。
class _VinylSpindlePainter extends CustomPainter {
  const _VinylSpindlePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2;
    final labelRadius = radius * (VinylRecord.labelSizeFactor / 0.964);

    // 封面外缘压纹描边
    canvas.drawCircle(
      center,
      labelRadius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = Colors.black.withValues(alpha: 0.24),
    );

    // 经典黑胶纸标内压痕双细线（半径约 0.31R）
    canvas.drawCircle(
      center,
      radius * 0.31,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.8
        ..color = Colors.black.withValues(alpha: 0.12),
    );
    canvas.drawCircle(
      center,
      radius * 0.31 + 0.8,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.6
        ..color = Colors.white.withValues(alpha: 0.10),
    );

    // 缩小后的中心压纹套环（减少对封面主体人物/书法的遮挡）
    canvas.drawCircle(
      center,
      radius * 0.038,
      Paint()..color = const Color(0xFF1A1C22).withValues(alpha: 0.85),
    );
    canvas.drawCircle(
      center,
      radius * 0.038,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.9
        ..color = Colors.white.withValues(alpha: 0.26),
    );

    // 中心轴孔
    canvas.drawCircle(
      center,
      radius * 0.020,
      Paint()..color = const Color(0xFF0A0B0E),
    );

    // 拉丝银金属转轴顶针与左上微高光
    final spindleRadius = radius * 0.013;
    canvas.drawCircle(
      center,
      spindleRadius,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFE7EBF2), Color(0xFF7D8594)],
        ).createShader(Rect.fromCircle(center: center, radius: spindleRadius)),
    );
    canvas.drawCircle(
      center + Offset(-spindleRadius * 0.32, -spindleRadius * 0.32),
      spindleRadius * 0.28,
      Paint()..color = Colors.white.withValues(alpha: 0.72),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// 唱臂装饰 - 金属唱臂,播放时落下、暂停时停靠在一体式底座搁架上。
class _Tonearm extends StatefulWidget {
  const _Tonearm({
    required this.playing,
    required this.rotationAngle,
    required this.progress,
    required this.size,
    this.trackKey,
  });

  final bool playing;
  final double rotationAngle;
  final double progress;
  final double size;
  final Object? trackKey;

  @override
  State<_Tonearm> createState() => _TonearmState();
}

/// 唱臂状态：仅驱动抬落摆动（_cueController），落稳后稳态播放零重绘。
class _TonearmState extends State<_Tonearm> with SingleTickerProviderStateMixin {
  late final AnimationController _cueController;
  late final Animation<double> _cueAnimation;

  @override
  void initState() {
    super.initState();
    _cueController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 620),
      value: widget.playing ? 1.0 : 0.0,
    );
    _cueAnimation = CurvedAnimation(
      parent: _cueController,
      curve: Curves.easeInOutCubic,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncAnimation();
  }

  void _syncAnimation() {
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
  }

  @override
  void didUpdateWidget(_Tonearm oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.playing != oldWidget.playing) {
      _syncAnimation();
    } else if (widget.playing &&
        widget.trackKey != null &&
        oldWidget.trackKey != null &&
        widget.trackKey != oldWidget.trackKey &&
        !MediaQuery.disableAnimationsOf(context)) {
      // 换盘时轻微抬臂再重新落针
      _cueController.forward(from: 0.45);
    }
  }

  @override
  void dispose() {
    _cueController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final parkedDeg = -(widget.rotationAngle * 0.55).clamp(8.5, 13.0);

    return Stack(
      children: [
        // 静态一体式唱臂底座与搁架（永不重绘）
        Positioned.fill(
          child: RepaintBoundary(
            child: CustomPaint(
              size: Size.square(widget.size),
              painter: _TonearmBasePainter(parkedAngleDeg: parkedDeg),
            ),
          ),
        ),
        // 动态旋转唱臂（仅抬落与进度变化时重绘）
        Positioned.fill(
          child: RepaintBoundary(
            child: AnimatedBuilder(
              animation: _cueAnimation,
              builder: (context, _) {
                const playingOuterAngle = 0.5;
                const playingInnerAngle = 14.0;
                final progressAngle =
                    playingOuterAngle +
                    (playingInnerAngle - playingOuterAngle) *
                        widget.progress.clamp(0.0, 1.0);
                final cue = _cueAnimation.value;
                // 落针末段增加一次性轻微触盘阻尼微弹，落稳后归零
                final settleBounce =
                    cue > 0.84 && cue < 1.0
                        ? math.sin((cue - 0.84) / 0.16 * math.pi) * 0.45
                        : 0.0;
                final currentAngleDeg =
                    lerpDouble(parkedDeg, progressAngle, cue)! + settleBounce;

                return CustomPaint(
                  size: Size.square(widget.size),
                  painter: _TonearmArmPainter(
                    angleRadians: currentAngleDeg * math.pi / 180.0,
                    liftProgress: cue,
                  ),
                );
              },
            ),
          ),
        ),
      ],
    );
  }
}

/// 唱臂固定底座与一体式延伸搁架画笔。
class _TonearmBasePainter extends CustomPainter {
  const _TonearmBasePainter({required this.parkedAngleDeg});

  final double parkedAngleDeg;

  @override
  void paint(Canvas canvas, Size size) {
    final u = size.width;
    final s = u / 290.0;
    final pivot = Offset(u * 0.935, u * 0.085);
    final parkedRad = parkedAngleDeg * math.pi / 180.0;

    // 计算搁架在画布上的世界坐标（位于 S 臂前段附近，与底座连成一体）
    final cosA = math.cos(parkedRad);
    final sinA = math.sin(parkedRad);
    const localRestX = -0.013;
    const localRestY = 0.183;
    final restWorld = Offset(
      pivot.dx + (localRestX * cosA - localRestY * sinA) * u,
      pivot.dy + (localRestX * sinA + localRestY * cosA) * u,
    );

    // 1. 底座与一体式托板投影
    final bridgePath = Path()
      ..moveTo(pivot.dx - 7.0 * s, pivot.dy + 6.0 * s)
      ..lineTo(pivot.dx + 8.5 * s, pivot.dy + 5.0 * s)
      ..lineTo(restWorld.dx + 4.5 * s, restWorld.dy)
      ..lineTo(restWorld.dx - 4.5 * s, restWorld.dy)
      ..close();

    canvas.drawCircle(
      pivot + Offset(0, 4.0 * s),
      20.0 * s,
      Paint()
        ..color = Colors.black.withValues(alpha: 0.30)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, 7.0 * s),
    );
    canvas.drawPath(
      bridgePath.shift(Offset(0, 3.0 * s)),
      Paint()
        ..color = Colors.black.withValues(alpha: 0.24)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, 4.0 * s),
    );

    // 2. 底座到搁架的金属连接托板（消除悬浮感）
    final bridgeBounds = bridgePath.getBounds();
    canvas.drawPath(
      bridgePath,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF343842), Color(0xFF1D2026)],
        ).createShader(bridgeBounds),
    );
    canvas.drawPath(
      bridgePath,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.8 * s
        ..color = Colors.white.withValues(alpha: 0.16),
    );

    // 3. 圆形底座主体
    final baseRect = Rect.fromCircle(center: pivot, radius: 20.0 * s);
    canvas.drawCircle(
      pivot,
      20.0 * s,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF3B4049), Color(0xFF1B1E24)],
        ).createShader(baseRect),
    );
    canvas.drawCircle(
      pivot,
      19.5 * s,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0 * s
        ..color = Colors.white.withValues(alpha: 0.24),
    );
    canvas.drawCircle(
      pivot,
      14.4 * s,
      Paint()..color = const Color(0xFF13151A),
    );
    canvas.drawCircle(
      pivot,
      12.6 * s,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4 * s
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFDCE1EA), Color(0xFF6C7380)],
        ).createShader(Rect.fromCircle(center: pivot, radius: 12.6 * s)),
    );

    // 4. 搁架托柱与银色 U 型卡扣
    canvas.drawCircle(
      restWorld,
      5.2 * s,
      Paint()..color = const Color(0xFF242830),
    );
    canvas.drawCircle(
      restWorld,
      4.9 * s,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.8 * s
        ..color = Colors.white.withValues(alpha: 0.18),
    );
    canvas.save();
    canvas.translate(restWorld.dx, restWorld.dy);
    canvas.rotate(parkedRad);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset.zero, width: 7.4 * s, height: 4.2 * s),
        Radius.circular(1.4 * s),
      ),
      Paint()..color = const Color(0xFF1B1E24),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(3.1 * s, 0),
          width: 2.0 * s,
          height: 5.2 * s,
        ),
        Radius.circular(1.0 * s),
      ),
      Paint()..color = const Color(0xFFB8C0CC),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_TonearmBasePainter oldDelegate) =>
      oldDelegate.parkedAngleDeg != parkedAngleDeg;
}

/// 精密 Hi-Fi S 形金属唱臂动态画笔：
/// 动态投影、后置配重锤与刻度环、S 形拉丝铝臂管、锁紧套环、异形唱头壳与万向节轴承桥。
class _TonearmArmPainter extends CustomPainter {
  const _TonearmArmPainter({
    required this.angleRadians,
    required this.liftProgress,
  });

  final double angleRadians;
  final double liftProgress;

  @override
  void paint(Canvas canvas, Size size) {
    final u = size.width;
    final s = u / 290.0;
    final pivot = Offset(u * 0.935, u * 0.085);

    // 几何路径与角度定义（以 pivot 为局部原点）
    final cwEnd = Offset(0.026 * u, -0.090 * u);
    final collarPos = Offset(-0.024 * u, 0.528 * u);
    final c1 = Offset(-0.046 * u, 0.170 * u);
    final c2 = Offset(0.040 * u, 0.378 * u);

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
    final shadowAlpha = lerpDouble(0.24, 0.35, liftProgress)!;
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
          center: Offset(0, -0.058 * u),
          width: 15.0 * s,
          height: 17.2 * s,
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
      center: Offset(0, -0.058 * u),
      width: 15.0 * s,
      height: 17.2 * s,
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
      center: Offset(0, -0.058 * u + 6.2 * s),
      width: 15.2 * s,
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
      Offset(0.08 * u, 0.55 * u),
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

    final slotPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0 * s
      ..strokeCap = StrokeCap.round
      ..color = Colors.black.withValues(alpha: 0.45);
    canvas.drawLine(
      Offset(-2.0 * s, 9.5 * s),
      Offset(-2.0 * s, 15.5 * s),
      slotPaint,
    );
    canvas.drawLine(
      Offset(2.0 * s, 9.5 * s),
      Offset(2.0 * s, 15.5 * s),
      slotPaint,
    );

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
      9.4 * s,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF353A44), Color(0xFF1D2026)],
        ).createShader(Rect.fromCircle(center: Offset.zero, radius: 9.4 * s)),
    );
    canvas.drawCircle(
      Offset.zero,
      9.2 * s,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.8 * s
        ..color = Colors.white.withValues(alpha: 0.22),
    );

    final pinPaint = Paint()..color = const Color(0xFFC4CBD6);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(-9.0 * s, 0),
          width: 3.0 * s,
          height: 2.2 * s,
        ),
        Radius.circular(0.8 * s),
      ),
      pinPaint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(9.0 * s, 0),
          width: 3.0 * s,
          height: 2.2 * s,
        ),
        Radius.circular(0.8 * s),
      ),
      pinPaint,
    );

    canvas.drawCircle(
      Offset.zero,
      5.2 * s,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFF4F6FA), Color(0xFF8B92A0)],
        ).createShader(Rect.fromCircle(center: Offset.zero, radius: 5.2 * s)),
    );
    canvas.drawCircle(
      Offset.zero,
      1.8 * s,
      Paint()..color = const Color(0xFF1E2128),
    );
    canvas.drawCircle(
      Offset(-1.5 * s, -1.5 * s),
      0.95 * s,
      Paint()..color = Colors.white.withValues(alpha: 0.65),
    );

    canvas.restore();
  }

  @override
  bool shouldRepaint(_TonearmArmPainter oldDelegate) =>
      oldDelegate.angleRadians != angleRadians ||
      oldDelegate.liftProgress != liftProgress;
}
