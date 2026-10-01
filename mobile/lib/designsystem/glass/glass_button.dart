import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// 玻璃态按钮组件
///
/// 特性：
/// - 按压时缩放并增加模糊强度
/// - 支持图标、文字、渐变背景
/// - 可选触觉反馈
/// - 加载状态显示
/// - 所有视觉参数从 NoraGlassTokens 和 NoraMotion 读取
class GlassButton extends StatefulWidget {
  const GlassButton({
    super.key,
    required this.onPressed,
    this.child,
    this.icon,
    this.label,
    this.gradient,
    this.borderRadius,
    this.padding,
    this.hapticFeedback = true,
    this.isLoading = false,
    this.width,
    this.height,
  }) : assert(child != null || icon != null || label != null);

  final VoidCallback? onPressed;
  final Widget? child;
  final IconData? icon;
  final String? label;
  final List<Color>? gradient;
  final BorderRadius? borderRadius;
  final EdgeInsets? padding;
  final bool hapticFeedback;
  final bool isLoading;
  final double? width;
  final double? height;

  /// 创建图标按钮
  factory GlassButton.icon({
    Key? key,
    required VoidCallback? onPressed,
    required IconData icon,
    double size = 24,
    bool hapticFeedback = true,
  }) {
    return GlassButton(
      key: key,
      onPressed: onPressed,
      icon: icon,
      padding: const EdgeInsets.all(12),
      hapticFeedback: hapticFeedback,
    );
  }

  /// 创建渐变按钮
  factory GlassButton.gradient({
    Key? key,
    required VoidCallback? onPressed,
    required String label,
    required List<Color> gradient,
    bool hapticFeedback = true,
    bool isLoading = false,
  }) {
    return GlassButton(
      key: key,
      onPressed: onPressed,
      label: label,
      gradient: gradient,
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
      hapticFeedback: hapticFeedback,
      isLoading: isLoading,
    );
  }

  @override
  State<GlassButton> createState() => _GlassButtonState();
}

class _GlassButtonState extends State<GlassButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _scaleAnimation;
  bool _isPressed = false;

  @override
  void initState() {
    super.initState();
    // 无法在 initState 中读取 context，使用默认值
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 150),
    );
    _scaleAnimation = Tween<double>(
      begin: 1.0,
      end: 0.96,
    ).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _handleTapDown(TapDownDetails details) {
    if (widget.onPressed == null || widget.isLoading) return;
    setState(() => _isPressed = true);
    _controller.forward();
    if (widget.hapticFeedback) {
      HapticFeedback.lightImpact();
    }
  }

  void _handleTapUp(TapUpDetails details) {
    if (widget.onPressed == null || widget.isLoading) return;
    setState(() => _isPressed = false);
    _controller.reverse();
  }

  void _handleTapCancel() {
    if (widget.onPressed == null || widget.isLoading) return;
    setState(() => _isPressed = false);
    _controller.reverse();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final glass = tokens.glass;
    final motion = tokens.motion;
    final isDark = tokens.brightness == Brightness.dark;

    // 使用 motion token 更新动画（如果需要）
    if (_controller.duration != motion.fast) {
      _controller.duration = motion.fast;
    }

    // 使用 glass.pressScale 更新缩放动画
    final scaleEnd = glass.pressScale;

    final effectiveBorderRadius = widget.borderRadius ?? BorderRadius.circular(tokens.shape.md);
    final effectivePadding = widget.padding ??
        EdgeInsets.symmetric(
          horizontal: tokens.space.lg,
          vertical: tokens.space.sm + 2,
        );

    // 模糊强度：按压时增强（从 medium 变为 heavy）
    final blurSigma = _isPressed ? glass.heavyBlur * 0.83 : glass.mediumBlur;

    // 背景色从 token
    final backgroundColor = widget.gradient == null
        ? (isDark
            ? tokens.colors.surfaceSunken.withValues(alpha: glass.mediumOpacityDark)
            : Colors.white.withValues(alpha: glass.mediumOpacityLight))
        : null;

    // 边框颜色从 token
    final borderColor = isDark
        ? Colors.white.withValues(alpha: glass.borderOpacityDark * 1.5)
        : Colors.white.withValues(alpha: glass.borderOpacityLight * 1.2);

    // 构建内容
    Widget content;
    if (widget.isLoading) {
      content = const SizedBox(
        width: 20,
        height: 20,
        child: CircularProgressIndicator(strokeWidth: 2),
      );
    } else if (widget.child != null) {
      content = widget.child!;
    } else if (widget.icon != null && widget.label != null) {
      content = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(widget.icon, size: 20),
          SizedBox(width: tokens.space.sm),
          Text(
            widget.label!,
            style: tokens.typo.body.copyWith(fontWeight: FontWeight.w600),
          ),
        ],
      );
    } else if (widget.icon != null) {
      content = Icon(widget.icon, size: 24);
    } else {
      content = Text(
        widget.label!,
        style: tokens.typo.body.copyWith(fontWeight: FontWeight.w600),
      );
    }

    return GestureDetector(
      onTapDown: _handleTapDown,
      onTapUp: _handleTapUp,
      onTapCancel: _handleTapCancel,
      onTap: widget.onPressed,
      child: AnimatedBuilder(
        animation: _scaleAnimation,
        builder: (context, child) {
          // 使用 token 的 pressScale 值
          final scale = 1.0 - (1.0 - scaleEnd) * _scaleAnimation.value;
          return Transform.scale(
            scale: scale,
            child: child,
          );
        },
        child: Container(
          width: widget.width,
          height: widget.height,
          decoration: BoxDecoration(
            borderRadius: effectiveBorderRadius,
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(
                  alpha: isDark ? glass.shadowOpacityDark : glass.shadowOpacityLight,
                ),
                blurRadius: glass.shadowBlur * 0.5,
                offset: Offset(0, glass.shadowOffset.dy * 0.5),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: effectiveBorderRadius,
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: blurSigma, sigmaY: blurSigma),
              child: Container(
                padding: effectivePadding,
                decoration: BoxDecoration(
                  color: backgroundColor,
                  gradient: widget.gradient != null
                      ? LinearGradient(
                          colors: widget.gradient!,
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        )
                      : null,
                  borderRadius: effectiveBorderRadius,
                  border: Border.all(
                    color: borderColor,
                    width: glass.borderWidth,
                  ),
                ),
                child: Center(child: content),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
