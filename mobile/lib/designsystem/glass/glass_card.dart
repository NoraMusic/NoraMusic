import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';
import 'package:noramusic/theme/tokens/glass_tokens.dart';

/// 玻璃卡片强度级别
enum GlassIntensity {
  light,  // 轻度模糊，适合小卡片
  medium, // 中度模糊，适合导航栏/播放器
  heavy,  // 重度模糊，适合模态背景
}

/// 玻璃态卡片组件
///
/// 特性：
/// - 半透明背景 + BackdropFilter模糊
/// - 柔和边框和阴影
/// - 自动适配亮色/暗色模式
/// - 支持三种模糊强度
/// - 所有视觉参数从 NoraGlassTokens 读取
class GlassCard extends StatelessWidget {
  /// 创建玻璃态卡片。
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
  });

  /// 卡片内容。
  final Widget child;
  /// 模糊强度级别。
  final GlassIntensity intensity;
  /// 圆角，缺省使用 shape.md 令牌。
  final BorderRadius? borderRadius;
  /// 内容内边距。
  final EdgeInsets? padding;
  /// 卡片外边距。
  final EdgeInsets? margin;
  /// 自定义阴影，缺省按 glass 令牌生成双层投影。
  final List<BoxShadow>? shadows;
  /// 自定义描边，缺省使用令牌边框色。
  final Border? border;

  /// 着色卡面:覆盖默认的白/深底,用于同色系入口卡片(我的收藏等)。
  final Color? tint;
  /// 点击回调，非空时卡片可点击。
  final VoidCallback? onTap;

  /// 按强度与明暗模式从令牌取模糊/底色参数，渲染玻璃卡片。
  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final glass = tokens.glass;
    final isDark = tokens.brightness == Brightness.dark;
    final effectiveBorderRadius = borderRadius ?? BorderRadius.circular(tokens.shape.md);

    // 根据强度从 token 获取模糊参数
    final blurSigma = _getBlurSigma(glass);
    final opacity = _getOpacity(glass, isDark);
    final backgroundColor =
        tint ?? _getBackgroundColor(tokens, isDark, opacity);

    // 边框颜色从 token
    final borderColor = isDark
        ? Colors.white.withValues(alpha: glass.borderOpacityDark)
        : Colors.white.withValues(alpha: glass.borderOpacityLight);

    // 阴影从 token。有插画背景的主题不画默认投影——阴影落在花哨
    // 背景上会读成一条脏灰边,此时只保留描边来维持卡片轮廓。
    final effectiveShadows = shadows ??
        (tokens.backgroundImage != null
            ? const <BoxShadow>[]
            : _getDefaultShadows(glass, isDark));

    final glassContent = Container(
      margin: margin,
      decoration: BoxDecoration(
        borderRadius: effectiveBorderRadius,
        boxShadow: effectiveShadows,
      ),
      child: ClipRRect(
        borderRadius: effectiveBorderRadius,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: blurSigma, sigmaY: blurSigma),
          child: Container(
            padding: padding,
            decoration: BoxDecoration(
              color: backgroundColor,
              borderRadius: effectiveBorderRadius,
              border: border ?? Border.all(
                color: borderColor,
                width: glass.borderWidth,
              ),
            ),
            child: child,
          ),
        ),
      ),
    );

    if (onTap != null) {
      return GestureDetector(
        onTap: onTap,
        child: glassContent,
      );
    }

    return glassContent;
  }

  double _getBlurSigma(NoraGlassTokens glass) {
    switch (intensity) {
      case GlassIntensity.light:
        return glass.lightBlur;
      case GlassIntensity.medium:
        return glass.mediumBlur;
      case GlassIntensity.heavy:
        return glass.heavyBlur;
    }
  }

  double _getOpacity(NoraGlassTokens glass, bool isDark) {
    switch (intensity) {
      case GlassIntensity.light:
        return isDark ? glass.lightOpacityDark : glass.lightOpacityLight;
      case GlassIntensity.medium:
        return isDark ? glass.mediumOpacityDark : glass.mediumOpacityLight;
      case GlassIntensity.heavy:
        return isDark ? glass.heavyOpacityDark : glass.heavyOpacityLight;
    }
  }

  Color _getBackgroundColor(NoraThemeTokens tokens, bool isDark, double opacity) {
    if (isDark) {
      // 暗色模式：使用 surfaceSunken 作为基色
      return tokens.colors.surfaceSunken.withValues(alpha: opacity);
    } else {
      // 亮色模式：白色背景
      return Colors.white.withValues(alpha: opacity);
    }
  }

  List<BoxShadow> _getDefaultShadows(NoraGlassTokens glass, bool isDark) {
    final shadowOpacity = isDark ? glass.shadowOpacityDark : glass.shadowOpacityLight;

    return [
      BoxShadow(
        color: Colors.black.withValues(alpha: shadowOpacity),
        blurRadius: glass.shadowBlur,
        offset: glass.shadowOffset,
      ),
      BoxShadow(
        color: Colors.black.withValues(alpha: shadowOpacity * 0.5),
        blurRadius: glass.shadowBlur * 0.5,
        offset: Offset(glass.shadowOffset.dx, glass.shadowOffset.dy * 0.5),
      ),
    ];
  }
}
