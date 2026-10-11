import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// 背景氛围光斑：3 个 320px 模糊圆，26/32/38s 交替漂移。
/// 浅色模式下呈现柔和氛围，深色模式下形成"顶部浓蓝向下消散"的观感。
/// 颜色从 token 的 accent 色系派生。
class AmbientBlobs extends StatefulWidget {
  /// 创建背景氛围光斑组件。
  const AmbientBlobs({super.key});

  /// 创建管理光斑漂移动画的状态。
  @override
  State<AmbientBlobs> createState() => _AmbientBlobsState();
}

/// 用三个不同周期的控制器驱动光斑漂移与缩放。
class _AmbientBlobsState extends State<AmbientBlobs>
    with TickerProviderStateMixin {
  late final AnimationController _c1;
  late final AnimationController _c2;
  late final AnimationController _c3;

  /// 初始化并循环播放三个漂移控制器。
  @override
  void initState() {
    super.initState();
    // 动画周期保持硬编码（视觉效果，不属于主题配置）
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

  /// 释放动画控制器。
  @override
  void dispose() {
    _c1.dispose();
    _c2.dispose();
    _c3.dispose();
    super.dispose();
  }

  /// 从 accent 色系派生三个光斑并叠放渲染。
  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final isDark = tokens.brightness == Brightness.dark;

    // 从 accent 色系派生光斑颜色
    final accentColor = tokens.colors.accent;

    // 生成 3 个色调变体（主色调、偏青、偏蓝）
    final color1 = accentColor;
    final color2 = HSLColor.fromColor(accentColor).withHue(
      (HSLColor.fromColor(accentColor).hue + 30) % 360
    ).toColor();
    final color3 = HSLColor.fromColor(accentColor).withHue(
      (HSLColor.fromColor(accentColor).hue - 20) % 360
    ).toColor();

    // 浅色模式：基础透明度 0.18，深色模式：基础透明度 + 增强效果
    final baseOpacity = 0.18;
    final darkBoost = isDark ? 0.35 : 0.0;
    final opacity1 = baseOpacity + 0.42 * darkBoost;
    final opacity2 = baseOpacity + 0.42 * darkBoost;
    final opacity3 = baseOpacity * 0.8 + 0.275 * darkBoost;

    return RepaintBoundary(
      child: Stack(
        children: [
          _blob(
            _c1,
            color1,
            opacity1,
            const Offset(-80, -60),
            const Offset(70, 50),
            1.15,
          ),
          _blob(
            _c2,
            color2,
            opacity2,
            null,
            const Offset(-60, -70),
            1.1,
          ),
          _blob(
            _c3,
            color3,
            opacity3,
            const Offset(80, 320),
            const Offset(-50, 60),
            0.85,
          ),
        ],
      ),
    );
  }

  /// 构建一个随动画漂移并轻微缩放的模糊圆；base 为空时以右下为锚点。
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
