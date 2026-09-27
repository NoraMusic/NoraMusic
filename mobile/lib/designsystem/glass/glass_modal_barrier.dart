import 'dart:ui';
import 'package:flutter/material.dart';

/// 玻璃态模态遮罩
///
/// 用于弹窗/Sheet的背景遮罩
/// 特性：
/// - 渐变模糊效果
/// - 半透明暗色背景
/// - 点击关闭支持
class GlassModalBarrier extends StatelessWidget {
  const GlassModalBarrier({
    super.key,
    this.onTap,
    this.color,
    this.blurSigma = 15.0,
  });

  final VoidCallback? onTap;
  final Color? color;
  final double blurSigma;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    // 默认背景色
    final effectiveColor = color ??
        (isDark
            ? Colors.black.withValues(alpha: 0.5)
            : Colors.black.withValues(alpha: 0.3));

    return GestureDetector(
      onTap: onTap,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: blurSigma, sigmaY: blurSigma),
        child: Container(
          color: effectiveColor,
        ),
      ),
    );
  }
}

/// 带动画的玻璃态模态遮罩
class AnimatedGlassModalBarrier extends StatelessWidget {
  const AnimatedGlassModalBarrier({
    super.key,
    required this.animation,
    this.onTap,
    this.color,
  });

  final Animation<double> animation;
  final VoidCallback? onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final effectiveColor = color ??
        (isDark
            ? Colors.black.withValues(alpha: 0.5)
            : Colors.black.withValues(alpha: 0.3));

    return AnimatedBuilder(
      animation: animation,
      builder: (context, child) {
        final blurValue = 15.0 * animation.value;
        final colorValue = effectiveColor.withValues(
          alpha: effectiveColor.a * animation.value,
        );

        return GestureDetector(
          onTap: onTap,
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: blurValue, sigmaY: blurValue),
            child: Container(
              color: colorValue,
            ),
          ),
        );
      },
    );
  }
}
