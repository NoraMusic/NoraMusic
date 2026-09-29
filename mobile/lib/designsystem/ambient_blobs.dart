import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:noramusic/designsystem/nora_theme.dart';

/// 背景氛围光斑：3 个 320px 模糊圆（蓝/青），26/32/38s 交替漂移。
/// 浅色模式下呈现柔和氛围，深色模式下形成"顶部浓蓝向下消散"的观感。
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
    final luminance = background.computeLuminance();

    // 浅色模式：基础透明度 0.18，深色模式：基础透明度 + 增强效果
    final baseOpacity = 0.18;
    final darkBoost = ((1 - luminance) * 0.35).clamp(0.0, 1.0);
    final opacity1 = baseOpacity + 0.42 * darkBoost;
    final opacity2 = baseOpacity + 0.42 * darkBoost;
    final opacity3 = baseOpacity * 0.8 + 0.275 * darkBoost;

    return RepaintBoundary(
      child: Stack(
        children: [
          _blob(
            _c1,
            const Color(0xFF3B82F6),
            opacity1,
            const Offset(-80, -60),
            const Offset(70, 50),
            1.15,
          ),
          _blob(
            _c2,
            const Color(0xFF22D3EE),
            opacity2,
            null,
            const Offset(-60, -70),
            1.1,
          ),
          _blob(
            _c3,
            const Color(0xFF0EA5E9),
            opacity3,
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
