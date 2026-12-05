import 'package:flutter/material.dart';
import 'package:noramusic/designsystem/glass/nora_liquid_glass.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

export 'nora_liquid_glass.dart' show GlassIntensity;

/// 内容层标准材质卡片组件。
///
/// 遵循 Apple HIG 分层纪律：内容层卡片使用标准材质表面（不透明或壁纸主题下的轻透表面 + 语义描边），
/// 不使用 Liquid Glass 实时折射与模糊，将液态玻璃保留给悬浮功能层。
class GlassCard extends StatelessWidget {
  /// 创建内容层材质卡片。
  const GlassCard({
    super.key,
    required this.child,
    this.intensity = GlassIntensity.medium,
    this.borderRadius,
    this.padding,
    this.margin,
    this.shadows,
    this.border,
    this.tint,
    this.onTap,
    this.lite = true,
    this.enableBlur = false,
  });

  /// 卡片内容。
  final Widget child;

  /// 表面不透明度级别（壁纸主题下决定标准材质厚薄）。
  final GlassIntensity intensity;

  /// 圆角，缺省使用 shape.md 令牌。
  final BorderRadius? borderRadius;

  /// 内容内边距。
  final EdgeInsetsGeometry? padding;

  /// 卡片外边距。
  final EdgeInsetsGeometry? margin;

  /// 自定义阴影，缺省在无壁纸主题下使用轻微接触阴影。
  final List<BoxShadow>? shadows;

  /// 自定义描边，缺省使用语义分割线（高对比度下自动强化）。
  final BoxBorder? border;

  /// 着色卡面：覆盖默认的白/深底，用于同色系入口卡片(我的收藏等)。
  final Color? tint;

  /// 点击回调。
  final VoidCallback? onTap;

  /// 保留参数以兼容既有调用方；内容层卡片始终使用标准材质而非液态玻璃 Shader。
  final bool lite;

  /// 保留参数以兼容既有调用方；内容层卡片不开启实时背景模糊。
  final bool enableBlur;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraTokens.of(context);
    final isDark = tokens.brightness == Brightness.dark;
    final highContrast = MediaQuery.highContrastOf(context);
    final effectsEnabled = NoraGlassEffectsScope.enabledOf(context);
    final hasArtworkBackground = tokens.backgroundImage != null;
    final radius = borderRadius ?? BorderRadius.circular(tokens.shape.md);

    final baseSurface = isDark
        ? Color.lerp(tokens.colors.surface, tokens.colors.surfaceVariant, 0.35)!
        : tokens.colors.surface;
    final surfaceAlpha = (!effectsEnabled || highContrast || !hasArtworkBackground)
        ? 1.0
        : switch (intensity) {
            GlassIntensity.light => isDark ? 0.72 : 0.78,
            GlassIntensity.medium => isDark ? 0.80 : 0.86,
            GlassIntensity.heavy => isDark ? 0.88 : 0.92,
          };
    final fillColor = tint != null
        ? Color.alphaBlend(
            tint!,
            baseSurface.withValues(alpha: surfaceAlpha),
          )
        : baseSurface.withValues(alpha: surfaceAlpha);

    final effectiveBorder =
        border ??
        Border.all(
          color: highContrast
              ? tokens.colors.hairlineStrong
              : tokens.colors.hairline,
          width: highContrast ? 1.25 : (isDark ? 0.65 : 0.75),
        );

    final effectiveShadows =
        shadows ??
        (hasArtworkBackground
            ? const <BoxShadow>[]
            : [
                BoxShadow(
                  color: Colors.black.withValues(alpha: isDark ? 0.18 : 0.03),
                  blurRadius: 3,
                  offset: const Offset(0, 1),
                ),
                BoxShadow(
                  color: Colors.black.withValues(alpha: isDark ? 0.22 : 0.05),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ]);

    Widget content = child;
    if (padding != null) {
      content = Padding(padding: padding!, child: content);
    }

    Widget card = DecoratedBox(
      decoration: BoxDecoration(
        color: fillColor,
        borderRadius: radius,
        border: effectiveBorder,
        boxShadow: effectiveShadows,
      ),
      child: ClipRRect(borderRadius: radius, child: content),
    );

    if (onTap != null) {
      card = GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: card,
      );
    }

    if (margin != null) {
      card = Padding(padding: margin!, child: card);
    }

    return card;
  }
}
