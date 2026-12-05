import 'dart:io' show Platform;
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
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

/// 应用的磨玻璃偏好，供 Flutter 表面和 iOS 原生栏读取。
class NoraGlassEffectsScope extends InheritedWidget {
  const NoraGlassEffectsScope({
    super.key,
    required this.enabled,
    required super.child,
  });

  final bool enabled;

  static bool enabledOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<NoraGlassEffectsScope>()
          ?.enabled ??
      true;

  @override
  bool updateShouldNotify(NoraGlassEffectsScope oldWidget) =>
      oldWidget.enabled != enabled;
}

/// 被更大的毛玻璃覆盖时，子树内的玻璃控件可跳过独立的背景采样。
class NoraGlassBackdropScope extends InheritedWidget {
  const NoraGlassBackdropScope({
    super.key,
    required this.enabled,
    required super.child,
  });

  final bool enabled;

  static bool enabledOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<NoraGlassBackdropScope>()
          ?.enabled ??
      true;

  @override
  bool updateShouldNotify(NoraGlassBackdropScope oldWidget) =>
      oldWidget.enabled != enabled;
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
    this.lite = false,
    this.enableBlur = true,
    this.interactiveTouch = false,
    this.refractionBoost = 0.0,
    this.refractionWidthBoost = 0.0,
    this.magnification = 1.0,
    this.floatingShadow = false,
    this.excludeFromBatch = false,
    this.glassOpacity = 1.0,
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

  /// 是否强制退出外层页面批次（例如悬浮/叠放于其他玻璃之上的独立镜头）。
  final bool excludeFromBatch;

  /// 着色器内层玻璃不透明度（`0.0..1.0`），用于动画渐隐而不触发离屏 `Opacity` SaveLayer 破坏折射。
  final double glassOpacity;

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
    final tokens = NoraTokens.of(context);
    final glass = tokens.glass;
    final isDark = tokens.brightness == Brightness.dark;

    final effectiveBorderRadius = isPill
        ? BorderRadius.circular(tokens.shape.pill)
        : (borderRadius ?? BorderRadius.circular(tokens.shape.md));

    Widget content = child;
    if (padding != null) {
      content = Padding(padding: padding!, child: content);
    }

    if (!NoraGlassEffectsScope.enabledOf(context)) {
      final solid = tokens.colors.surface.withValues(alpha: 1.0);
      Widget solidBox = DecoratedBox(
        decoration: BoxDecoration(
          color: Color.alphaBlend(tint ?? Colors.transparent, solid),
          borderRadius: effectiveBorderRadius,
          border: border ?? Border.all(color: tokens.colors.hairline),
          boxShadow: shadows,
        ),
        child: ClipRRect(borderRadius: effectiveBorderRadius, child: content),
      );
      if (constraints != null || width != null || height != null) {
        solidBox = Container(
          width: width,
          height: height,
          constraints: constraints,
          child: solidBox,
        );
      }
      return Padding(
        padding: margin ?? EdgeInsets.zero,
        child: solidBox,
      );
    }

    // 顶部圆角、底部直角的贴底弹层：让着色器保留真实圆角半径并把底部圆角延展到屏幕外，
    // 避免把 cornerRadius 降为 0 后，Impeller 的 ClipRRect 无法裁剪 BackdropFilter 导致四角漏光。
    final isTopOnlyRounded =
        !isPill &&
        effectiveBorderRadius.topLeft.x > 0 &&
        effectiveBorderRadius.topLeft == effectiveBorderRadius.topRight &&
        effectiveBorderRadius.bottomLeft == Radius.zero &&
        effectiveBorderRadius.bottomRight == Radius.zero;
    final bottomOverhang =
        isTopOnlyRounded ? effectiveBorderRadius.topLeft.x : 0.0;
    final lensBorderRadius = isTopOnlyRounded
        ? BorderRadius.circular(effectiveBorderRadius.topLeft.x)
        : effectiveBorderRadius;
    // 镜头只支持统一半径。其余非均匀圆角交给 Flutter 裁剪和描边，保留直角。
    final hasNonUniformCorners =
        lensBorderRadius != BorderRadius.circular(lensBorderRadius.topLeft.x);
    final cornerRadius = isPill
        ? (height != null ? height! / 2 : 999.0)
        : (hasNonUniformCorners ? 0.0 : lensBorderRadius.topLeft.x);

    final isNested = _InsideLiquidGlassScope.of(context);
    final backdropEnabled = NoraGlassBackdropScope.enabledOf(context);
    final isLite = lite || _isFlutterTest || isNested || !backdropEnabled;
    final hasArtworkBackground = tokens.backgroundImage != null;
    final effectiveGlassOpacity = glassOpacity.clamp(0.0, 1.0);
    final rawBlurSigma = enableBlur && backdropEnabled
        ? (!isLite ? (isNested ? 0.0 : _shaderBlur()) : _blurFor(glass))
        : 0.0;
    final blurSigma = rawBlurSigma * effectiveGlassOpacity;
    final opacity = _opacityFor(glass, isDark);
    final fillColor =
        tint ??
        _defaultFillColor(
          tokens,
          isDark,
          opacity,
          isLite: isLite,
          isNested: isNested,
          hasArtworkBackground: hasArtworkBackground,
        );

    final hasCustomShadows = shadows != null && shadows!.isNotEmpty;
    final useNativeShaderChrome =
        !isLite && !hasNonUniformCorners && border == null && !hasCustomShadows;

    final List<BoxShadow> activeShadows;
    if (shadows != null) {
      activeShadows = shadows!;
    } else if (floatingShadow || !hasArtworkBackground) {
      activeShadows = floatingShadow
          ? [
              BoxShadow(
                color: Colors.black.withValues(
                  alpha: (isDark ? 0.24 : 0.05) * effectiveGlassOpacity,
                ),
                blurRadius: 4,
                offset: const Offset(0, 1),
              ),
              BoxShadow(
                color: Colors.black.withValues(
                  alpha: (isDark ? 0.34 : 0.11) * effectiveGlassOpacity,
                ),
                blurRadius: 22,
                offset: const Offset(0, 6),
              ),
            ]
          : [
              BoxShadow(
                color: Colors.black.withValues(
                  alpha: (isDark ? 0.20 : 0.03) * effectiveGlassOpacity,
                ),
                blurRadius: 3,
                offset: const Offset(0, 1),
              ),
              BoxShadow(
                color: Colors.black.withValues(
                  alpha: (isDark ? 0.26 : 0.055) * effectiveGlassOpacity,
                ),
                blurRadius: 14,
                offset: const Offset(0, 4),
              ),
            ];
    } else {
      activeShadows = const [];
    }

    // 胶囊形状（isPill）使用标准圆角矩形，确保 Shader 轮廓、LiquidGlassShadow 裁剪与 RRect 描边
    // 在胶囊左右肩部 100% 重合，彻底消除 Android 高分屏暗色模式下的双边错位伪影。
    final shape = (isLite || isPill)
        ? LiquidGlassShape.roundedRectangle(cornerRadius: cornerRadius)
        : LiquidGlassShape.continuousRoundedRectangle(
            cornerRadius: cornerRadius,
          );

    final resolvedRefractionIndex = isLite
        ? glass.refractionIndex + refractionBoost
        : ((floatingShadow
                    ? glass.refractionIndex + 0.06
                    : (intensity == GlassIntensity.light
                          ? glass.refractionIndex - 0.04
                          : glass.refractionIndex)) +
                refractionBoost)
            .clamp(1.0, 1.5);

    final resolvedRefractionWidth = isLite
        ? glass.refractionWidth + refractionWidthBoost
        : (floatingShadow
                  ? glass.refractionWidth
                  : (intensity == GlassIntensity.light
                        ? math.max(10.0, glass.refractionWidth - 3.0)
                        : (intensity == GlassIntensity.heavy
                              ? glass.refractionWidth + 4.0
                              : glass.refractionWidth))) +
              refractionWidthBoost;

    final resolvedMagnification =
        !isLite && floatingShadow && magnification == 1.0
        ? 1.01
        : magnification;

    // 适度收敛悬浮透镜色散与饱和度，避免高饱和封面在文字后方过曝畸变。
    final resolvedDispersion = isLite
        ? 0.0
        : (floatingShadow
              ? math.min(glass.dispersion, 0.95)
              : (intensity == GlassIntensity.light
                    ? (glass.dispersion * 0.82).clamp(0.0, 2.0)
                    : glass.dispersion));

    final resolvedSaturation = isLite
        ? glass.saturation
        : (floatingShadow
              ? (isDark ? 1.25 : 1.32)
              : glass.saturation);

    final style = LiquidGlassStyle(
      shape: shape,
      blur: blurSigma,
      color: fillColor,
      refractionIndex: resolvedRefractionIndex,
      refractionWidth: resolvedRefractionWidth,
      magnification: resolvedMagnification,
      dispersion: resolvedDispersion,
      saturation: resolvedSaturation,
      specular: hasNonUniformCorners
          ? const LiquidGlassLight.specular(thickness: 0)
          : isLite
          ? LiquidGlassLight.specular(
              thickness: 0.85,
              sharpness: 0.70,
              angle: 39.0,
              spread: 0.78,
              intensity: isDark ? 0.18 : 0.26,
              color: Colors.white,
            )
          : LiquidGlassLight.specular(
              // 依据 liquid_glass_border.glsl：五次方衰减需要 ~4.5~5.0px 厚度才能在 Android 上抗锯齿平滑过渡；
              // spread 取 0.55 使高光自然集中在 45° 对角弧并向两侧渐隐，避免 360° 死板灰白边框。
              thickness: floatingShadow
                  ? (isDark ? 4.8 : 4.6)
                  : (isDark ? 4.0 : 4.2),
              sharpness: floatingShadow
                  ? (isDark ? 0.44 : 0.50)
                  : 0.46,
              angle: 39.0,
              spread: floatingShadow
                  ? (isDark ? 0.56 : 0.72)
                  : 0.60,
              intensity: floatingShadow
                  ? (isDark ? 0.85 : 1.0)
                  : (isDark ? 0.70 : 0.90),
              // 不强制用高不透明白光覆盖 rimLift，让深色底自然呈现柔滑光学过渡。
              color: isDark ? null : Colors.white.withValues(alpha: 0.72),
            ),
      glow: isLite || hasNonUniformCorners
          ? null
          : LiquidGlassLight.glow(
              thickness: floatingShadow
                  ? (isDark ? 9.0 : 8.5)
                  : 7.5,
              angle: 129.0,
              spread: floatingShadow ? 0.42 : 0.40,
              intensity: floatingShadow
                  ? (isDark ? 0.36 : 0.48)
                  : (isDark ? 0.28 : 0.40),
              color: isDark ? null : Colors.white.withValues(alpha: 0.35),
            ),
      shadow: useNativeShaderChrome
          ? LiquidGlassShadow(
              blur: floatingShadow ? (isDark ? 18.0 : 14.0) : (isNested ? 3.0 : 10.0),
              offset: floatingShadow
                  ? (isDark ? const Offset(0, 4.0) : const Offset(0, 3.0))
                  : (isNested ? const Offset(0, 1.5) : const Offset(0, 3.0)),
              opacity:
                  (floatingShadow
                      ? (isDark ? 0.34 : 0.18)
                      : (isNested
                            ? (isDark ? 0.16 : 0.08)
                            : (isDark ? 0.24 : 0.09))) *
                  effectiveGlassOpacity,
              insideGlass: false,
            )
          : null,
      liteGlass: isLite,
    );

    if (bottomOverhang > 0) {
      content = Padding(
        padding: EdgeInsets.only(bottom: bottomOverhang),
        child: content,
      );
    }
    if (!isLite && intensity == GlassIntensity.heavy) {
      final accent = tokens.colors.accent;
      final shifted = HSLColor.fromColor(accent)
          .withHue((HSLColor.fromColor(accent).hue + 28) % 360)
          .toColor();
      content = Stack(
        fit: StackFit.passthrough,
        children: [
          Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: const Alignment(0.85, -0.85),
                    radius: 1.15,
                    colors: [
                      accent.withValues(alpha: isDark ? 0.12 : 0.09),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
          ),
          Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: const Alignment(-0.85, 0.80),
                    radius: 1.25,
                    colors: [
                      shifted.withValues(alpha: isDark ? 0.10 : 0.07),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
          ),
          content,
        ],
      );
    }
    if (!isLite && intensity == GlassIntensity.heavy) {
      content = LiquidGlassBatch(child: content);
    }
    if (intensity != GlassIntensity.heavy) {
      content = _InsideLiquidGlassScope(child: content);
    }

    Widget surface = LiquidGlassLens(
      style: style,
      opacity: effectiveGlassOpacity,
      touch: interactiveTouch
          ? const LiquidGlassTouch(flex: LiquidGlassFlex.subtle())
          : null,
      child: content,
    );

    if (hasNonUniformCorners) {
      surface = ClipRRect(borderRadius: effectiveBorderRadius, child: surface);
    }

    if (!isLite && (floatingShadow || excludeFromBatch)) {
      surface = LiquidGlassBatch.exclude(child: surface);
    }

    if (!useNativeShaderChrome) {
      surface = CustomPaint(
        painter: activeShadows.isEmpty
            ? null
            : _GlassExteriorShadowPainter(
                borderRadius: lensBorderRadius,
                shadows: activeShadows,
              ),
        foregroundPainter: _GlassOpticalRimPainter(
          borderRadius: lensBorderRadius,
          border: border,
          isDark: isDark,
          floatingShadow: floatingShadow,
          hairline: tokens.colors.hairline,
          hairlineStrong: tokens.colors.hairlineStrong,
        ),
        child: surface,
      );
    } else if (floatingShadow && effectiveGlassOpacity > 0.01) {
      // 极轻菲涅尔发丝轮廓：在纯白浅底与 OLED 纯黑深底上维持晶莹边界，不与 Shader 折射高光冲突。
      surface = CustomPaint(
        foregroundPainter: _GlassFloatingEdgePainter(
          borderRadius: lensBorderRadius,
          isDark: isDark,
          opacity: effectiveGlassOpacity,
        ),
        child: surface,
      );
    }

    if (bottomOverhang > 0) {
      surface = _BottomOverhang(overhang: bottomOverhang, child: surface);
    }

    if (constraints != null || width != null || height != null) {
      surface = Container(
        width: width,
        height: height,
        constraints: constraints,
        child: surface,
      );
    }

    if (margin != null) {
      surface = Padding(padding: margin!, child: surface);
    }

    return surface;
  }

  double _shaderBlur() => switch (intensity) {
    GlassIntensity.light => 2.0,
    GlassIntensity.medium => floatingShadow ? 7.5 : 3.0,
    GlassIntensity.heavy => 16.0,
  };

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
    required bool isNested,
    required bool hasArtworkBackground,
  }) {
    if (isLite) {
      if (isNested && !_isFlutterTest) {
        return isDark
            ? Colors.white.withValues(alpha: 0.08)
            : Colors.white.withValues(alpha: 0.36);
      }
      if (isDark) {
        final base = Color.lerp(
          tokens.colors.surface,
          tokens.colors.surfaceVariant,
          0.35,
        )!;
        return base.withValues(alpha: (opacity * 1.18).clamp(0.60, 0.82));
      }
      return Colors.white.withValues(alpha: (opacity * 1.15).clamp(0.64, 0.76));
    }
    return switch (intensity) {
      GlassIntensity.light => isNested
          ? (isDark ? const Color(0x1EFFFFFF) : const Color(0x38FFFFFF))
          : (isDark
                ? const Color(0x38171A24)
                : (hasArtworkBackground
                      ? const Color(0x2EFFFFFF)
                      : const Color(0x42FFFFFF))),
      GlassIntensity.medium => floatingShadow
          ? (isDark ? const Color(0x57303442) : const Color(0x38FFFFFF))
          : (isDark
                ? const Color(0x52222634)
                : (hasArtworkBackground
                      ? const Color(0x38FFFFFF)
                      : const Color(0x4DFFFFFF))),
      GlassIntensity.heavy => isDark
          ? const Color(0x70161922)
          : (hasArtworkBackground
                ? const Color(0x57FFFFFF)
                : const Color(0x66FFFFFF)),
    };
  }
}

/// 标记子树已处于液态玻璃卡片内部，使嵌套在卡片中的按钮/胶囊自动关闭二次模糊并独立采样卡片表面。
class _InsideLiquidGlassScope extends InheritedWidget {
  const _InsideLiquidGlassScope({required super.child});

  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_InsideLiquidGlassScope>() !=
      null;

  @override
  bool updateShouldNotify(_InsideLiquidGlassScope oldWidget) => false;
}

/// 严格在玻璃圆角轮廓外侧绘制接触阴影与漫射投影，避免半透明玻璃内部发灰，
/// 同时规避 `BlurStyle.outer` 随 offset 偏移产生的锐利“双下巴”伪影。
class _GlassExteriorShadowPainter extends CustomPainter {
  const _GlassExteriorShadowPainter({
    required this.borderRadius,
    required this.shadows,
  });

  final BorderRadius borderRadius;
  final List<BoxShadow> shadows;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty || shadows.isEmpty) return;
    final rect = Offset.zero & size;
    final cardRRect = borderRadius.toRRect(rect);

    var maxExtent = 0.0;
    for (final s in shadows) {
      final extent =
          s.blurRadius * 3 +
          s.spreadRadius.abs() +
          math.max(s.offset.dx.abs(), s.offset.dy.abs());
      if (extent > maxExtent) maxExtent = extent;
    }

    final outerRect = rect.inflate(maxExtent + 8);
    final clipPath = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(outerRect)
      ..addRRect(cardRRect);

    canvas.save();
    canvas.clipPath(clipPath);
    for (final s in shadows) {
      final shadowRRect = cardRRect.shift(s.offset).inflate(s.spreadRadius);
      final paint = Paint()..color = s.color;
      if (s.blurSigma > 0) {
        paint.maskFilter = MaskFilter.blur(BlurStyle.normal, s.blurSigma);
      }
      canvas.drawRRect(shadowRRect, paint);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_GlassExteriorShadowPainter oldDelegate) =>
      borderRadius != oldDelegate.borderRadius ||
      !_listEquals(shadows, oldDelegate.shadows);

  static bool _listEquals(List<BoxShadow> a, List<BoxShadow> b) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}

/// 在玻璃表面最前景绘制顶部微光泽与双层光学边缘高光（外侧定义发丝边 + 内侧对角镜面高光）。
class _GlassOpticalRimPainter extends CustomPainter {
  const _GlassOpticalRimPainter({
    required this.borderRadius,
    required this.border,
    required this.isDark,
    required this.floatingShadow,
    required this.hairline,
    required this.hairlineStrong,
  });

  final BorderRadius borderRadius;
  final BoxBorder? border;
  final bool isDark;
  final bool floatingShadow;
  final Color hairline;
  final Color hairlineStrong;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final rect = Offset.zero & size;
    final cardRRect = borderRadius.toRRect(rect);

    final sheenPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          Colors.white.withValues(alpha: isDark ? 0.02 : 0.26),
          Colors.white.withValues(alpha: 0.0),
        ],
        stops: const [0.0, 0.38],
      ).createShader(rect);
    canvas.drawRRect(cardRRect, sheenPaint);

    if (border != null) {
      border!.paint(canvas, rect, borderRadius: borderRadius);
      return;
    }

    if (isDark) {
      const stroke = 0.65;
      final darkRimPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.white.withValues(alpha: floatingShadow ? 0.16 : 0.13),
            Colors.white.withValues(alpha: 0.04),
            Colors.white.withValues(alpha: floatingShadow ? 0.09 : 0.07),
          ],
          stops: const [0.0, 0.50, 1.0],
        ).createShader(rect);
      canvas.drawRRect(cardRRect.deflate(stroke / 2), darkRimPaint);
      return;
    }

    final outerStroke = floatingShadow ? 0.75 : 0.65;
    final outerPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = outerStroke
      ..color = floatingShadow ? hairline : hairline.withValues(alpha: 0.045);
    canvas.drawRRect(cardRRect.deflate(outerStroke / 2), outerPaint);

    const innerStroke = 0.85;
    final innerPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = innerStroke
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Colors.white.withValues(alpha: 0.92),
          Colors.white.withValues(alpha: 0.28),
          Colors.white.withValues(alpha: 0.62),
        ],
        stops: const [0.0, 0.52, 1.0],
      ).createShader(rect);
    canvas.drawRRect(cardRRect.deflate(1.0), innerPaint);
  }

  @override
  bool shouldRepaint(_GlassOpticalRimPainter oldDelegate) =>
      borderRadius != oldDelegate.borderRadius ||
      border != oldDelegate.border ||
      isDark != oldDelegate.isDark ||
      floatingShadow != oldDelegate.floatingShadow ||
      hairline != oldDelegate.hairline ||
      hairlineStrong != oldDelegate.hairlineStrong;
}

/// 悬浮液态玻璃（底栏 / 迷你播放器 / 悬浮顶栏）的固有曲面微光泽与对角菲涅尔边：
/// 即使玻璃下方为空白纯黑或纯白背景，也能呈现 Apple Liquid Glass 般的弧面厚度与光影层次，
/// 避免均匀描边造成的“平面线框胶囊”感。
class _GlassFloatingEdgePainter extends CustomPainter {
  const _GlassFloatingEdgePainter({
    required this.borderRadius,
    required this.isDark,
    this.opacity = 1.0,
  });

  final BorderRadius borderRadius;
  final bool isDark;
  final double opacity;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty || opacity <= 0.01) return;
    final rect = Offset.zero & size;
    final rrect = borderRadius.toRRect(rect);

    // 1. 曲面光学微光泽：顶部天光反射 + 浅色模式底部微冷灰内反射（模拟真实凸透镜厚度）
    final sheenPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: isDark
            ? [
                Colors.white.withValues(alpha: 0.08 * opacity),
                Colors.white.withValues(alpha: 0.015 * opacity),
                Colors.transparent,
              ]
            : [
                Colors.white.withValues(alpha: 0.36 * opacity),
                Colors.white.withValues(alpha: 0.02 * opacity),
                Colors.transparent,
                const Color(0xFF0F172A).withValues(alpha: 0.035 * opacity),
              ],
        stops: isDark ? const [0.0, 0.36, 1.0] : const [0.0, 0.28, 0.78, 1.0],
      ).createShader(rect);
    canvas.drawRRect(rrect, sheenPaint);

    if (isDark) {
      // 深色底补足 1px 玻璃轮廓高光描边，确保悬浮胶囊在深色彩色封面与暗底上均具清晰边界。
      const darkStroke = 1.0;
      final darkRimPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = darkStroke
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.white.withValues(alpha: 0.18 * opacity),
            Colors.white.withValues(alpha: 0.08 * opacity),
            Colors.white.withValues(alpha: 0.12 * opacity),
          ],
          stops: const [0.0, 0.52, 1.0],
        ).createShader(rect);
      canvas.drawRRect(rrect.deflate(darkStroke / 2), darkRimPaint);
      return;
    }

    // 2. 浅色底双层 3D 玻璃倒角（空白浅灰/纯白底上也具清晰水滴厚度，同时不影响深色封面上的通透折射）：
    //    外层 0.65px 冷银菲涅尔掠射边（下略稳、上极轻）+ 内层 1.2px 纯白对角镜面高光弧。
    const outerStroke = 0.65;
    final outerFresnelPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = outerStroke
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          const Color(0xFF0F172A).withValues(alpha: 0.055 * opacity),
          const Color(0xFF0F172A).withValues(alpha: 0.105 * opacity),
          const Color(0xFF0F172A).withValues(alpha: 0.135 * opacity),
        ],
        stops: const [0.0, 0.55, 1.0],
      ).createShader(rect);
    canvas.drawRRect(rrect.deflate(outerStroke / 2), outerFresnelPaint);

    const innerStroke = 1.2;
    final innerSpecularPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = innerStroke
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Colors.white.withValues(alpha: 0.98 * opacity),
          Colors.white.withValues(alpha: 0.28 * opacity),
          Colors.white.withValues(alpha: 0.85 * opacity),
        ],
        stops: const [0.0, 0.48, 1.0],
      ).createShader(rect);
    canvas.drawRRect(
      rrect.deflate(outerStroke + innerStroke / 2),
      innerSpecularPaint,
    );
  }

  @override
  bool shouldRepaint(_GlassFloatingEdgePainter oldDelegate) =>
      borderRadius != oldDelegate.borderRadius ||
      isDark != oldDelegate.isDark ||
      opacity != oldDelegate.opacity;
}


/// 将贴底玻璃镜头额外延展到底部屏幕外 [overhang] 像素，使顶部左右圆角由着色器原生渲染、
/// 底部圆角自然落在可视区域之外，对外保持原始布局高度。
class _BottomOverhang extends SingleChildRenderObjectWidget {
  const _BottomOverhang({required this.overhang, required super.child});

  final double overhang;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderBottomOverhang(overhang);

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) {
    (renderObject as _RenderBottomOverhang).overhang = overhang;
  }
}

class _RenderBottomOverhang extends RenderShiftedBox {
  _RenderBottomOverhang(this._overhang) : super(null);

  double _overhang;
  double get overhang => _overhang;
  set overhang(double value) {
    if (value == _overhang) return;
    _overhang = value;
    markNeedsLayout();
  }

  BoxConstraints _childConstraints(BoxConstraints constraints) => BoxConstraints(
    minWidth: constraints.minWidth,
    maxWidth: constraints.maxWidth,
    minHeight: constraints.minHeight + _overhang,
    maxHeight: constraints.maxHeight.isFinite
        ? constraints.maxHeight + _overhang
        : double.infinity,
  );

  @override
  Size computeDryLayout(BoxConstraints constraints) {
    final child = this.child;
    if (child == null) return constraints.smallest;
    final size = child.getDryLayout(_childConstraints(constraints));
    return constraints.constrain(
      Size(size.width, math.max(0.0, size.height - _overhang)),
    );
  }

  @override
  void performLayout() {
    final child = this.child;
    if (child == null) {
      size = constraints.smallest;
      return;
    }
    child.layout(_childConstraints(constraints), parentUsesSize: true);
    size = constraints.constrain(
      Size(child.size.width, math.max(0.0, child.size.height - _overhang)),
    );
    (child.parentData! as BoxParentData).offset = Offset.zero;
  }
}
