import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart' show SchedulerBinding, Ticker;

/// 黑胶唱片装饰组件，带物理启停惯性、固定环境光影、一体式底座唱臂与横滑切歌交互。
class VinylRecord extends StatefulWidget {
  /// 黑胶盘面相对外托盘直径的比例（300 / 312 ≈ 0.9615，外圈留约 6dp 磨砂托盘边）。
  static const double discSizeFactor = 0.9615;

  /// 中心封面标签边长占组件总边长的比例（对应黑胶盘面约 61.3%，312dp 托盘下约 184dp 封面，外留 ~58dp 密纹区）。
  static const double labelSizeFactor = 0.59;

  /// 中心封面标签相对黑胶盘面直径的比例。
  static const double labelDiscRatio = labelSizeFactor / discSizeFactor;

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
    final discSize = widget.size * VinylRecord.discSizeFactor;

    Widget discStack = Stack(
      alignment: Alignment.center,
      clipBehavior: Clip.none,
      children: [
        // 投影、光晕、托盘和同心盘纹共享静态绘制层。
        RepaintBoundary(
          child: SizedBox.square(
            dimension: widget.size,
            child: CustomPaint(
              painter: _VinylPlatterPainter(
                isDark: isDark,
                haloColors: widget.haloColors,
              ),
              child: Center(
                child: CustomPaint(
                  size: Size.square(discSize),
                  painter: const _VinylDiscPainter(),
                ),
              ),
            ),
          ),
        ),
        _RotatingVinylLabel(
          size: discSize,
          playing: widget.playing,
          duration: widget.rotationDuration,
          child: widget.child,
        ),
        // 主轴和环境光高光固定在唱片中心及沟槽上方。
        IgnorePointer(
          child: RepaintBoundary(
            child: CustomPaint(
              size: Size.square(discSize),
              painter: const _VinylSpindlePainter(),
              foregroundPainter: const _VinylSheenPainter(),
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
            // 4. 精致金属唱臂装配体（与原型 1:1 几何一致）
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
    final discRadius = size.width * VinylRecord.discSizeFactor * 0.5;

    // 1. 封面主色环境光晕（柔化黑胶圆盘与背景的边缘过渡）
    if (haloColors.isNotEmpty) {
      final primary = haloColors.first;
      final secondary = haloColors[1 % haloColors.length];
      final glowAlpha = isDark ? 0.22 : 0.12;
      final haloRadius = platterRadius * 1.16;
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

    // 2. 双层柔和落影（托盘下方的立体浮起感）
    final shadowColor = isDark
        ? Colors.black
        : const Color(0xFF182234);
    canvas.drawCircle(
      center + Offset(0, size.width * 0.072),
      platterRadius * 0.96,
      Paint()
        ..color = shadowColor.withValues(alpha: isDark ? 0.36 : 0.18)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 26),
    );
    canvas.drawCircle(
      center + Offset(0, size.width * 0.026),
      platterRadius * 0.985,
      Paint()
        ..color = shadowColor.withValues(alpha: isDark ? 0.28 : 0.11)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12),
    );

    // 3. 外圈半透明磨砂玻璃托盘底盘（浅雾蓝磨砂质感）
    final platterRect = Rect.fromCircle(center: center, radius: platterRadius);
    canvas.drawCircle(
      center,
      platterRadius,
      Paint()
        ..shader = LinearGradient(
          begin: const Alignment(-0.75, -0.85),
          end: const Alignment(0.75, 0.85),
          colors: isDark
              ? [
                  Colors.white.withValues(alpha: 0.14),
                  Colors.white.withValues(alpha: 0.06),
                  Colors.white.withValues(alpha: 0.09),
                ]
              : [
                  Colors.white.withValues(alpha: 0.58),
                  const Color(0xFFD2DCEC).withValues(alpha: 0.36),
                  const Color(0xFF94A2B8).withValues(alpha: 0.42),
                ],
          stops: const [0.0, 0.48, 1.0],
        ).createShader(platterRect),
    );

    // 托盘外沿微光内倒角（左上亮、右下暗）
    canvas.drawCircle(
      center,
      platterRadius - 0.75,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.3
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: isDark
              ? [
                  Colors.white.withValues(alpha: 0.22),
                  Colors.white.withValues(alpha: 0.04),
                ]
              : [
                  Colors.white.withValues(alpha: 0.82),
                  const Color(0xFF323E52).withValues(alpha: 0.20),
                ],
        ).createShader(platterRect),
    );

    // 深色模式下于托盘环上点缀克制的测速频闪刻度点
    if (isDark) {
      final platterStrokeWidth = platterRadius - discRadius;
      final ringRadius = discRadius + platterStrokeWidth * 0.5;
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

/// 随播放惯性旋转的唱片封面标签。
class _RotatingVinylLabel extends StatefulWidget {
  const _RotatingVinylLabel({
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
  State<_RotatingVinylLabel> createState() => _RotatingVinylLabelState();
}

class _RotatingVinylLabelState extends State<_RotatingVinylLabel>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  static const _steadyFrameInterval = Duration(
    microseconds: Duration.microsecondsPerSecond ~/ 30,
  );

  final ValueNotifier<double> _turns = ValueNotifier<double>(0.0);
  late final Ticker _ticker;
  Timer? _steadyWakeup;
  int? _steadyFrame;

  bool _motionEnabled = false;
  double _speed = 0.0;
  Duration? _lastFrameTime;
  Duration? _nextSteadyFrameTime;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onTick);
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _motionEnabled =
        TickerMode.valuesOf(context).enabled &&
        (ModalRoute.isCurrentOf(context) ?? true) &&
        !MediaQuery.disableAnimationsOf(context);
    _syncRotation();
  }

  @override
  void didUpdateWidget(_RotatingVinylLabel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.playing != widget.playing ||
        oldWidget.duration != widget.duration) {
      _syncRotation();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) => _syncRotation();

  @override
  void didChangeAccessibilityFeatures() => _syncRotation();

  void _syncRotation() {
    final binding = WidgetsBinding.instance;
    final lifecycle = binding.lifecycleState;
    final foreground =
        lifecycle == null || lifecycle == AppLifecycleState.resumed;
    final reduceMotion =
        binding.platformDispatcher.accessibilityFeatures.reduceMotion;
    if (!_motionEnabled ||
        !foreground ||
        reduceMotion ||
        widget.duration <= 0) {
      _stopRotation();
      return;
    }
    if (!widget.playing) {
      _cancelSteadyFrame();
    } else if (_steadyWakeup != null || _steadyFrame != null) {
      return;
    }
    if (!_ticker.isActive && (widget.playing || _speed > 0.0)) {
      _ticker.start();
    }
  }

  void _stopRotation() {
    _cancelSteadyFrame();
    _ticker.stop();
    _lastFrameTime = null;
    _speed = 0.0;
  }

  void _cancelSteadyFrame() {
    _steadyWakeup?.cancel();
    _steadyWakeup = null;
    final frame = _steadyFrame;
    if (frame != null) {
      SchedulerBinding.instance.cancelFrameCallbackWithId(frame);
      _steadyFrame = null;
    }
    _nextSteadyFrameTime = null;
  }

  void _onTick(Duration _) {
    final now = SchedulerBinding.instance.currentFrameTimeStamp;
    final previous = _lastFrameTime;
    _lastFrameTime = now;
    if (previous == null || now <= previous) return;
    final delta = now - previous;
    final dtMs = delta.inMicroseconds / Duration.microsecondsPerMillisecond;

    if (widget.playing) {
      _speed = (_speed + dtMs / 480.0).clamp(0.0, 1.0);
    } else {
      _speed = (_speed - dtMs / 520.0).clamp(0.0, 1.0);
    }

    if (_speed == 0.0) {
      _stopRotation();
      return;
    }

    _advance(delta, Curves.easeInOut.transform(_speed));
    if (_speed == 1.0) {
      _ticker.stop();
      _scheduleSteadyFrame(now);
    }
  }

  void _advance(Duration elapsed, double speed) {
    final deltaTurns =
        elapsed.inMicroseconds /
        (widget.duration * Duration.microsecondsPerMillisecond) *
        speed;
    _turns.value = (_turns.value + deltaTurns) % 1.0;
  }

  // 在临近目标时间时才请求屏幕帧，保留匀速的节拍，避免每个 vsync 都唤醒。
  void _scheduleSteadyFrame(Duration now) {
    final deadline = (_nextSteadyFrameTime ?? now) + _steadyFrameInterval;
    final next = deadline > now ? deadline : now + _steadyFrameInterval;
    _nextSteadyFrameTime = next;
    // 提前少许排队，让请求落在目标时刻附近的 vsync 上。
    final delay = next - now - const Duration(milliseconds: 3);
    _steadyWakeup = Timer(delay, () {
      _steadyWakeup = null;
      _steadyFrame = SchedulerBinding.instance.scheduleFrameCallback(
        _onSteadyFrame,
      );
    });
  }

  void _onSteadyFrame(Duration now) {
    _steadyFrame = null;
    final previous = _lastFrameTime;
    if (previous == null) return;
    _lastFrameTime = now;
    if (now > previous) _advance(now - previous, 1.0);
    _scheduleSteadyFrame(now);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _stopRotation();
    _ticker.dispose();
    _turns.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: widget.size,
    child: Flow(
      clipBehavior: Clip.none,
      delegate: _VinylLabelRotation(_turns),
      children: [widget.child],
    ),
  );
}

/// 每帧只更新封面图层的变换，Flow 会复用子组件的绘制层。
class _VinylLabelRotation extends FlowDelegate {
  const _VinylLabelRotation(this.turns) : super(repaint: turns);

  final ValueListenable<double> turns;

  @override
  BoxConstraints getConstraintsForChild(int i, BoxConstraints constraints) =>
      BoxConstraints.tight(constraints.biggest * VinylRecord.labelDiscRatio);

  @override
  void paintChildren(FlowPaintingContext context) {
    final center = context.size.center(Offset.zero);
    final labelCenter = context.getChildSize(0)!.center(Offset.zero);
    final transform = Matrix4.identity()
      ..translateByDouble(center.dx, center.dy, 0, 1)
      ..rotateZ(turns.value * 2.0 * math.pi)
      ..translateByDouble(-labelCenter.dx, -labelCenter.dy, 0, 1);
    context.paintChild(0, transform: transform);
  }

  @override
  bool shouldRepaint(_VinylLabelRotation oldDelegate) =>
      turns != oldDelegate.turns;
}

/// 黑胶盘面的径向底色、同心沟槽和边缘倒角。
class _VinylDiscPainter extends CustomPainter {
  const _VinylDiscPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2;
    final labelRadius = radius * VinylRecord.labelDiscRatio;

    // 1. 黑胶深邃底色
    final vinylPaint = Paint()
      ..shader = const RadialGradient(
        colors: [
          Color(0xFF1A1E26),
          Color(0xFF11141B),
          Color(0xFF0D0F14),
          Color(0xFF090B0F),
        ],
        stops: [0.0, 0.62, 0.86, 1.0],
      ).createShader(Rect.fromCircle(center: center, radius: radius));
    canvas.drawCircle(center, radius, vinylPaint);

    // 2. 细密同心音轨沟槽区（从封面内槽外沿至盘面外缘，占 ~58dp 宽度）
    final grooveStart = labelRadius + 5.5;
    final grooveEnd = radius - 3.0;
    final groovePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.85;
    for (double r = grooveStart; r < grooveEnd; r += 2.05) {
      final ratio = r / radius;
      // 两条克制的音轨分隔暗环（约 73% 与 87% 半径处）
      if ((ratio - 0.734).abs() < 0.011 || (ratio - 0.870).abs() < 0.011) {
        continue;
      }
      final t = ((r - grooveStart) / (grooveEnd - grooveStart)).clamp(0.0, 1.0);
      final wave = 0.5 + 0.5 * math.sin(r * 1.05);
      final alpha = (0.032 + 0.052 * wave * (1.0 - t * 0.25)).clamp(0.02, 0.095);
      groovePaint.color = Colors.white.withValues(alpha: alpha);
      canvas.drawCircle(center, r, groovePaint);
    }

    // 两条音轨分隔暗环微弱高光边
    for (final bandRatio in const [0.734, 0.870]) {
      final bandR = radius * bandRatio;
      canvas.drawCircle(
        center,
        bandR,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.0
          ..color = Colors.black.withValues(alpha: 0.70),
      );
      canvas.drawCircle(
        center,
        bandR + 1.1,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.7
          ..color = Colors.white.withValues(alpha: 0.05),
      );
    }

    // 3. 外沿收边与细微高光
    canvas.drawCircle(
      center,
      radius - 1.2,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..color = Colors.black.withValues(alpha: 0.65),
    );
    canvas.drawCircle(
      center,
      radius - 0.8,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = Colors.white.withValues(alpha: 0.09),
    );

    // 4. 中心封面外圈细腻黑胶内槽过渡 + 1.5dp 微光倒角环
    canvas.drawCircle(
      center,
      labelRadius + 2.8,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5.0
        ..color = const Color(0xFF0A0C11).withValues(alpha: 0.94),
    );
    canvas.drawCircle(
      center,
      labelRadius + 0.75,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = Colors.white.withValues(alpha: 0.34),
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
    final innerRadius = radius * VinylRecord.labelDiscRatio + 1.0;

    final discPath = Path()
      ..addOval(Rect.fromCircle(center: center, radius: radius - 1.0));
    final labelCutout = Path()
      ..addOval(Rect.fromCircle(center: center, radius: innerRadius));
    final ringPath =
        Path.combine(PathOperation.difference, discPath, labelCutout);

    canvas.save();
    canvas.clipPath(ringPath);

    // 静止各向异性斜向扇形反光（约 35° 主高光带与 215° 辅高光带，不随黑胶旋转）
    final sweepRect = Rect.fromCircle(center: center, radius: radius);
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..shader = const SweepGradient(
          colors: [
            Color(0x00FFFFFF),
            Color(0x08FFFFFF),
            Color(0x38FFFFFF),
            Color(0x0AFFFFFF),
            Color(0x00FFFFFF),
            Color(0x00FFFFFF),
            Color(0x08FFFFFF),
            Color(0x2EFFFFFF),
            Color(0x08FFFFFF),
            Color(0x00FFFFFF),
          ],
          stops: [0.0, 0.04, 0.097, 0.153, 0.205, 0.533, 0.561, 0.597, 0.644, 0.706],
          transform: GradientRotation(-math.pi / 2),
        ).createShader(sweepRect),
    );

    // 固定角度的斜向弧面柔光，增强真实黑胶材质反光
    final arcPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7);
    final midGrooveRadius = (innerRadius + radius) * 0.5;
    final grooveWidth = radius - innerRadius;
    arcPaint
      ..color = const Color(0x18FFFFFF)
      ..strokeWidth = grooveWidth * 0.48;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: midGrooveRadius),
      -math.pi * 0.36,
      math.pi * 0.24,
      false,
      arcPaint,
    );
    arcPaint
      ..color = const Color(0x12FFFFFF)
      ..strokeWidth = grooveWidth * 0.38;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: midGrooveRadius),
      math.pi * 0.64,
      math.pi * 0.22,
      false,
      arcPaint,
    );

    canvas.restore();

    // 唱片边缘静止高光与暗部倒角
    canvas.drawCircle(
      center,
      radius - 1.0,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.white.withValues(alpha: 0.26),
            Colors.transparent,
            Colors.black.withValues(alpha: 0.52),
          ],
          stops: const [0.0, 0.48, 1.0],
        ).createShader(Rect.fromCircle(center: center, radius: radius)),
    );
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
    final labelRadius = radius * VinylRecord.labelDiscRatio;

    // 封面外缘微细压纹边
    canvas.drawCircle(
      center,
      labelRadius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0
        ..color = Colors.black.withValues(alpha: 0.22),
    );

    // 中心小巧金属主轴孔（外圈冷银环 + 中灰环 + 深色孔，克制不遮挡封面主体）
    canvas.drawCircle(
      center,
      radius * 0.040,
      Paint()..color = const Color(0xFFD4DFEE).withValues(alpha: 0.90),
    );
    canvas.drawCircle(
      center,
      radius * 0.031,
      Paint()..color = const Color(0xFF8C99AE),
    );
    canvas.drawCircle(
      center,
      radius * 0.020,
      Paint()..color = const Color(0xFF131720),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// 精致金属唱臂：1:1 还原原型设计（顶部金属配重、多层同心轴承底座、拉丝银色弯管、黑色唱头与玫瑰红唱针圆点）。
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
      duration: const Duration(milliseconds: 600),
      value: widget.playing ? 1.0 : 0.0,
    );
    _cueAnimation = CurvedAnimation(
      parent: _cueController,
      curve: const Cubic(0.34, 1.16, 0.64, 1.0),
      reverseCurve: Curves.easeOutCubic,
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
    const parkedDeg = -22.0;

    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _cueAnimation,
        builder: (context, _) {
          // 播放时落针在右侧 58dp 黑色密纹中段（0° ~ 3° 微幅推进），绝不遮挡中心 184dp 封面
          const playingOuterAngle = 0.0;
          const playingInnerAngle = 3.0;
          final progressAngle =
              playingOuterAngle +
              (playingInnerAngle - playingOuterAngle) *
                  widget.progress.clamp(0.0, 1.0);
          final cue = _cueAnimation.value;
          final currentAngleDeg = lerpDouble(parkedDeg, progressAngle, cue)!;

          return CustomPaint(
            size: Size.square(widget.size),
            painter: _TonearmArmPainter(
              angleRadians: currentAngleDeg * math.pi / 180.0,
            ),
          );
        },
      ),
    );
  }
}

/// 精致金属唱臂画笔：与原型 SVG 几何坐标、金属渐变与柔和阴影一致。
class _TonearmArmPainter extends CustomPainter {
  const _TonearmArmPainter({required this.angleRadians});

  final double angleRadians;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 312.0;
    // 对应原型 312×312 舞台下 top: -14, right: -22, width: 110, transform-origin: (72, 34)
    final pivot = Offset(296.0 * s, 20.0 * s);

    final cwRect = Rect.fromLTWH(-7.0 * s, -28.0 * s, 14.0 * s, 17.0 * s);
    final cwRRect = RRect.fromRectAndRadius(cwRect, Radius.circular(3.2 * s));

    final armPath = Path()
      ..moveTo(0, 0)
      ..lineTo(-2.0 * s, 90.0 * s)
      ..quadraticBezierTo(-3.0 * s, 114.0 * s, -16.0 * s, 130.0 * s)
      ..lineTo(-23.0 * s, 139.0 * s);

    final headshellOrigin = Offset(-30.0 * s, 132.0 * s);
    const headshellAngle = 36.0 * math.pi / 180.0;
    final headshellRRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(0, 0, 13.0 * s, 22.0 * s),
      Radius.circular(3.2 * s),
    );

    // ------------------------------------------------------------------
    // 1. 投射在黑胶上的柔和阴影（dx: -6, dy: 9, blur: 4.5, #0B0F1A 34%）
    // ------------------------------------------------------------------
    final shadowPaint = Paint()
      ..color = const Color(0xFF0B0F1A).withValues(alpha: 0.34)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, 4.5 * s);
    final shadowStrokePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4.4 * s
      ..strokeCap = StrokeCap.round
      ..color = const Color(0xFF0B0F1A).withValues(alpha: 0.34)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, 4.5 * s);

    canvas.save();
    canvas.translate(pivot.dx - 6.0 * s, pivot.dy + 9.0 * s);
    canvas.rotate(angleRadians);
    canvas.drawRRect(cwRRect, shadowPaint);
    canvas.drawCircle(Offset.zero, 18.0 * s, shadowPaint);
    canvas.drawPath(armPath, shadowStrokePaint);
    canvas.save();
    canvas.translate(headshellOrigin.dx, headshellOrigin.dy);
    canvas.rotate(headshellAngle);
    canvas.drawRRect(headshellRRect, shadowPaint);
    canvas.restore();
    canvas.restore();

    // ------------------------------------------------------------------
    // 2. 唱臂主体装配体（以 pivot 为旋转中心）
    // ------------------------------------------------------------------
    canvas.save();
    canvas.translate(pivot.dx, pivot.dy);
    canvas.rotate(angleRadians);

    // 顶部金属配重块
    canvas.drawRRect(cwRRect, Paint()..color = const Color(0xFF2A3242));
    canvas.drawRRect(
      cwRRect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.9 * s
        ..color = Colors.white.withValues(alpha: 0.24),
    );
    canvas.drawLine(
      Offset(-7.0 * s, -22.0 * s),
      Offset(7.0 * s, -22.0 * s),
      Paint()
        ..strokeWidth = 0.8 * s
        ..color = Colors.white.withValues(alpha: 0.16),
    );

    // 多层同心金属轴承底座（外圈与中环）
    canvas.drawCircle(
      Offset.zero,
      18.0 * s,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(-0.24, -0.36),
          radius: 0.85,
          colors: [Color(0xFF4C566A), Color(0xFF232936), Color(0xFF141821)],
          stops: [0.0, 0.68, 1.0],
        ).createShader(Rect.fromCircle(center: Offset.zero, radius: 18.0 * s)),
    );
    canvas.drawCircle(
      Offset.zero,
      18.0 * s,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.3 * s
        ..color = Colors.white.withValues(alpha: 0.40),
    );
    canvas.drawCircle(
      Offset.zero,
      12.0 * s,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0 * s
        ..color = Colors.white.withValues(alpha: 0.20),
    );

    // 拉丝银色弯管
    final armBounds = Rect.fromLTRB(-25.0 * s, 0, 2.0 * s, 142.0 * s);
    canvas.drawPath(
      armPath,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4.4 * s
        ..strokeCap = StrokeCap.round
        ..shader = const LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [Color(0xFFB0BACB), Color(0xFFF8FAFD), Color(0xFF8793A6)],
          stops: [0.0, 0.48, 1.0],
        ).createShader(armBounds),
    );

    // 轴承中心银白帽与深色轴芯
    canvas.drawCircle(
      Offset.zero,
      6.0 * s,
      Paint()..color = const Color(0xFFE6ECF5),
    );
    canvas.drawCircle(
      Offset.zero,
      2.6 * s,
      Paint()..color = const Color(0xFF1F2533),
    );

    // 黑色唱头 + 顶部金属装饰条 + 玫瑰红唱针圆点
    canvas.save();
    canvas.translate(headshellOrigin.dx, headshellOrigin.dy);
    canvas.rotate(headshellAngle);
    canvas.drawRRect(headshellRRect, Paint()..color = const Color(0xFF1C222D));
    canvas.drawRRect(
      headshellRRect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0 * s
        ..color = Colors.white.withValues(alpha: 0.30),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(3.2 * s, 4.5 * s, 6.6 * s, 2.6 * s),
        Radius.circular(1.0 * s),
      ),
      Paint()..color = const Color(0xFF95A0B2).withValues(alpha: 0.55),
    );
    canvas.drawCircle(
      Offset(6.5 * s, 17.0 * s),
      2.1 * s,
      Paint()..color = const Color(0xFFE5485B),
    );
    canvas.restore();

    canvas.restore();
  }

  @override
  bool shouldRepaint(_TonearmArmPainter oldDelegate) =>
      oldDelegate.angleRadians != angleRadians;
}
