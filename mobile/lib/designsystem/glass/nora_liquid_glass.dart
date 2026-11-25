import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:liquid_glass_easy/liquid_glass_easy.dart';
import 'package:noramusic/theme/tokens/glass_tokens.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// 玻璃卡片与液态玻璃表面模糊/透射强度级别。
enum GlassIntensity {
  /// 轻度模糊，适合列表/小卡片。
  light,

  /// 中度模糊，适合导航栏/播放器/常规卡片。
  medium,

  /// 重度模糊，适合模态弹窗与强调表面。
  heavy,
}

/// 统一液态玻璃表面原语：封装 `liquid_glass_easy` 的 [LiquidGlassLens]。
///
/// 所有视觉与光学参数均从 [NoraThemeTokens.glass] 读取，对外保持一致的
/// `margin`（镜头外侧）、`padding`（镜头内部内容区）、阴影与无头测试降级策略。
class NoraLiquidGlassSurface extends StatelessWidget {
  /// 创建统一液态玻璃表面。
  const NoraLiquidGlassSurface({
    super.key,
    required this.child,
    this.intensity = GlassIntensity.medium,
    this.borderRadius,
    this.isPill = false,
    this.padding,
    this.margin,
    this.tint,
    this.border,
    this.shadows,
    this.lite = true,
    this.enableBlur = true,
    this.interactiveTouch = false,
    this.refractionBoost = 0.0,
    this.refractionWidthBoost = 0.0,
    this.magnification = 1.0,
    this.floatingShadow = false,
    this.constraints,
    this.width,
    this.height,
  });

  /// 玻璃表面内部展示的内容。
  final Widget child;

  /// 模糊与透射强度级别。
  final GlassIntensity intensity;

  /// 圆角半径；[isPill] 为 true 时自动采用胶囊形状。
  final BorderRadius? borderRadius;

  /// 是否强制采用胶囊（stadium/pill）轮廓。
  final bool isPill;

  /// 镜头内部内容边距（位于镜头裁剪之内）。
  final EdgeInsetsGeometry? padding;

  /// 镜头外部边距（位于镜头与阴影之外）。
  final EdgeInsetsGeometry? margin;

  /// 可选覆盖着色，为空时按主题与明暗模式自动生成透射底色。
  final Color? tint;

  /// 可选自定义外描边，非空时在镜头外侧叠加描边装饰。
  final BoxBorder? border;

  /// 可选自定义外投影；为空时在无插画背景的主题下自动生成光学接触阴影。
  final List<BoxShadow>? shadows;

  /// 是否强制使用无 Shader 的轻量模式（用于嵌套内层胶囊、列表卡片或降级）。
  final bool lite;

  /// 是否启用背景高斯模糊；嵌套在已模糊表面内的内层胶囊可关闭此项。
  final bool enableBlur;

  /// 是否启用轻柔的软体按压形变反馈（不改变组件布局尺寸）。
  final bool interactiveTouch;

  /// 额外叠加的折射率偏移（例如悬浮底栏需要更强的边缘折射）。
  final double refractionBoost;

  /// 额外叠加的折射倒角宽度（逻辑像素）。
  final double refractionWidthBoost;

  /// 透射背景轻微放大倍率（`1.0` 为无放大）。
  final double magnification;

  /// 是否始终在玻璃外侧绘制悬浮接触阴影（即使存在插画背景，也跳过背景采样内部）。
  final bool floatingShadow;

  /// 可选尺寸约束，置于镜头内部以贴合内容轮廓。
  final BoxConstraints? constraints;

  /// 可选固定宽度。
  final double? width;

  /// 可选固定高度。
  final double? height;

  static final bool _isFlutterTest =
      !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final glass = tokens.glass;
    final isDark = tokens.brightness == Brightness.dark;

    final effectiveBorderRadius = isPill
        ? BorderRadius.circular(tokens.shape.pill)
        : (borderRadius ?? BorderRadius.circular(tokens.shape.md));
    final cornerRadius = isPill
        ? (height != null ? height! / 2 : 999.0)
        : effectiveBorderRadius.topLeft.x;

    final isLite = lite || _isFlutterTest;
    final blurSigma = enableBlur ? _blurFor(glass) : 0.0;
    final opacity = _opacityFor(glass, isDark);
    final fillColor =
        tint ?? _defaultFillColor(tokens, isDark, opacity, isLite: isLite);

    final useExternalShadow = shadows != null && shadows!.isNotEmpty;
    final showContactShadow =
        !useExternalShadow && (floatingShadow || tokens.backgroundImage == null);
    final contactShadow = showContactShadow
        ? LiquidGlassShadow(
            blur: floatingShadow
                ? 20.0
                : (glass.shadowBlur * 0.25).clamp(2.0, 12.0),
            opacity: floatingShadow
                ? (isDark ? 0.30 : 0.13)
                : (isDark
                    ? (glass.shadowOpacityDark * 0.7).clamp(0.05, 0.5)
                    : (glass.shadowOpacityLight * 1.4).clamp(0.04, 0.25)),
            offset: floatingShadow
                ? const Offset(0, 6)
                : glass.shadowOffset * 0.5,
            cornerRadius: isPill ? null : cornerRadius,
            insideGlass: false,
          )
        : null;

    final effectiveBorder =
        border ??
        (isDark
            ? null
            : Border.all(
                color: floatingShadow
                    ? tokens.colors.hairlineStrong.withValues(alpha: 0.55)
                    : tokens.colors.hairline,
                width: floatingShadow ? 0.75 : 0.65,
              ));

    final useCircularRRect = isPill || cornerRadius >= 100.0 || border != null;
    final shape = useCircularRRect
        ? LiquidGlassShape.roundedRectangle(cornerRadius: cornerRadius)
        : LiquidGlassShape.continuousRoundedRectangle(
            cornerRadius: cornerRadius,
            clipQuality: LiquidGlassClipQuality.exact,
          );

    final style = LiquidGlassStyle(
      shape: shape,
      blur: blurSigma,
      color: fillColor,
      refractionIndex: glass.refractionIndex + refractionBoost,
      refractionWidth: glass.refractionWidth + refractionWidthBoost,
      magnification: magnification,
      dispersion: glass.dispersion,
      saturation: glass.saturation,
      specular: isLite
          ? LiquidGlassLight.specular(
              thickness: 1.2,
              sharpness: 0.55,
              angle: 39.0,
              spread: 0.82,
              intensity: isDark ? 0.13 : 0.40,
              color: Colors.white,
            )
          : LiquidGlassLight.specular(
              thickness: 2.0,
              sharpness: 0.50,
              angle: 39.0,
              spread: 0.85,
              intensity: isDark ? 0.55 : 0.85,
            ),
      glow: isLite
          ? LiquidGlassLight.glow(
              thickness: 2.4,
              angle: 90.0,
              spread: 0.50,
              intensity: isDark ? 0.05 : 0.20,
              color: Colors.white,
            )
          : null,
      shadow: contactShadow,
      liteGlass: isLite,
    );

    Widget content = child;
    if (padding != null) {
      content = Padding(padding: padding!, child: content);
    }
    if (constraints != null || width != null || height != null) {
      content = Container(
        width: width,
        height: height,
        constraints: constraints,
        child: content,
      );
    }

    Widget surface = LiquidGlassLens(
      style: style,
      touch: interactiveTouch
          ? const LiquidGlassTouch(
              flex: LiquidGlassFlex(
                stretch: 10,
                squeeze: 0.6,
                lean: 0.25,
                holdScale: 0.015,
                tapScale: 0.02,
              ),
            )
          : null,
      child: content,
    );

    if (!isLite) {
      surface = LiquidGlassBatch.exclude(child: surface);
    }

    if (effectiveBorder != null || useExternalShadow) {
      final outerShadows = shadows
          ?.map(
            (s) => s.blurStyle == BlurStyle.normal
                ? BoxShadow(
                    color: s.color,
                    offset: s.offset,
                    blurRadius: s.blurRadius,
                    spreadRadius: s.spreadRadius,
                    blurStyle: BlurStyle.outer,
                  )
                : s,
          )
          .toList(growable: false);
      surface = DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: effectiveBorderRadius,
          border: effectiveBorder,
          boxShadow: outerShadows,
        ),
        child: surface,
      );
    }

    if (margin != null) {
      surface = Padding(padding: margin!, child: surface);
    }

    return surface;
  }

  double _blurFor(NoraGlassTokens glass) => switch (intensity) {
    GlassIntensity.light => glass.lightBlur,
    GlassIntensity.medium => glass.mediumBlur,
    GlassIntensity.heavy => glass.heavyBlur,
  };

  double _opacityFor(NoraGlassTokens glass, bool isDark) => switch (intensity) {
    GlassIntensity.light =>
      isDark ? glass.lightOpacityDark : glass.lightOpacityLight,
    GlassIntensity.medium =>
      isDark ? glass.mediumOpacityDark : glass.mediumOpacityLight,
    GlassIntensity.heavy =>
      isDark ? glass.heavyOpacityDark : glass.heavyOpacityLight,
  };

  Color _defaultFillColor(
    NoraThemeTokens tokens,
    bool isDark,
    double opacity, {
    required bool isLite,
  }) {
    if (isLite) {
      if (isDark) {
        final base = Color.lerp(
          tokens.colors.surface,
          tokens.colors.surfaceVariant,
          0.4,
        )!;
        return base.withValues(alpha: (opacity * 1.15).clamp(0.52, 0.82));
      }
      return Colors.white.withValues(alpha: (opacity * 1.20).clamp(0.72, 0.90));
    }
    if (isDark) {
      final base = Color.lerp(
        tokens.colors.surfaceVariant,
        tokens.colors.surfaceSunken,
        0.5,
      )!;
      return base.withValues(alpha: (opacity * 0.82).clamp(0.28, 0.68));
    }
    return Colors.white.withValues(alpha: (opacity * 0.82).clamp(0.34, 0.74));
  }
}
