import 'dart:io' show Platform;
import 'dart:ui' show ImageFilter;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:liquid_glass_easy/liquid_glass_easy.dart';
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
