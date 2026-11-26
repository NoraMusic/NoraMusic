import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// 贴合屏幕底部的全宽磨砂玻璃导航栏。
///
/// 采用通栏微透磨砂底 + 顶部 0.6dp 极细分割线，内部自动处理底部安全区，
/// 消除悬浮窄胶囊带来的两侧背景碎块与嵌套圆环伪影。
class GlassBottomBar extends StatelessWidget {
  /// 创建贴底磨砂玻璃导航栏容器。
  const GlassBottomBar({
    super.key,
    required this.child,
    this.height,
    this.padding,
    this.margin,
  });

  /// 导航栏内部条目行。
  final Widget child;

  /// 导航内容区最小高度（不含底部系统安全区，默认 50dp）。
  final double? height;

  /// 内容区内边距。
  final EdgeInsets? padding;

  /// 保留参数以兼容旧调用方（贴底通栏模式下忽略外边距）。
  final EdgeInsets? margin;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraThemeTokens.of(context);
    final isDark = tokens.brightness == Brightness.dark;

    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 28, sigmaY: 28),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: isDark
                ? const Color(0xDB0C0F16)
                : const Color(0xE3FFFFFF),
            border: Border(
              top: BorderSide(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.08)
                    : tokens.colors.hairline,
                width: 0.6,
              ),
            ),
          ),
          child: SafeArea(
            top: false,
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: height ?? 50),
              child: Padding(
                padding:
                    padding ??
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                child: child,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 底部双 Tab 均匀排列容器（支持可选中央槽位）。
class GlassSlidingNavRow extends StatelessWidget {
  /// 创建底部导航行。
  const GlassSlidingNavRow({
    super.key,
    required this.leftItem,
    this.centerWidget,
    required this.rightItem,
    required this.selectedIndex,
    this.centerWidth = 0.0,
  });

  /// 左侧导航项。
  final Widget leftItem;

  /// 可选中央嵌入组件。
  final Widget? centerWidget;

  /// 右侧导航项。
  final Widget rightItem;

  /// 当前激活的分支索引。
  final int selectedIndex;

  /// 中央槽位宽度，仅在 [centerWidget] 非空时生效。
  final double centerWidth;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(child: leftItem),
        if (centerWidget != null)
          SizedBox(
            width: centerWidth,
            child: Center(child: centerWidget),
          ),
        Expanded(child: rightItem),
      ],
    );
  }
}

/// 底部导航栏单项：克制的垂直图标 + 标签组合，附带轻触缩放与切换微弹反馈。
class GlassBottomBarItem extends StatefulWidget {
  /// 创建底部导航栏单项。
  const GlassBottomBarItem({
    super.key,
    required this.icon,
    required this.filledIcon,
    required this.label,
    required this.active,
    required this.onTap,
    this.showActivePill = false,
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

  /// 保留参数以兼容既有调用方。
  final bool showActivePill;

  @override
  State<GlassBottomBarItem> createState() => _GlassBottomBarItemState();
}

class _GlassBottomBarItemState extends State<GlassBottomBarItem>
    with TickerProviderStateMixin {
  late final AnimationController _bounceController;
  late final Animation<double> _bounceAnimation;
  late final AnimationController _pressController;
  late final Animation<double> _pressAnimation;

  @override
  void initState() {
    super.initState();
    _bounceController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 240),
    );
    _bounceAnimation = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween<double>(
          begin: 1.0,
          end: 1.08,
        ).chain(CurveTween(curve: Curves.easeOutCubic)),
        weight: 45,
      ),
      TweenSequenceItem(
        tween: Tween<double>(
          begin: 1.08,
          end: 1.0,
        ).chain(CurveTween(curve: Curves.easeOutBack)),
        weight: 55,
      ),
    ]).animate(_bounceController);

    _pressController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 110),
      reverseDuration: const Duration(milliseconds: 180),
    );
    _pressAnimation = Tween<double>(begin: 1.0, end: 0.92).animate(
      CurvedAnimation(
        parent: _pressController,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeOutBack,
      ),
    );
  }

  @override
  void didUpdateWidget(GlassBottomBarItem oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !oldWidget.active) {
      _bounceController.forward(from: 0.0);
    }
  }

  @override
  void dispose() {
    _bounceController.dispose();
    _pressController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = NoraThemeTokens.of(context);
    final isDark = tokens.brightness == Brightness.dark;
    final itemColor = widget.active
        ? tokens.colors.accent
        : (isDark ? tokens.colors.textSecondary : tokens.colors.textTertiary);

    return Semantics(
      button: true,
      selected: widget.active,
      label: widget.label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => _pressController.forward(),
        onTapUp: (_) => _pressController.reverse(),
        onTapCancel: () => _pressController.reverse(),
        onTap: widget.onTap,
        child: ScaleTransition(
          scale: _pressAnimation,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                ScaleTransition(
                  scale: _bounceAnimation,
                  child: Icon(
                    widget.active ? widget.filledIcon : widget.icon,
                    size: 23,
                    color: itemColor,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  widget.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: tokens.typo.label.copyWith(
                    fontWeight:
                        widget.active ? FontWeight.w700 : FontWeight.w500,
                    color: itemColor,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
