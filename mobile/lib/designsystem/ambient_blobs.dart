import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:noramusic/designsystem/nora_theme.dart';

/// 背景氛围光斑：3 个 320px 模糊圆（蓝/青），26/32/38s 交替漂移。
/// 深色模式下形成"顶部浓蓝向下消散"的观感，浅色模式几乎不可见。
class AmbientBlobs extends StatefulWidget {
  const AmbientBlobs({super.key});

  @override
  State<AmbientBlobs> createState() => _AmbientBlobsState();
}

class _AmbientBlobsState extends State<AmbientBlobs>
    with TickerProviderStateMixin {
  late final AnimationController _c1;
  late final AnimationController _c2;
  late final AnimationController _c3;

  @override
  void initState() {
    super.initState();
    _c1 = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 26),
    )..repeat(reverse: true);
    _c2 = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 32),
    )..repeat(reverse: true);
    _c3 = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 38),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _c1.dispose();
    _c2.dispose();
    _c3.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final background = NoraThemeExtension.of(context).backgroundGradient.first;
    final darkOpacity = ((1 - background.computeLuminance()) * 2).clamp(
      0.0,
      1.0,
    );
    return RepaintBoundary(
      child: Stack(
        children: [
          _blob(
            _c1,
            const Color(0xFF3B82F6),
            0.03 + 0.42 * darkOpacity,
            const Offset(-80, -60),
            const Offset(70, 50),
            1.15,
          ),
          _blob(
            _c2,
            const Color(0xFF22D3EE),
            0.03 + 0.42 * darkOpacity,
            null,
            const Offset(-60, -70),
            1.1,
          ),
          _blob(
            _c3,
            const Color(0xFF0EA5E9),
            0.025 + 0.275 * darkOpacity,
            const Offset(80, 320),
            const Offset(-50, 60),
            0.85,
          ),
        ],
      ),
    );
  }

  Widget _blob(
    AnimationController ctl,
    Color color,
    double opacity,
    Offset? base,
    Offset delta,
    double scale,
  ) {
    return AnimatedBuilder(
      animation: ctl,
      builder: (context, _) {
        final t = Curves.easeInOut.transform(ctl.value);
        return Positioned(
          left: base == null ? null : base.dx + delta.dx * t,
          top: base == null ? null : base.dy + delta.dy * t,
          right: base == null ? -80 + delta.dx * t : null,
          bottom: base == null ? -60 + delta.dy * t : null,
          child: ImageFiltered(
            imageFilter: ImageFilter.blur(sigmaX: 45, sigmaY: 45),
            child: Transform.scale(
              scale: 1 + (scale - 1) * t,
              child: Container(
                width: 320,
                height: 320,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: color.withValues(alpha: opacity),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
