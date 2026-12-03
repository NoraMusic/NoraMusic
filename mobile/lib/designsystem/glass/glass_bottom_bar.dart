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

/// 底部导航与迷你播放器共用半透明的主题底色。
Color noraFloatingCapsuleTint(NoraThemeTokens tokens) => tokens
    .colors
    .canvasElevated
    .withAlpha(tokens.brightness == Brightness.dark ? 0x94 : 0x8F);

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
              blur: effectsEnabled ? 3.5 : 0,
              saturation: isDark ? 1.35 : 1.85,
              refractionIndex: 1.18,
              refractionWidth: 18,
              dispersion: 1.1,
              specular: LiquidGlassLight.specular(
                thickness: 4.2,
                sharpness: 0.52,
                angle: 39.0,
                spread: 0.88,
                intensity: effectsEnabled ? 1.0 : 0,
              ),
              glow: LiquidGlassLight.glow(
                thickness: 8.0,
                angle: 129.0,
                spread: 0.50,
                intensity: effectsEnabled ? (isDark ? 0.35 : 0.55) : 0,
              ),
              shadow: LiquidGlassShadow(
                blur: 16,
                opacity: isDark ? 0.32 : 0.20,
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
    final gap = space.xs + space.xxs;
    final backdropEnabled = NoraFloatingGlass.blurEnabledOf(context);
    final t = progress.clamp(0.0, 1.0);

    // 无播放曲目时保持双 Tab 胶囊，仅轻微收紧高度，确保切换 Tab 始终一步直达。
    if (player == null) {
      final barHeight = lerpDouble(tabHeight, compactHeight - 4, t)!;
      final innerPad = lerpDouble(space.xs, space.xxs + 1, t)!;
      return SizedBox(
        height: barHeight,
        child: NoraFloatingGlass(
          enableBlur: backdropEnabled,
          height: barHeight,
          child: Padding(
            padding: EdgeInsets.all(innerPad),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < 2; i++) ...[
                  if (i > 0) SizedBox(width: space.xs),
                  Expanded(
                    child: _DockTab(
                      index: i,
                      selected: i == selectedIndex,
                      compactProgress: t,
                      onPressed: () => onChanged(i),
                      onMaterialChanged: i == selectedIndex
                          ? onMaterialChanged
                          : null,
                    ),
                  ),
                ],
              ],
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
                    child: _maybeFade(
                      expandedTabsOpacity,
                      NoraFloatingGlass(
                        enableBlur: backdropEnabled,
                        height: tabsHeight,
                        child: Padding(
                          padding: EdgeInsets.all(space.xs),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              for (var i = 0; i < 2; i++) ...[
                                if (i > 0) SizedBox(width: space.xs),
                                Expanded(
                                  child: _DockTab(
                                    index: i,
                                    selected: i == selectedIndex,
                                    compactProgress: t,
                                    onPressed: () => onChanged(i),
                                    onMaterialChanged: i == selectedIndex
                                        ? onMaterialChanged
                                        : null,
                                  ),
                                ),
                              ],
                            ],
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
                      child: _maybeFade(
                        splitCirclesOpacity,
                        _CollapsedTabButton(
                          index: i,
                          selected: i == selectedIndex,
                          height: tabsHeight,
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

class _CollapsedTabButton extends StatelessWidget {
  const _CollapsedTabButton({
    required this.index,
    required this.selected,
    required this.height,
    required this.labelOpacity,
    required this.enableBlur,
    required this.onTap,
  });

  final int index;
  final bool selected;
  final double height;
  final double labelOpacity;
  final bool enableBlur;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraThemeTokens.of(context);
    final label = index == 0 ? '发现' : '我的';
    final icon = index == 0
        ? (selected ? Icons.explore_rounded : Icons.explore_outlined)
        : (selected ? Icons.person_rounded : Icons.person_outline_rounded);

    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: Tooltip(
        message: label,
        child: NoraFloatingGlass(
          enableBlur: enableBlur,
          height: height,
          child: InkWell(
            borderRadius: tokens.shape.rPill,
            onTap: onTap,
            child: Center(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    icon,
                    size: tokens.heights.iconMd + 2,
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
                          fontWeight: selected
                              ? FontWeight.w700
                              : FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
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
    final icon = index == 0
        ? (selected ? Icons.explore_rounded : Icons.explore_outlined)
        : (selected ? Icons.person_rounded : Icons.person_outline_rounded);
    final iconSize = lerpDouble(
      tokens.heights.iconMd + 2,
      tokens.heights.iconMd,
      compactProgress,
    )!;
    final iconColor = selected ? c.accent : c.textPrimary;
    final onLongPress = onMaterialChanged == null
        ? null
        : () => _showMaterials(context);
    final dark = tokens.brightness == Brightness.dark;
    final highlight = dark ? c.textPrimary : c.canvasElevated;

    return Tooltip(
      message: label,
      triggerMode: TooltipTriggerMode.manual,
      excludeFromSemantics: true,
      child: Semantics(
        label: label,
        button: true,
        selected: selected,
        onLongPressHint: onLongPress == null ? null : '选择悬浮栏材质',
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: tokens.shape.rPill,
            color: selected
                ? highlight.withValues(alpha: dark ? 0.14 : 0.86)
                : null,
            boxShadow: selected && !dark
                ? [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.05),
                      blurRadius: 6,
                      offset: const Offset(0, 1),
                    ),
                  ]
                : null,
          ),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              borderRadius: tokens.shape.rPill,
              onTap: onPressed,
              onLongPress: onLongPress,
              onSecondaryTap: onLongPress,
              child: ExcludeSemantics(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      icon,
                      size: iconSize,
                      color: iconColor,
                      applyTextScaling: false,
                    ),
                    SizedBox(
                      width: lerpDouble(
                        tokens.space.sm,
                        tokens.space.xs + 2,
                        compactProgress,
                      )!,
                    ),
                    Flexible(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: tokens.typo.caption.copyWith(
                          color: selected
                              ? _readableAccent(tokens)
                              : c.textPrimary,
                          fontWeight: selected
                              ? FontWeight.w700
                              : FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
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
