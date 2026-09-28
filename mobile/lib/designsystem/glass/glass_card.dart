import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:noramusic/designsystem/nora_theme.dart';

/// 玻璃卡片强度级别
enum GlassIntensity {
  light,  // 轻度模糊: blur=10, 适合小卡片
  medium, // 中度模糊: blur=20, 适合导航栏/播放器
  heavy,  // 重度模糊: blur=30, 适合模态背景
}

/// 玻璃态卡片组件
///
/// 特性：
/// - 半透明背景 + BackdropFilter模糊
/// - 柔和边框和阴影
/// - 自动适配亮色/暗色模式
/// - 支持三种模糊强度
class GlassCard extends StatelessWidget {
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

  final Widget child;
  final GlassIntensity intensity;
  final BorderRadius? borderRadius;
  final EdgeInsets? padding;
  final EdgeInsets? margin;
  final List<BoxShadow>? shadows;
  final Border? border;

  /// 着色卡面:覆盖默认的白/深底,用于同色系入口卡片(我的收藏等)。
  final Color? tint;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final effectiveBorderRadius = borderRadius ?? NoraRadii.medium;

    // 根据强度获取模糊参数
    final blurSigma = _getBlurSigma();
    final opacity = _getOpacity(isDark);
    final backgroundColor =
        tint ?? _getBackgroundColor(isDark, opacity);

    // 边框颜色
    final borderColor = isDark
        ? Colors.white.withValues(alpha: 0.1)
        : Colors.white.withValues(alpha: 0.5);

    // 阴影
    final effectiveShadows = shadows ?? _getDefaultShadows(isDark);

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
                width: 0.5,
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

  double _getBlurSigma() {
    switch (intensity) {
      case GlassIntensity.light:
        return 10.0;
      case GlassIntensity.medium:
        return 20.0;
      case GlassIntensity.heavy:
        return 30.0;
    }
  }

  double _getOpacity(bool isDark) {
    switch (intensity) {
      case GlassIntensity.light:
        return isDark ? 0.65 : 0.7;
      case GlassIntensity.medium:
        return isDark ? 0.75 : 0.85;
      case GlassIntensity.heavy:
        return isDark ? 0.8 : 0.9;
    }
  }

  Color _getBackgroundColor(bool isDark, double opacity) {
    if (isDark) {
      // 暗色模式：深色背景
      return const Color(0xFF12161D).withValues(alpha: opacity);
    } else {
      // 亮色模式：白色背景
      return Colors.white.withValues(alpha: opacity);
    }
  }

  List<BoxShadow> _getDefaultShadows(bool isDark) {
    if (isDark) {
      return [
        BoxShadow(
          color: Colors.black.withValues(alpha: 0.3),
          blurRadius: 24,
          offset: const Offset(0, 8),
        ),
        BoxShadow(
          color: Colors.black.withValues(alpha: 0.15),
          blurRadius: 12,
          offset: const Offset(0, 4),
        ),
      ];
    } else {
      return [
        BoxShadow(
          color: Colors.black.withValues(alpha: 0.08),
          blurRadius: 24,
          offset: const Offset(0, 8),
        ),
        BoxShadow(
          color: Colors.black.withValues(alpha: 0.04),
          blurRadius: 12,
          offset: const Offset(0, 4),
        ),
      ];
    }
  }
}
