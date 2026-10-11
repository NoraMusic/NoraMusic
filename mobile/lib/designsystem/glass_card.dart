import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// 毛玻璃卡片组件
///
/// 使用主题的 glass token 提供模糊和透明效果,完全 token 驱动。
/// 适用于浮动卡片、弹出层、导航栏等需要毛玻璃效果的场景。
class GlassCard extends StatelessWidget {
  /// 创建毛玻璃卡片。
  const GlassCard({
    super.key,
    required this.child,
    this.intensity = GlassIntensity.medium,
    this.padding,
    this.margin,
    this.borderRadius,
    this.onTap,
  });

  /// 卡片内容。
  final Widget child;
  /// 模糊强度级别。
  final GlassIntensity intensity;
  /// 内容内边距。
  final EdgeInsetsGeometry? padding;
  /// 卡片外边距。
  final EdgeInsetsGeometry? margin;
  /// 圆角，缺省使用 shape.md 令牌。
  final BorderRadius? borderRadius;
  /// 点击回调，非空时卡片可点击。
  final VoidCallback? onTap;

  /// 按强度与明暗模式取 glass 令牌,渲染模糊背景、边框与阴影。
  @override
  Widget build(BuildContext context) {
    final tokens = NoraThemeTokens.of(context);
    final glass = tokens.glass;

    final blur = switch (intensity) {
      GlassIntensity.light => glass.lightBlur,
      GlassIntensity.medium => glass.mediumBlur,
      GlassIntensity.heavy => glass.heavyBlur,
    };

    final opacity = tokens.brightness == Brightness.dark
        ? switch (intensity) {
            GlassIntensity.light => glass.lightOpacityDark,
            GlassIntensity.medium => glass.mediumOpacityDark,
            GlassIntensity.heavy => glass.heavyOpacityDark,
          }
        : switch (intensity) {
            GlassIntensity.light => glass.lightOpacityLight,
            GlassIntensity.medium => glass.mediumOpacityLight,
            GlassIntensity.heavy => glass.heavyOpacityLight,
          };

    final borderOpacity = tokens.brightness == Brightness.dark
        ? glass.borderOpacityDark
        : glass.borderOpacityLight;

    final shadowOpacity = tokens.brightness == Brightness.dark
        ? glass.shadowOpacityDark
        : glass.shadowOpacityLight;

    return Container(
      margin: margin,
      decoration: BoxDecoration(
        borderRadius: borderRadius ?? BorderRadius.circular(tokens.shape.md),
        boxShadow: [
          BoxShadow(
            color: tokens.colors.shadow.withValues(alpha: shadowOpacity),
            blurRadius: glass.shadowBlur,
            offset: glass.shadowOffset,
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: borderRadius ?? BorderRadius.circular(tokens.shape.md),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
          child: Container(
            decoration: BoxDecoration(
              color: tokens.colors.surface.withValues(alpha: opacity),
              borderRadius: borderRadius ?? BorderRadius.circular(tokens.shape.md),
              border: Border.all(
                color: tokens.colors.hairline.withValues(alpha: borderOpacity),
                width: glass.borderWidth,
              ),
            ),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: onTap,
                borderRadius: borderRadius ?? BorderRadius.circular(tokens.shape.md),
                child: Padding(
                  padding: padding ?? EdgeInsets.all(tokens.space.md),
                  child: child,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 毛玻璃强度级别
enum GlassIntensity {
  /// 轻度模糊 - 适用于需要透视的悬浮元素
  light,

  /// 中度模糊 - 默认级别,平衡美观与性能
  medium,

  /// 重度模糊 - 适用于需要强调的主要卡片
  heavy,
}
