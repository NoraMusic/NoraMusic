import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:noramusic/designsystem/nora_theme.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// 玻璃态底部栏容器
///
/// 特性：
/// - 统一的底部导航栏/迷你播放器容器样式
/// - 顶部细线高光
/// - 柔和上阴影
/// - 自动适配安全区域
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
    final isDark = Theme.of(context).brightness == Brightness.dark;

    // 背景色和透明度
    final backgroundColor = isDark
        ? const Color(0xFF12161D).withValues(alpha: 0.75)
        : Colors.white.withValues(alpha: 0.85);

    // 边框高光
    final topBorderColor = isDark
        ? Colors.white.withValues(alpha: 0.08)
        : Colors.white.withValues(alpha: 0.5);

    // 默认边距
    final effectiveMargin = margin ?? const EdgeInsets.fromLTRB(12, 0, 12, 8);

    // 默认内边距
    final effectivePadding = padding ?? const EdgeInsets.symmetric(
      horizontal: 12,
      vertical: 10,
    );

    return Container(
      height: height,
      margin: effectiveMargin,
      decoration: BoxDecoration(
        borderRadius: NoraRadii.large,
        boxShadow: [
          // 向上的柔和阴影
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.4 : 0.1),
            blurRadius: 24,
            offset: const Offset(0, -4),
          ),
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.05),
            blurRadius: 12,
            offset: const Offset(0, -2),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: NoraRadii.large,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
          child: Container(
            decoration: BoxDecoration(
              color: backgroundColor,
              borderRadius: NoraRadii.large,
              border: showTopBorder
                  ? Border(
                      top: BorderSide(
                        color: topBorderColor,
                        width: 0.5,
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
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final t = NoraThemeTokens.of(context);

    final activeColor = isDark ? NoraColors.accentDark : NoraColors.accentLight;
    final inactiveColor = isDark
        ? NoraColors.textSecondaryDark
        : NoraColors.textSecondaryLight;

    return GestureDetector(
      onTap: widget.onTap,
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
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
            const SizedBox(height: 4),
            // 标签文字
            AnimatedDefaultTextStyle(
              duration: const Duration(milliseconds: 200),
              style: TextStyle(
                fontSize: 11,
                fontWeight: widget.active ? FontWeight.w600 : FontWeight.w500,
                color: widget.active ? activeColor : inactiveColor,
                fontFamily: t.fontFamily,
              ),
              child: Text(widget.label),
            ),
          ],
        ),
      ),
    );
  }
}
