import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// 玻璃态底部栏容器
///
/// 特性：
/// - 统一的底部导航栏/迷你播放器容器样式
/// - 顶部细线高光
/// - 柔和上阴影
/// - 自动适配安全区域
/// - 所有视觉参数从 NoraGlassTokens 读取
class GlassBottomBar extends StatelessWidget {
  const GlassBottomBar({
    super.key,
    required this.child,
    this.height,
    this.padding,
    this.margin,
    this.showTopBorder = true,
  });

  final Widget child;
  final double? height;
  final EdgeInsets? padding;
  final EdgeInsets? margin;
  final bool showTopBorder;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final glass = tokens.glass;
    final isDark = tokens.brightness == Brightness.dark;

    // 背景色和透明度从 token
    final backgroundColor = isDark
        ? tokens.colors.surfaceSunken.withValues(alpha: glass.mediumOpacityDark)
        : Colors.white.withValues(alpha: glass.mediumOpacityLight);

    // 边框高光从 token
    final topBorderColor = isDark
        ? Colors.white.withValues(alpha: glass.borderOpacityDark)
        : Colors.white.withValues(alpha: glass.borderOpacityLight);

    // 默认边距从 space token
    final effectiveMargin = margin ?? EdgeInsets.fromLTRB(
      tokens.space.md,
      0,
      tokens.space.md,
      tokens.space.sm,
    );

    // 默认内边距从 space token
    final effectivePadding = padding ?? EdgeInsets.symmetric(
      horizontal: tokens.space.md,
      vertical: tokens.space.sm + 2,
    );

    return Container(
      height: height,
      margin: effectiveMargin,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(tokens.shape.lg),
        boxShadow: [
          // 向上的柔和阴影，参数从 token
          BoxShadow(
            color: Colors.black.withValues(
              alpha: isDark ? glass.shadowOpacityDark : glass.shadowOpacityLight,
            ),
            blurRadius: glass.shadowBlur,
            offset: Offset(0, -glass.shadowOffset.dy * 0.5),
          ),
          BoxShadow(
            color: Colors.black.withValues(
              alpha: isDark ? glass.shadowOpacityDark * 0.5 : glass.shadowOpacityLight * 0.5,
            ),
            blurRadius: glass.shadowBlur * 0.5,
            offset: Offset(0, -glass.shadowOffset.dy * 0.25),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(tokens.shape.lg),
        child: BackdropFilter(
          filter: ImageFilter.blur(
            sigmaX: glass.mediumBlur,
            sigmaY: glass.mediumBlur,
          ),
          child: Container(
            decoration: BoxDecoration(
              color: backgroundColor,
              borderRadius: BorderRadius.circular(tokens.shape.lg),
              border: showTopBorder
                  ? Border(
                      top: BorderSide(
                        color: topBorderColor,
                        width: glass.borderWidth,
                      ),
                    )
                  : null,
            ),
            padding: effectivePadding,
            child: child,
          ),
        ),
      ),
    );
  }
}

/// 玻璃态底部栏项（用于导航按钮）
class GlassBottomBarItem extends StatefulWidget {
  const GlassBottomBarItem({
    super.key,
    required this.icon,
    required this.filledIcon,
    required this.label,
    required this.active,
    required this.onTap,
  });

  final IconData icon;
  final IconData filledIcon;
  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  State<GlassBottomBarItem> createState() => _GlassBottomBarItemState();
}

class _GlassBottomBarItemState extends State<GlassBottomBarItem>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _scaleAnimation;
  late final Animation<double> _indicatorWidthAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 250),
    );

    // 图标缩放动画: 1.0 → 1.15 → 1.0
    _scaleAnimation = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween<double>(begin: 1.0, end: 1.15)
            .chain(CurveTween(curve: Curves.easeOutCubic)),
        weight: 50,
      ),
      TweenSequenceItem(
        tween: Tween<double>(begin: 1.15, end: 1.0)
            .chain(CurveTween(curve: Curves.easeInCubic)),
        weight: 50,
      ),
    ]).animate(_controller);

    // 指示器宽度动画
    _indicatorWidthAnimation = Tween<double>(
      begin: 0.0,
      end: 48.0,
    ).animate(CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOutBack,
    ));

    if (widget.active) {
      _controller.value = 1.0;
    }
  }

  @override
  void didUpdateWidget(GlassBottomBarItem oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active != oldWidget.active) {
      if (widget.active) {
        _controller.forward();
      } else {
        _controller.reverse();
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final isDark = tokens.brightness == Brightness.dark;

    final activeColor = tokens.colors.accent;
    final inactiveColor = tokens.colors.textSecondary;

    return GestureDetector(
      onTap: widget.onTap,
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: tokens.space.sm,
          vertical: tokens.space.xs,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Stack(
              alignment: Alignment.center,
              children: [
                // 激活指示器背景（胶囊形）
                AnimatedBuilder(
                  animation: _indicatorWidthAnimation,
                  builder: (context, child) {
                    return Container(
                      width: _indicatorWidthAnimation.value,
                      height: 32,
                      decoration: BoxDecoration(
                        gradient: widget.active
                            ? LinearGradient(
                                colors: [
                                  activeColor.withValues(alpha: 0.2),
                                  activeColor.withValues(alpha: 0.1),
                                ],
                              )
                            : null,
                        borderRadius: BorderRadius.circular(16),
                      ),
                    );
                  },
                ),
                // 图标
                ScaleTransition(
                  scale: _scaleAnimation,
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 200),
                    transitionBuilder: (child, animation) {
                      return FadeTransition(
                        opacity: animation,
                        child: ScaleTransition(
                          scale: animation,
                          child: child,
                        ),
                      );
                    },
                    child: Icon(
                      widget.active ? widget.filledIcon : widget.icon,
                      key: ValueKey(widget.active),
                      color: widget.active ? activeColor : inactiveColor,
                      size: 24,
                    ),
                  ),
                ),
              ],
            ),
            SizedBox(height: tokens.space.xs),
            // 标签文字
            AnimatedDefaultTextStyle(
              duration: const Duration(milliseconds: 200),
              style: tokens.typo.label.copyWith(
                fontWeight: widget.active ? FontWeight.w600 : FontWeight.w500,
                color: widget.active ? activeColor : inactiveColor,
              ),
              child: Text(widget.label),
            ),
          ],
        ),
      ),
    );
  }
}
