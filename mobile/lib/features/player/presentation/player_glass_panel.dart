import 'package:flutter/material.dart';
import 'package:noramusic/designsystem/glass/nora_liquid_glass.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// 播放器伴生页专用的真液态玻璃卡片/胶囊，开启实时折射、模糊与双径向珠光微晕。
class PlayerGlassPanel extends StatelessWidget {
  const PlayerGlassPanel({
    super.key,
    required this.child,
    this.padding,
    this.margin,
    this.borderRadius,
    this.border,
    this.tint,
    this.isPill = false,
    this.floatingShadow = false,
    this.width,
    this.height,
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final BorderRadius? borderRadius;
  final BoxBorder? border;
  final Color? tint;
  final bool isPill;
  final bool floatingShadow;
  final double? width;
  final double? height;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraTokens.of(context);
    final isDark = tokens.brightness == Brightness.dark;
    final accent = tokens.colors.accent;
    final shifted = HSLColor.fromColor(accent)
        .withHue((HSLColor.fromColor(accent).hue + 28) % 360)
        .toColor();
    final effectiveRadius = isPill
        ? tokens.shape.rPill
        : (borderRadius ?? BorderRadius.circular(22));
    final effectiveTint =
        tint ?? (isDark ? const Color(0x66161A26) : const Color(0x5EFFFFFF));

    final content = Stack(
      fit: StackFit.passthrough,
      children: [
        Positioned.fill(
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: const Alignment(0.85, -0.85),
                  radius: 1.15,
                  colors: [
                    accent.withValues(alpha: isDark ? 0.10 : 0.07),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),
        ),
        Positioned.fill(
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: const Alignment(-0.85, 0.80),
                  radius: 1.25,
                  colors: [
                    shifted.withValues(alpha: isDark ? 0.08 : 0.055),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),
        ),
        if (padding != null)
          Padding(padding: padding!, child: child)
        else
          child,
      ],
    );

    final surface = NoraLiquidGlassSurface(
      intensity: GlassIntensity.medium,
      borderRadius: effectiveRadius,
      isPill: isPill,
      margin: margin,
      border: border,
      padding: EdgeInsets.zero,
      tint: effectiveTint,
      lite: false,
      enableBlur: true,
      refractionBoost: 0.02,
      floatingShadow: floatingShadow,
      interactiveTouch: onTap != null,
      width: width,
      height: height,
      child: content,
    );

    if (onTap != null) {
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: surface,
      );
    }
    return surface;
  }
}
