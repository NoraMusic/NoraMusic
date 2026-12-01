import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// 背景氛围光斑：3 个柔和径向渐变光斑缓慢漂移。
/// 使用零离屏高斯模糊的 RadialGradient + 路由转场自动暂停，
/// 避免转场期间触发全屏重绘与 SaveLayer 开销。
class AmbientBlobs extends StatefulWidget {
  /// 创建背景氛围光斑组件；[opacityScale] 用于在无 Opacity SaveLayer 下缩放整体强度。
  const AmbientBlobs({
    super.key,
    required this.animate,
    this.opacityScale = 1.0,
  });

  /// 整体不透明度缩放系数（0.0–1.0）。
  final double opacityScale;
  final bool animate;

  /// 创建管理光斑漂移动画的状态。
  @override
  State<AmbientBlobs> createState() => _AmbientBlobsState();
}

/// 单一低频控制器驱动 3 个相位错开的光斑，并在路由转场期间自动暂停。
class _AmbientBlobsState extends State<AmbientBlobs>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  Animation<double>? _primaryAnim;
  Animation<double>? _secondaryAnim;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 32),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    final nextPrimary = route?.animation;
    final nextSecondary = route?.secondaryAnimation;
    if (_primaryAnim != nextPrimary) {
      _primaryAnim?.removeStatusListener(_onRouteAnimationStatus);
      _primaryAnim = nextPrimary;
      _primaryAnim?.addStatusListener(_onRouteAnimationStatus);
    }
    if (_secondaryAnim != nextSecondary) {
      _secondaryAnim?.removeStatusListener(_onRouteAnimationStatus);
      _secondaryAnim = nextSecondary;
      _secondaryAnim?.addStatusListener(_onRouteAnimationStatus);
    }
    _syncAnimation();
  }

  void _onRouteAnimationStatus(AnimationStatus status) {
    _syncAnimation();
  }

  @override
  void didUpdateWidget(AmbientBlobs oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.animate != widget.animate) _syncAnimation();
  }

  void _syncAnimation() {
    if (!mounted) return;
    final routeAnimating =
        (_primaryAnim?.isAnimating ?? false) ||
        (_secondaryAnim?.isAnimating ?? false);
    if (!widget.animate || routeAnimating) {
      if (_controller.isAnimating) {
        _controller.stop();
      }
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _primaryAnim?.removeStatusListener(_onRouteAnimationStatus);
    _secondaryAnim?.removeStatusListener(_onRouteAnimationStatus);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final isDark = tokens.brightness == Brightness.dark;
    final accentColor = tokens.colors.accent;
    final hue = HSLColor.fromColor(accentColor).hue;

    final color1 = accentColor;
    final color2 = HSLColor.fromColor(accentColor)
        .withHue((hue + 30) % 360)
        .toColor();
    final color3 = HSLColor.fromColor(accentColor)
        .withHue((hue - 20) % 360)
        .toColor();

    const baseOpacity = 0.18;
    final darkBoost = isDark ? 0.35 : 0.0;
    final scale = widget.opacityScale.clamp(0.0, 1.0);
    final opacity1 = ((baseOpacity + 0.42 * darkBoost) * scale).clamp(0.0, 1.0);
    final opacity2 = ((baseOpacity + 0.42 * darkBoost) * scale).clamp(0.0, 1.0);
    final opacity3 =
        ((baseOpacity * 0.8 + 0.275 * darkBoost) * scale).clamp(0.0, 1.0);

    return RepaintBoundary(
      child: CustomPaint(
        size: Size.infinite,
        isComplex: true,
        painter: _AmbientBlobsPainter(
          animation: _controller,
          color1: color1,
          color2: color2,
          color3: color3,
          opacity1: opacity1,
          opacity2: opacity2,
          opacity3: opacity3,
        ),
      ),
    );
  }
}

class _AmbientBlobsPainter extends CustomPainter {
  _AmbientBlobsPainter({
    required this.animation,
    required this.color1,
    required this.color2,
    required this.color3,
    required this.opacity1,
    required this.opacity2,
    required this.opacity3,
  }) : super(repaint: animation);

  final Animation<double> animation;
  final Color color1;
  final Color color2;
  final Color color3;
  final double opacity1;
  final double opacity2;
  final double opacity3;

  @override
  void paint(Canvas canvas, Size size) {
    final angle = animation.value * 2.0 * math.pi;
    final t1 = 0.5 + 0.5 * math.sin(angle);
    final t2 = 0.5 + 0.5 * math.cos(angle * 1.0 + 1.1);
    final t3 = 0.5 + 0.5 * math.sin(angle * 1.0 + 2.4);

    _drawBlob(
      canvas,
      center: Offset(80.0 + 70.0 * t1, 100.0 + 50.0 * t1),
      radius: 250.0 * (1.0 + 0.12 * t1),
      color: color1,
      opacity: opacity1,
    );
    _drawBlob(
      canvas,
      center: Offset(size.width - 80.0 - 60.0 * t2, size.height - 100.0 - 70.0 * t2),
      radius: 250.0 * (1.0 + 0.10 * t2),
      color: color2,
      opacity: opacity2,
    );
    _drawBlob(
      canvas,
      center: Offset(240.0 - 50.0 * t3, 480.0 + 60.0 * t3),
      radius: 230.0 * (0.88 + 0.10 * t3),
      color: color3,
      opacity: opacity3,
    );
  }

  void _drawBlob(
    Canvas canvas, {
    required Offset center,
    required double radius,
    required Color color,
    required double opacity,
  }) {
    if (opacity <= 0.001) return;
    final rect = Rect.fromCircle(center: center, radius: radius);
    final paint = Paint()
      ..shader = RadialGradient(
        colors: [
          color.withValues(alpha: opacity),
          color.withValues(alpha: opacity * 0.52),
          color.withValues(alpha: opacity * 0.16),
          color.withValues(alpha: 0.0),
        ],
        stops: const [0.0, 0.36, 0.70, 1.0],
      ).createShader(rect);
    canvas.drawCircle(center, radius, paint);
  }

  @override
  bool shouldRepaint(covariant _AmbientBlobsPainter oldDelegate) =>
      oldDelegate.color1 != color1 ||
      oldDelegate.color2 != color2 ||
      oldDelegate.color3 != color3 ||
      oldDelegate.opacity1 != opacity1 ||
      oldDelegate.opacity2 != opacity2 ||
      oldDelegate.opacity3 != opacity3;
}
