import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:noramusic/designsystem/glass/nora_liquid_glass.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// iOS 26 风格悬浮液态玻璃底部栏容器。
///
/// 特性：
/// - 纯胶囊悬浮几何 + `liquid_glass_easy` 实时光学折射与镜面高光
/// - 自动适配浅色/深色模式与无头测试降级
/// - 底部自带柔和渐隐遮罩，避免滚动列表在底栏下方生硬截断
class GlassBottomBar extends StatelessWidget {
  /// 创建悬浮液态玻璃底部栏容器。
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

  /// 胶囊内边距。
  final EdgeInsets? padding;

  /// 胶囊外边距。
  final EdgeInsets? margin;

  /// 渲染带底部渐隐遮罩的悬浮液态玻璃胶囊。
  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final isDark = tokens.brightness == Brightness.dark;

    final effectiveMargin =
        margin ??
        EdgeInsets.fromLTRB(
          tokens.space.xl,
          0,
          tokens.space.xl,
          tokens.space.sm,
        );
    final effectivePadding = padding ?? const EdgeInsets.all(5);

    final barTint = isDark
        ? Color.lerp(
            tokens.colors.surface,
            tokens.colors.surfaceSunken,
            0.35,
          )!.withValues(alpha: 0.74)
        : Color.lerp(
            Colors.white,
            tokens.colors.surfaceSunken,
            0.48,
          )!.withValues(alpha: 0.84);

    return NoraLiquidGlassSurface(
      intensity: GlassIntensity.medium,
      isPill: true,
      lite: true,
      floatingShadow: true,
      magnification: 1.025,
      height: height ?? 62,
      margin: effectiveMargin,
      padding: effectivePadding,
      tint: barTint,
      child: child,
    );
  }
}

/// 带有弹簧物理滑动液态玻璃透镜胶囊的底部双 Tab 导航行（左右对称，中央留给迷你播放器）。
class GlassSlidingNavRow extends StatefulWidget {
  /// 创建弹簧滑动液态玻璃导航行。
  const GlassSlidingNavRow({
    super.key,
    required this.leftItem,
    required this.centerWidget,
    required this.rightItem,
    required this.selectedIndex,
    this.centerWidth = 62.0,
  });

  /// 左侧导航项。
  final Widget leftItem;

  /// 中央嵌入组件（迷你播放器）。
  final Widget centerWidget;

  /// 右侧导航项。
  final Widget rightItem;

  /// 当前激活的分支索引（0 为左，1 为右）。
  final int selectedIndex;

  /// 中央槽位宽度，用于精确计算左右胶囊起止位置。
  final double centerWidth;

  @override
  State<GlassSlidingNavRow> createState() => _GlassSlidingNavRowState();
}

class _GlassSlidingNavRowState extends State<GlassSlidingNavRow>
    with SingleTickerProviderStateMixin {
  static const SpringDescription _spring = SpringDescription(
    mass: 1.0,
    stiffness: 300.0,
    damping: 28.0,
  );

  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController.unbounded(
      vsync: this,
      value: widget.selectedIndex.toDouble(),
    );
  }

  @override
  void didUpdateWidget(GlassSlidingNavRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.selectedIndex != oldWidget.selectedIndex) {
      final simulation = SpringSimulation(
        _spring,
        _controller.value,
        widget.selectedIndex.toDouble(),
        _controller.velocity,
      );
      _controller.animateWith(simulation);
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

    return LayoutBuilder(
      builder: (context, constraints) {
        final totalWidth = constraints.maxWidth;
        final slotWidth = ((totalWidth - widget.centerWidth) / 2).clamp(
          0.0,
          totalWidth,
        );
        final rightOrigin = slotWidth + widget.centerWidth;
        // 选中胶囊比外层栏内框略小：上下 3px、左右 3px 的呼吸空间，避免贴边。
        const baseHeight = 46.0;
        const pillInset = 3.0;

        return Stack(
          alignment: Alignment.center,
          children: [
            AnimatedBuilder(
              animation: _controller,
              builder: (context, child) {
                final t = _controller.value.clamp(0.0, 1.0);
                final velocity = _controller.velocity;
                final stretch = (velocity.abs() * 3.5).clamp(0.0, 16.0);
                final verticalSquash = (stretch * 0.12).clamp(0.0, 2.5);

                final baseLeft = t * rightOrigin;
                final restWidth = slotWidth.clamp(0.0, totalWidth);
                final pillLeft = velocity >= 0
                    ? baseLeft - stretch * 0.2
                    : baseLeft - stretch * 0.8;
                final pillWidth = (restWidth + stretch).clamp(
                  0.0,
                  totalWidth,
                );
                final pillHeight = (baseHeight - verticalSquash).clamp(
                  38.0,
                  baseHeight,
                );

                return Positioned(
                  left: pillLeft.clamp(0.0, totalWidth) + pillInset,
                  width: (pillWidth - pillInset * 2).clamp(0.0, totalWidth),
                  height: pillHeight,
                  child: child!,
                );
              },
              child: _ActiveNavPillSurface(isDark: isDark),
            ),
            Row(
              children: [
                Expanded(child: widget.leftItem),
                SizedBox(
                  width: widget.centerWidth,
                  child: Center(child: widget.centerWidget),
                ),
                Expanded(child: widget.rightItem),
              ],
            ),
          ],
        );
      },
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
    this.showActivePill = true,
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

  /// 是否自带选中态胶囊底（在 [GlassSlidingNavRow] 中关闭，由共享弹簧胶囊统一渲染）。
  final bool showActivePill;

  /// 创建选中切换动画状态。
  @override
  State<GlassBottomBarItem> createState() => _GlassBottomBarItemState();
}

/// 激活时在图标微弹、按压回弹与图标平滑切换之间播放动画。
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
      duration: const Duration(milliseconds: 260),
    );
    _bounceAnimation = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween<double>(
          begin: 1.0,
          end: 1.10,
        ).chain(CurveTween(curve: Curves.easeOutCubic)),
        weight: 45,
      ),
      TweenSequenceItem(
        tween: Tween<double>(
          begin: 1.10,
          end: 1.0,
        ).chain(CurveTween(curve: Curves.easeOutBack)),
        weight: 55,
      ),
    ]).animate(_bounceController);

    _pressController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 120),
      reverseDuration: const Duration(milliseconds: 200),
    );
    _pressAnimation = Tween<double>(begin: 1.0, end: 0.93).animate(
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
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final isDark = tokens.brightness == Brightness.dark;

    final activeColor = tokens.colors.accent;
    final inactiveColor = tokens.colors.textSecondary;

    final content = Row(
      mainAxisAlignment: MainAxisAlignment.center,
      mainAxisSize: MainAxisSize.min,
      children: [
        ScaleTransition(
          scale: _bounceAnimation,
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 220),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeInCubic,
            transitionBuilder: (child, animation) => FadeTransition(
              opacity: animation,
              child: ScaleTransition(
                scale: Tween<double>(begin: 0.88, end: 1.0).animate(animation),
                child: child,
              ),
            ),
            child: Icon(
              widget.active ? widget.filledIcon : widget.icon,
              key: ValueKey(widget.active),
              color: widget.active ? activeColor : inactiveColor,
              size: 21,
            ),
          ),
        ),
        const SizedBox(width: 6),
        AnimatedDefaultTextStyle(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          style: tokens.typo.caption.copyWith(
            fontWeight: widget.active ? FontWeight.w700 : FontWeight.w600,
            color: widget.active ? activeColor : inactiveColor,
          ),
          child: Text(widget.label),
        ),
      ],
    );

    final inner = widget.showActivePill
        ? Stack(
            alignment: Alignment.center,
            children: [
              Positioned.fill(
                child: IgnorePointer(
                  child: AnimatedOpacity(
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeOutCubic,
                    opacity: widget.active ? 1.0 : 0.0,
                    child: AnimatedScale(
                      duration: const Duration(milliseconds: 240),
                      curve: Curves.easeOutCubic,
                      scale: widget.active ? 1.0 : 0.92,
                      child: _ActiveNavPillSurface(isDark: isDark),
                    ),
                  ),
                ),
              ),
              Container(
                height: 50,
                padding: EdgeInsets.symmetric(horizontal: tokens.space.md),
                alignment: Alignment.center,
                child: content,
              ),
            ],
          )
        : Container(
            height: 50,
            padding: EdgeInsets.symmetric(horizontal: tokens.space.md),
            alignment: Alignment.center,
            child: content,
          );

    return GestureDetector(
      onTapDown: (_) => _pressController.forward(),
      onTapUp: (_) => _pressController.reverse(),
      onTapCancel: () => _pressController.reverse(),
      onTap: widget.onTap,
      behavior: HitTestBehavior.opaque,
      child: ScaleTransition(
        scale: _pressAnimation,
        child: Container(
          margin: widget.showActivePill
              ? const EdgeInsets.symmetric(horizontal: 2)
              : EdgeInsets.zero,
          child: inner,
        ),
      ),
    );
  }
}

/// 底部导航栏激活态胶囊指示器，使用轻量级渐变与描边替代嵌套液态玻璃，避免双重折射锯齿。
class _ActiveNavPillSurface extends StatelessWidget {
  const _ActiveNavPillSurface({required this.isDark});

  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraThemeTokens.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: isDark
              ? [
                  Colors.white.withValues(alpha: 0.13),
                  Colors.white.withValues(alpha: 0.08),
                ]
              : [
                  Colors.white.withValues(alpha: 0.98),
                  Colors.white.withValues(alpha: 0.94),
                ],
        ),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.10)
              : tokens.colors.hairline,
          width: 0.7,
        ),
        boxShadow: isDark
            ? null
            : [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.08),
                  blurRadius: 10,
                  offset: const Offset(0, 2),
                  blurStyle: BlurStyle.outer,
                ),
              ],
      ),
      child: const SizedBox.expand(),
    );
  }
}
