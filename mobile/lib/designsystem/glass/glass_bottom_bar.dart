import 'package:flutter/material.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// 底部栏容器
///
/// 特性：
/// - 统一的底部导航栏容器样式
/// - 完全透明、无模糊，直接融入页面背景
/// - 自动适配安全区域
class GlassBottomBar extends StatelessWidget {
  /// 创建底部栏容器。
  const GlassBottomBar({
    super.key,
    required this.child,
    this.height,
    this.padding,
    this.margin,
  });

  /// 底部栏内容。
  final Widget child;
  /// 可选固定高度。
  final double? height;
  /// 内边距，缺省按 space 令牌计算。
  final EdgeInsets? padding;
  /// 外边距。
  final EdgeInsets? margin;

  /// 渲染透明容器并套用默认内边距。
  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;

    // 默认内边距从 space token
    final effectivePadding =
        padding ??
        EdgeInsets.symmetric(
          horizontal: tokens.space.md,
          vertical: tokens.space.xs,
        );

    return Container(
      height: height,
      margin: margin,
      padding: effectivePadding,
      child: child,
    );
  }
}

/// 玻璃态底部栏项（用于导航按钮）
class GlassBottomBarItem extends StatefulWidget {
  /// 创建底部栏导航项。
  const GlassBottomBarItem({
    super.key,
    required this.icon,
    required this.filledIcon,
    required this.label,
    required this.active,
    required this.onTap,
  });

  /// 未选中态图标。
  final IconData icon;
  /// 选中态实心图标。
  final IconData filledIcon;
  /// 标签文字。
  final String label;
  /// 是否为当前选中项。
  final bool active;
  /// 点击切换回调。
  final VoidCallback onTap;

  /// 创建选中切换动画状态。
  @override
  State<GlassBottomBarItem> createState() => _GlassBottomBarItemState();
}

/// 激活时在图标缩放、指示器胶囊展开与图标切换之间播放动画。
class _GlassBottomBarItemState extends State<GlassBottomBarItem>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _scaleAnimation;
  late final Animation<double> _indicatorWidthAnimation;

  /// 初始化缩放与指示器宽度补间，并同步初始选中态。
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
        tween: Tween<double>(
          begin: 1.0,
          end: 1.15,
        ).chain(CurveTween(curve: Curves.easeOutCubic)),
        weight: 50,
      ),
      TweenSequenceItem(
        tween: Tween<double>(
          begin: 1.15,
          end: 1.0,
        ).chain(CurveTween(curve: Curves.easeInCubic)),
        weight: 50,
      ),
    ]).animate(_controller);

    // 指示器宽度动画
    _indicatorWidthAnimation = Tween<double>(
      begin: 0.0,
      end: 48.0,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOutBack));

    if (widget.active) {
      _controller.value = 1.0;
    }
  }

  /// 选中态变化时前进或回退动画。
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

  /// 释放动画控制器。
  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// 渲染指示器背景、缩放图标与变色标签。
  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;

    final activeColor = tokens.colors.accent;
    final inactiveColor = tokens.colors.textSecondary;

    return GestureDetector(
      onTap: widget.onTap,
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: tokens.space.sm,
          vertical: tokens.space.xxs,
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
                        child: ScaleTransition(scale: animation, child: child),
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
            SizedBox(height: tokens.space.xxs),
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
