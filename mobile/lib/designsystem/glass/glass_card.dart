import 'package:flutter/material.dart';
import 'package:noramusic/designsystem/glass/nora_liquid_glass.dart';

export 'nora_liquid_glass.dart' show GlassIntensity;

/// 液态玻璃卡片组件
///
/// 特性：
/// - 底层由 `liquid_glass_easy` 提供实时折射、霜化、色散与镜面高光
/// - 柔和边框和阴影，自动适配亮色/暗色模式
/// - 支持三种模糊强度，所有视觉参数从 `NoraGlassTokens` 读取
class GlassCard extends StatelessWidget {
  /// 创建液态玻璃卡片。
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
    this.lite = false,
    this.enableBlur = true,
  });

  /// 卡片内容。
  final Widget child;

  /// 模糊强度级别。
  final GlassIntensity intensity;

  /// 圆角，缺省使用 shape.md 令牌。
  final BorderRadius? borderRadius;

  /// 内容内边距。
  final EdgeInsetsGeometry? padding;

  /// 卡片外边距。
  final EdgeInsetsGeometry? margin;

  /// 自定义阴影，缺省按 glass 令牌生成光学投影。
  final List<BoxShadow>? shadows;

  /// 自定义描边，缺省使用令牌高光边。
  final BoxBorder? border;

  /// 着色卡面：覆盖默认的白/深底，用于同色系入口卡片(我的收藏等)。
  final Color? tint;

  /// 点击回调，非空时卡片可点击并带轻柔触控形变反馈。
  final VoidCallback? onTap;

  /// 是否强制关闭 Shader 并使用轻量模糊。
  final bool lite;

  /// 是否启用背景高斯模糊。
  final bool enableBlur;

  /// 按强度与明暗模式从令牌取光学参数，渲染液态玻璃卡片。
  @override
  Widget build(BuildContext context) {
    final glassContent = NoraLiquidGlassSurface(
      intensity: intensity,
      borderRadius: borderRadius,
      padding: padding,
      margin: margin,
      shadows: shadows,
      border: border,
      tint: tint,
      lite: lite,
      enableBlur: enableBlur,
      interactiveTouch: onTap != null,
      child: child,
    );

    if (onTap != null) {
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: glassContent,
      );
    }

    return glassContent;
  }
}
