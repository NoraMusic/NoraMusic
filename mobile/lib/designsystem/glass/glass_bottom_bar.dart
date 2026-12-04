import 'dart:io' show Platform;
import 'dart:math' as math;
import 'dart:ui' show ImageFilter, lerpDouble;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:liquid_glass_easy/liquid_glass_easy.dart';
import 'package:noramusic/designsystem/glass/nora_floating_chrome.dart';
import 'package:noramusic/designsystem/glass/nora_liquid_glass.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// 底部双层悬浮液态玻璃胶囊（迷你播放条 + 导航胶囊）的统一宽度，确保上下视觉等宽对齐。
double noraFloatingCapsuleWidth(BuildContext context) {
  final tokens = NoraThemeTokens.of(context);
  final screenWidth = MediaQuery.sizeOf(context).width;
  return (screenWidth - tokens.space.xl * 2).clamp(200.0, 460.0);
}

/// 底部导航与迷你播放器共用半透明的主题底色（高通透低不透明度，呈现真实透镜折射而非乳白卡片）。
Color noraFloatingCapsuleTint(NoraThemeTokens tokens) =>
    tokens.brightness == Brightness.dark
    ? Color.lerp(tokens.colors.canvasElevated, Colors.white, 0.14)!
          .withValues(alpha: 0.48)
    : Colors.white.withValues(alpha: 0.56);

/// 构建底部液态玻璃导航胶囊，按渲染能力与减弱动态效果设置启用折射滑块。
LiquidGlassTabBar buildNoraLiquidTabBar(
  BuildContext context, {
  required int selectedIndex,
  required ValueChanged<int> onChanged,
  EdgeInsets? horizontalInsets,
}) {
  final tokens = NoraThemeTokens.of(context);
  final isDark = tokens.brightness == Brightness.dark;
  final isFlutterTest =
      !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');
  final disableMotion = MediaQuery.disableAnimationsOf(context);
  final effectsEnabled = NoraGlassEffectsScope.enabledOf(context);
  final useGlassPill =
      effectsEnabled &&
      !isFlutterTest &&
      !disableMotion &&
      ImageFilter.isShaderFilterSupported;
  final barWidth = horizontalInsets == null
      ? noraFloatingCapsuleWidth(context)
      : MediaQuery.sizeOf(context).width - horizontalInsets.horizontal;

  return LiquidGlassTabBar(
    width: barWidth,
    height: 56,
    margin: (horizontalInsets ?? EdgeInsets.zero).copyWith(bottom: 10),
    itemPadding: 4,
    selectedIndex: selectedIndex,
    onChanged: onChanged,
    items: const [
      LiquidGlassTabBarItem(
        icon: Icons.explore_outlined,
        selectedIcon: Icons.explore_rounded,
        label: '发现',
      ),
      LiquidGlassTabBarItem(
        icon: Icons.person_outline_rounded,
        selectedIcon: Icons.person_rounded,
        label: '我的',
      ),
    ],
    itemStyle: LiquidGlassTabItemStyle(
      axis: Axis.horizontal,
      iconSize: 22,
      underGlassIconSize: 24,
      labelFontSize: 13.5,
      underGlassLabelFontSize: 14.5,
      iconLabelGap: 7,
      selectedColor: tokens.colors.accent,
      unselectedColor: isDark
          ? tokens.colors.textSecondary
          : const Color(0xFF1E293B),
      selectedFontWeight: FontWeight.w700,
      unselectedFontWeight: FontWeight.w600,
    ),
    pillStyle: LiquidGlassTabPillStyle(
      mode: useGlassPill
          ? LiquidGlassPillMode.impellerOnly
          : LiquidGlassPillMode.none,
      animated: !disableMotion,
      animationDuration: MotionDurations.tabSwitch,
      confineToBar: true,
      width: (barWidth - 10) / 2,
      growHeight: 3,
      growWidth: 4,
      refractionIndex: 1.04,
      refractionWidth: 24,
      dispersion: 0.85,
      rest: LiquidGlassStyle(
        color: isDark
            ? Colors.white.withValues(alpha: 0.14)
            : const Color(0x1E0F172A),
      ),
    ),
    style:
        (isDark
                ? LiquidGlassTabBar.defaultDarkStyle
                : LiquidGlassTabBar.defaultStyle)
            .copyWith(
              color: effectsEnabled
                  ? noraFloatingCapsuleTint(tokens)
                  : tokens.colors.canvasElevated.withValues(alpha: 1.0),
              blur: effectsEnabled ? 7.5 : 0,
              saturation: isDark ? 1.25 : 1.32,
              refractionIndex: 1.12,
              refractionWidth: 16,
              dispersion: 0.85,
              specular: LiquidGlassLight.specular(
                thickness: isDark ? 4.8 : 4.6,
                sharpness: isDark ? 0.44 : 0.50,
                angle: 39.0,
                spread: isDark ? 0.56 : 0.72,
                intensity: effectsEnabled ? (isDark ? 0.85 : 1.0) : 0,
                color: isDark ? null : Colors.white.withValues(alpha: 0.72),
              ),
              glow: LiquidGlassLight.glow(
                thickness: 9.0,
                angle: 129.0,
                spread: 0.42,
                intensity: effectsEnabled ? (isDark ? 0.36 : 0.48) : 0,
                color: isDark ? null : Colors.white.withValues(alpha: 0.35),
              ),
              shadow: LiquidGlassShadow(
                blur: 22,
                opacity: isDark ? 0.30 : 0.12,
              ),
              liteGlass: isFlutterTest || !effectsEnabled,
            ),
  );
}

/// iOS 26 Apple Music 风格液态玻璃悬浮底栏：
/// 展开态为双层结构（迷你播放器 + 双 Tab 栏），向下滚动时通过两段式编排动画平滑形变为
/// 对称三段式单行结构：`[左侧「发现」圆形按钮] + [中间迷你播放器胶囊] + [右侧「我的」圆形按钮]`；
/// 静止展开态与静止收缩态均不套用 `Opacity`/`Transform` 离屏层，保证液态玻璃材质完全一致。
class NoraFloatingDock extends StatelessWidget {
  const NoraFloatingDock({
    super.key,
    required this.progress,
    required this.tabHeight,
    required this.playerHeight,
    required this.selectedIndex,
    required this.onChanged,
    this.onExpand,
    this.onMaterialChanged,
    this.playerBuilder,
  });

  static const compactHeight = 48.0;

  final double progress;
  final double tabHeight;
  final double playerHeight;
  final int selectedIndex;
  final ValueChanged<int> onChanged;
  final VoidCallback? onExpand;
  final ValueChanged<NoraFloatingGlassMode>? onMaterialChanged;
  final Widget Function(double compactProgress, double height)? playerBuilder;

  static double _horizontalProgress(double t) =>
      Curves.easeOutCubic.transform((t / 0.72).clamp(0.0, 1.0));

  static double _verticalProgress(double t) =>
      const Cubic(0.22, 1.0, 0.36, 1.0).transform(((t - 0.14) / 0.86).clamp(0.0, 1.0));

  static double _playerBottom(double t, double tabHeight, double gap) =>
      (tabHeight + gap) * (1 - _verticalProgress(t));

  static double heightAt({
    required double progress,
    required double tabHeight,
    required double gap,
    double? playerHeight,
  }) {
    final t = progress.clamp(0.0, 1.0);
    final tabs = lerpDouble(tabHeight, compactHeight, _horizontalProgress(t))!;
    if (playerHeight == null) return tabs;
    final player = lerpDouble(playerHeight, compactHeight, _verticalProgress(t))!;
    return math.max(tabs, player + _playerBottom(t, tabHeight, gap));
  }

  /// 仅在中间过渡帧包裹 Opacity，静止态（1.0）直接透传子组件以避免离屏 saveLayer 破坏 Shader 折射。
  static Widget _maybeFade(double opacity, Widget child) =>
      opacity >= 0.999 ? child : Opacity(opacity: opacity, child: child);

  @override
  Widget build(BuildContext context) {
    final tokens = NoraThemeTokens.of(context);
    final space = tokens.space;
    final player = playerBuilder;
    final gap = space.sm;
    final backdropEnabled = NoraFloatingGlass.blurEnabledOf(context);
    final t = progress.clamp(0.0, 1.0);

    // 无播放曲目时保持双 Tab 胶囊，仅轻微收紧高度，确保切换 Tab 始终一步直达。
    if (player == null) {
      final barHeight = lerpDouble(tabHeight, compactHeight - 4, t)!;
      final horizontalPad = lerpDouble(space.xs, space.xxs + 1, t)!;
      return SizedBox(
        height: barHeight,
        child: NoraFloatingGlass(
          enableBlur: backdropEnabled,
          height: barHeight,
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: horizontalPad,
              vertical: space.xxs,
            ),
            child: _DockTabsContent(
              selectedIndex: selectedIndex,
              compactProgress: t,
              onChanged: onChanged,
              onMaterialChanged: onMaterialChanged,
            ),
          ),
        ),
      );
    }

    final horizontalT = _horizontalProgress(t);
    final verticalT = _verticalProgress(t);
    final tabsHeight = lerpDouble(tabHeight, compactHeight, horizontalT)!;
    final miniHeight = lerpDouble(playerHeight, compactHeight, verticalT)!;
    final miniBottom = _playerBottom(t, tabHeight, gap);
    final totalHeight = math.max(tabsHeight, miniBottom + miniHeight);
    final expandedTabsOpacity = (1.0 - t * 3.0).clamp(0.0, 1.0);
    final splitCirclesOpacity = ((t - 0.12) / 0.36).clamp(0.0, 1.0);
    final sideInset = (compactHeight + space.sm) * horizontalT;

    return SizedBox(
      height: totalHeight,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final halfWidth = math.max(
            compactHeight,
            (constraints.maxWidth - space.xs) / 2,
          );
          final sidePillWidth = lerpDouble(
            halfWidth,
            compactHeight,
            horizontalT,
          )!;
          final labelOpacity = (1.0 - t * 3.4).clamp(0.0, 1.0);

          return Stack(
            clipBehavior: Clip.none,
            children: [
              if (expandedTabsOpacity > 0)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  height: tabsHeight,
                  child: IgnorePointer(
                    ignoring: t >= 0.35,
                    child: NoraFloatingGlass(
                      enableBlur: backdropEnabled,
                      height: tabsHeight,
                      glassOpacity: expandedTabsOpacity,
                      child: _maybeFade(
                        expandedTabsOpacity,
                        Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: space.xs,
                            vertical: space.xxs,
                          ),
                          child: _DockTabsContent(
                            selectedIndex: selectedIndex,
                            compactProgress: t,
                            onChanged: onChanged,
                            onMaterialChanged: onMaterialChanged,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              if (splitCirclesOpacity > 0)
                for (var i = 0; i < 2; i++)
                  PositionedDirectional(
                    start: i == 0 ? 0 : null,
                    end: i == 1 ? 0 : null,
                    bottom: 0,
                    width: sidePillWidth,
                    height: tabsHeight,
                    child: IgnorePointer(
                      ignoring: t < 0.35,
                      child: _CollapsedTabButton(
                        index: i,
                        selected: i == selectedIndex,
                        height: tabsHeight,
                        glassOpacity: splitCirclesOpacity,
                        labelOpacity: labelOpacity,
                        enableBlur: backdropEnabled,
                        onTap: () {
                          if (i == selectedIndex) {
                            onExpand?.call();
                          } else {
                            onChanged(i);
                          }
                        },
                      ),
                    ),
                  ),
              PositionedDirectional(
                start: sideInset,
                end: sideInset,
                bottom: miniBottom,
                height: miniHeight,
                child: player(verticalT, miniHeight),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// 展开态双 Tab 栏内容：底层为 Apple iOS 26 风格的弹性滑动选中胶囊，上层为双 Tab 控件。
class _DockTabsContent extends StatelessWidget {
  const _DockTabsContent({
    required this.selectedIndex,
    required this.compactProgress,
    required this.onChanged,
    this.onMaterialChanged,
  });

  final int selectedIndex;
  final double compactProgress;
  final ValueChanged<int> onChanged;
  final ValueChanged<NoraFloatingGlassMode>? onMaterialChanged;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraThemeTokens.of(context);
    final isDark = tokens.brightness == Brightness.dark;
    final disableMotion = MediaQuery.disableAnimationsOf(context);
    final space = tokens.space;

    return Stack(
      fit: StackFit.expand,
      children: [
        IgnorePointer(
          child: AnimatedAlign(
            alignment: selectedIndex == 0
                ? AlignmentDirectional.centerStart
                : AlignmentDirectional.centerEnd,
            duration: disableMotion
                ? Duration.zero
                : const Duration(milliseconds: 240),
            curve: Curves.easeOutCubic,
            child: FractionallySizedBox(
              widthFactor: 0.5,
              heightFactor: 1.0,
              child: Padding(
                padding: EdgeInsetsDirectional.only(
                  end: selectedIndex == 0 ? space.xxs : 0,
                  start: selectedIndex == 1 ? space.xxs : 0,
                ),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: tokens.shape.rPill,
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: isDark
                          ? [
                              Colors.white.withValues(alpha: 0.16),
                              Colors.white.withValues(alpha: 0.09),
                            ]
                          : [
                              const Color(0x140F172A),
                              const Color(0x0D0F172A),
                            ],
                    ),
                    border: isDark
                        ? Border.all(
                            color: Colors.white.withValues(alpha: 0.08),
                            width: 0.5,
                          )
                        : Border.all(
                            color: Colors.white.withValues(alpha: 0.72),
                            width: 0.6,
                          ),
                    boxShadow: isDark
                        ? [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.18),
                              blurRadius: 8,
                              offset: const Offset(0, 2),
                            ),
                          ]
                        : null,
                  ),
                ),
              ),
            ),
          ),
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < 2; i++) ...[
              if (i > 0) SizedBox(width: space.xs),
              Expanded(
                child: _DockTab(
                  index: i,
                  selected: i == selectedIndex,
                  compactProgress: compactProgress,
                  onPressed: () => onChanged(i),
                  onMaterialChanged: i == selectedIndex
                      ? onMaterialChanged
                      : null,
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }
}

class _CollapsedTabButton extends StatelessWidget {
  const _CollapsedTabButton({
    required this.index,
    required this.selected,
    required this.height,
    required this.glassOpacity,
    required this.labelOpacity,
    required this.enableBlur,
    required this.onTap,
  });

  final int index;
  final bool selected;
  final double height;
  final double glassOpacity;
  final double labelOpacity;
  final bool enableBlur;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraThemeTokens.of(context);
    final isDark = tokens.brightness == Brightness.dark;
    final label = index == 0 ? '发现' : '我的';
    final icon = index == 0 ? Icons.explore_rounded : Icons.person_rounded;

    final innerContent = InkWell(
      splashFactory: NoSplash.splashFactory,
      splashColor: Colors.transparent,
      hoverColor: Colors.transparent,
      highlightColor: isDark
          ? Colors.white.withValues(alpha: 0.12)
          : Colors.black.withValues(alpha: 0.05),
      borderRadius: tokens.shape.rPill,
      onTap: onTap,
      child: Center(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: tokens.heights.iconLg,
              color: selected
                  ? tokens.colors.accent
                  : tokens.colors.textPrimary,
              applyTextScaling: false,
            ),
            if (labelOpacity > 0.01) ...[
              SizedBox(width: tokens.space.xs * labelOpacity),
              Opacity(
                opacity: labelOpacity,
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.clip,
                  style: tokens.typo.caption.copyWith(
                    color: selected
                        ? tokens.colors.accent
                        : tokens.colors.textPrimary,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );

    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: Tooltip(
        message: label,
        child: NoraFloatingGlass(
          enableBlur: enableBlur,
          interactiveTouch: true,
          height: height,
          glassOpacity: glassOpacity,
          child: glassOpacity >= 0.999
              ? innerContent
              : Opacity(opacity: glassOpacity, child: innerContent),
        ),
      ),
    );
  }
}

/// 将底栏的完整占用高度传给滚动内容末尾，确保初始态与滚到底部时不被播放条遮挡。
class NoraFloatingDockClearance extends InheritedWidget {
  const NoraFloatingDockClearance({
    super.key,
    required this.height,
    required super.child,
  });

  final double height;

  static double of(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<NoraFloatingDockClearance>()
          ?.height ??
      MediaQuery.paddingOf(context).bottom;

  @override
  bool updateShouldNotify(NoraFloatingDockClearance oldWidget) =>
      height != oldWidget.height;
}

/// 单独更新尾部 Sliver，为滚动容器底部预留充足的 `padding-bottom`。
class NoraFloatingDockSpacer extends StatelessWidget {
  const NoraFloatingDockSpacer({super.key});

  @override
  Widget build(BuildContext context) {
    final space = NoraThemeTokens.of(context).space;
    return SliverToBoxAdapter(
      child: SizedBox(
        height: NoraFloatingDockClearance.of(context) + space.huge + space.sm,
      ),
    );
  }
}

class _DockTab extends StatelessWidget {
  const _DockTab({
    required this.index,
    required this.selected,
    required this.compactProgress,
    required this.onPressed,
    this.onMaterialChanged,
  });

  final int index;
  final bool selected;
  final double compactProgress;
  final VoidCallback onPressed;
  final ValueChanged<NoraFloatingGlassMode>? onMaterialChanged;

  Future<void> _showMaterials(BuildContext context) async {
    final anchor = context.findRenderObject()! as RenderBox;
    final overlay = Navigator.of(context, rootNavigator: true).overlay!;
    final bounds = overlay.context.findRenderObject()! as RenderBox;
    final current = NoraFloatingGlassMode.preferredOf(context);
    final chosen = await showMenu<NoraFloatingGlassMode>(
      context: context,
      useRootNavigator: true,
      position: RelativeRect.fromSize(
        anchor.localToGlobal(Offset.zero, ancestor: bounds) & anchor.size,
        bounds.size,
      ),
      items: [
        for (final mode in NoraFloatingGlassMode.values)
          CheckedPopupMenuItem(
            value: mode,
            checked: mode == current,
            child: Text(mode.label),
          ),
      ],
    );
    if (chosen != null && context.mounted) onMaterialChanged?.call(chosen);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = NoraThemeTokens.of(context);
    final c = tokens.colors;
    final label = index == 0 ? '发现' : '我的';
    final icon = index == 0 ? Icons.explore_rounded : Icons.person_rounded;
    final iconSize = lerpDouble(
      tokens.heights.iconLg + 1,
      tokens.heights.iconLg - 1,
      compactProgress,
    )!;
    final iconColor = selected ? c.accent : c.textPrimary;
    final onLongPress = onMaterialChanged == null
        ? null
        : () => _showMaterials(context);

    return Tooltip(
      message: label,
      triggerMode: TooltipTriggerMode.manual,
      excludeFromSemantics: true,
      child: Semantics(
        label: label,
        button: true,
        selected: selected,
        onLongPressHint: onLongPress == null ? null : '选择悬浮栏材质',
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            splashFactory: NoSplash.splashFactory,
            splashColor: Colors.transparent,
            hoverColor: Colors.transparent,
            highlightColor: tokens.brightness == Brightness.dark
                ? Colors.white.withValues(alpha: 0.10)
                : Colors.black.withValues(alpha: 0.045),
            borderRadius: tokens.shape.rPill,
            onTap: onPressed,
            onLongPress: onLongPress,
            onSecondaryTap: onLongPress,
            child: ExcludeSemantics(
              child: Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        icon,
                        size: iconSize,
                        color: iconColor,
                        applyTextScaling: false,
                      ),
                      SizedBox(height: tokens.space.xxs),
                      Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: tokens.typo.label.copyWith(
                          color: selected
                              ? _readableAccent(tokens)
                              : c.textPrimary,
                          fontWeight: selected
                              ? FontWeight.w700
                              : FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Color _readableAccent(NoraThemeTokens tokens) {
    final c = tokens.colors;
    // Allow for underlying artwork at the dock edge as well as the selected
    // capsule's neutral highlight. The brand color remains the starting point.
    final dark = tokens.brightness == Brightness.dark;
    final background = Color.lerp(c.canvas, c.textPrimary, dark ? 0.20 : 0.12)!;
    final surface = background.computeLuminance();
    for (var step = 0; step < 10; step++) {
      final color = Color.lerp(c.accent, c.textPrimary, step / 10)!;
      final text = color.computeLuminance();
      final ratio = text > surface
          ? (text + 0.05) / (surface + 0.05)
          : (surface + 0.05) / (text + 0.05);
      if (ratio >= 4.5) return color;
    }
    return c.textPrimary;
  }
}
