import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:noramusic/designsystem/glass/nora_liquid_glass.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

enum NoraFloatingGlassMode {
  off('关闭'),
  crystal('清透水晶'),
  liquid('液态玻璃');

  const NoraFloatingGlassMode(this.label);
  final String label;

  static NoraFloatingGlassMode preferredOf(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<NoraFloatingGlassScope>()
          ?.mode ??
      liquid;
}

class NoraFloatingGlassScope extends InheritedWidget {
  const NoraFloatingGlassScope({
    super.key,
    required this.mode,
    required super.child,
  });

  final NoraFloatingGlassMode mode;

  @override
  bool updateShouldNotify(NoraFloatingGlassScope oldWidget) =>
      mode != oldWidget.mode;
}

/// Shared material for the floating controls on the two main tabs.
class NoraFloatingGlass extends StatelessWidget {
  const NoraFloatingGlass({
    super.key,
    this.enableBlur = true,
    this.interactiveTouch = false,
    this.height,
    required this.child,
  });

  final bool enableBlur;
  final bool interactiveTouch;
  final double? height;
  final Widget child;

  static bool blurEnabledOf(BuildContext context) =>
      NoraGlassEffectsScope.enabledOf(context) &&
      NoraFloatingGlassMode.preferredOf(context) != NoraFloatingGlassMode.off;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraThemeTokens.of(context);
    final c = tokens.colors;
    final dark = tokens.brightness == Brightness.dark;
    final mode = enableBlur && blurEnabledOf(context)
        ? NoraFloatingGlassMode.preferredOf(context)
        : NoraFloatingGlassMode.off;

    // 液态玻璃模式直接复用本项目统一的 NoraLiquidGlassSurface（真 Shader 折射 + 色散 + 边缘高光 + 接触阴影），
    // 并传入准确 height 以确保胶囊与圆形按钮的倒角半径（height / 2）与材质完全一致。
    if (mode == NoraFloatingGlassMode.liquid) {
      return NoraLiquidGlassSurface(
        intensity: GlassIntensity.medium,
        isPill: true,
        height: height,
        interactiveTouch: interactiveTouch,
        floatingShadow: true,
        excludeFromBatch: true,
        padding: EdgeInsets.zero,
        tint: c.canvasElevated.withAlpha(dark ? 0x76 : 0x4A),
        child: Material(type: MaterialType.transparency, child: child),
      );
    }

    final radius = tokens.shape.rPill;
    final (blur, fill) = switch (mode) {
      NoraFloatingGlassMode.off => (0.0, c.canvasElevated),
      NoraFloatingGlassMode.crystal => (
        20.0,
        c.canvasElevated.withValues(alpha: dark ? 0.56 : 0.50),
      ),
      NoraFloatingGlassMode.liquid => (0.0, c.canvasElevated),
    };

    final content = Material(color: fill, child: child);
    return ClipRRect(
      borderRadius: radius,
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          borderRadius: radius,
          border: Border.all(
            color: dark
                ? c.textPrimary.withValues(alpha: 0.14)
                : c.textPrimary.withValues(alpha: 0.08),
            width: 0.8,
          ),
        ),
        child: blur == 0
            ? content
            : BackdropFilter(
                filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
                child: content,
              ),
      ),
    );
  }
}

/// 首页（发现 / 我的）共用的栅格与视觉层级令牌，全部由 [NoraThemeTokens] 派生。
@immutable
class NoraHomeTokens {
  const NoraHomeTokens._({
    required this.pageHorizontal,
    required this.gridGap,
    required this.sectionTitleGap,
    required this.sectionGap,
    required this.cardRadius,
    required this.innerRadius,
    required this.pillRadius,
    required this.cardBorderColor,
    required this.sectionTitleStyle,
  });

  factory NoraHomeTokens.of(BuildContext context) {
    final tokens = NoraThemeTokens.of(context);
    final dark = tokens.brightness == Brightness.dark;
    return NoraHomeTokens._(
      pageHorizontal: tokens.space.lg,
      gridGap: tokens.space.md,
      sectionTitleGap: tokens.space.sm + tokens.space.xxs,
      sectionGap: tokens.space.xl + tokens.space.xxs,
      cardRadius: BorderRadius.circular(tokens.space.xl),
      innerRadius: tokens.shape.rSm,
      pillRadius: tokens.shape.rPill,
      cardBorderColor: dark
          ? tokens.colors.hairline
          : tokens.colors.textPrimary.withValues(alpha: 0.05),
      sectionTitleStyle: tokens.typo.heading.copyWith(
        fontSize: 18,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.25,
        height: 1.25,
        color: tokens.colors.textPrimary,
      ),
    );
  }

  /// 全局左右安全边距（16px）。
  final double pageHorizontal;

  /// Bento 网格及横向列表间距（12px）。
  final double gridGap;

  /// 板块标题与内容间距（10px）。
  final double sectionTitleGap;

  /// 不同板块之间的纵向间距（22px）。
  final double sectionGap;

  /// 大型容器卡片圆角（20px）。
  final BorderRadius cardRadius;

  /// 内部嵌套元素或小型封面圆角（12px）。
  final BorderRadius innerRadius;

  /// 胶囊按钮圆角（999px）。
  final BorderRadius pillRadius;

  /// 浅色底上界定白色卡片边界的 1px 轻描边颜色。
  final Color cardBorderColor;

  /// 全站统一的板块标题样式（18px SemiBold）。
  final TextStyle sectionTitleStyle;

  BorderSide get cardBorder => BorderSide(color: cardBorderColor, width: 1);
}

/// 统一横向滚动列表右边缘的渐隐遮罩，避免卡片和文字被生硬裁切。
class NoraHorizontalFadeEdge extends StatelessWidget {
  const NoraHorizontalFadeEdge({
    super.key,
    required this.child,
    this.fadeWidth,
    this.showFade = true,
  });

  final Widget child;
  final double? fadeWidth;
  final bool showFade;

  @override
  Widget build(BuildContext context) {
    if (!showFade) return child;
    final tokens = NoraThemeTokens.of(context);
    final canvas = tokens.colors.canvas;
    final width = fadeWidth ?? tokens.space.xxl;
    return Stack(
      fit: StackFit.passthrough,
      children: [
        child,
        PositionedDirectional(
          end: 0,
          top: 0,
          bottom: 0,
          width: width,
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: AlignmentDirectional.centerStart,
                  end: AlignmentDirectional.centerEnd,
                  colors: [
                    canvas.withValues(alpha: 0),
                    canvas.withValues(alpha: 0.85),
                    canvas,
                  ],
                  stops: const [0, 0.72, 1],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class NoraFloatingHeader extends StatefulWidget {
  const NoraFloatingHeader({
    super.key,
    required this.body,
    required this.leading,
    required this.actions,
  });

  final Widget body;
  final Widget leading;
  final List<NoraFloatingHeaderAction> actions;
  static const maxContentWidth = 680.0;

  /// 两个首页和底栏都使用同一条避开物理安全区的 16px 内容基准线。
  static EdgeInsets contentInsetsOf(
    BuildContext context, {
    double? viewportWidth,
  }) {
    final home = NoraHomeTokens.of(context);
    final padding = MediaQuery.paddingOf(context);
    final viewPadding = MediaQuery.viewPaddingOf(context);
    final left = math.max(padding.left, viewPadding.left);
    final right = math.max(padding.right, viewPadding.right);
    final width = viewportWidth ?? MediaQuery.sizeOf(context).width;
    final gutter = math.max(
      home.pageHorizontal,
      (width - left - right - maxContentWidth) / 2,
    );
    return EdgeInsets.only(left: left + gutter, right: right + gutter);
  }

  static double _singleLineHeight(NoraThemeTokens tokens, TextScaler scaler) {
    final style = tokens.typo.body;
    return scaler.scale(style.fontSize!) * (style.height ?? 1.4);
  }

  static const double _baseHeight = 42.0;

  static double _maximumHeight(BuildContext context, NoraThemeTokens tokens) {
    final width =
        MediaQuery.sizeOf(context).width - contentInsetsOf(context).horizontal;
    final leadingWidth = 2 * _baseHeight + tokens.space.xxl;
    final actionLimit = (width - leadingWidth - 2 * tokens.space.sm) / 2;
    return actionLimit.clamp(
      _baseHeight,
      math.max(_baseHeight, tokens.heights.rowCompact),
    );
  }

  static TextScaler leadingTextScalerOf(BuildContext context) {
    final tokens = NoraThemeTokens.of(context);
    final available = _maximumHeight(context, tokens) - tokens.space.md;
    return MediaQuery.textScalerOf(context).clamp(
      maxScaleFactor:
          available / _singleLineHeight(tokens, TextScaler.noScaling),
    );
  }

  static double heightOf(BuildContext context) {
    final tokens = NoraThemeTokens.of(context);
    return math.max(
      _baseHeight,
      _singleLineHeight(tokens, leadingTextScalerOf(context)) +
          tokens.space.md,
    );
  }

  static double _topOf(BuildContext context) =>
      math.max(
        MediaQuery.viewPaddingOf(context).top,
        MediaQuery.paddingOf(context).top,
      ) +
      NoraThemeTokens.of(context).space.sm;

  static double contentTopInset(BuildContext context) {
    final space = NoraThemeTokens.of(context).space;
    return _topOf(context) + heightOf(context) + space.md;
  }

  @override
  State<NoraFloatingHeader> createState() => _NoraFloatingHeaderState();
}

class _NoraFloatingHeaderState extends State<NoraFloatingHeader> {
  bool _scrolled = false;

  bool _handleScroll(ScrollNotification notification) {
    if (notification.depth == 0 && notification.metrics.axis == Axis.vertical) {
      final scrolled = notification.metrics.pixels > 8.0;
      if (scrolled != _scrolled) {
        setState(() => _scrolled = scrolled);
      }
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final tokens = NoraThemeTokens.of(context);
    final space = tokens.space;
    final insets = NoraFloatingHeader.contentInsetsOf(context);
    final dark = tokens.brightness == Brightness.dark;
    final top = NoraFloatingHeader._topOf(context);
    final height = NoraFloatingHeader.heightOf(context);
    final enableBlur = NoraFloatingGlass.blurEnabledOf(context);
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final fadeHeight = top + height * 0.72;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarBrightness: tokens.brightness,
        statusBarIconBrightness: dark ? Brightness.light : Brightness.dark,
        systemStatusBarContrastEnforced: false,
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarIconBrightness: dark
            ? Brightness.light
            : Brightness.dark,
        systemNavigationBarContrastEnforced: false,
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          NotificationListener<ScrollNotification>(
            onNotification: _handleScroll,
            child: widget.body,
          ),
          // 顶部无硬边渐进式毛玻璃羽化：仅柔和保护状态栏可读性，
          // 让彩色内容直接滑入液态玻璃搜索胶囊后方，不出现矩形割裂边线。
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: fadeHeight,
            child: IgnorePointer(
              child: TweenAnimationBuilder<double>(
                tween: Tween(end: _scrolled ? 1.0 : 0.0),
                duration: reduceMotion ? Duration.zero : tokens.motion.normal,
                curve: Curves.easeOutCubic,
                builder: (context, t, _) {
                  if (t <= 0.001) return const SizedBox.shrink();
                  final canvas = tokens.colors.canvas;
                  final gradientScrim = DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          canvas.withValues(alpha: (dark ? 0.56 : 0.42) * t),
                          canvas.withValues(alpha: (dark ? 0.24 : 0.16) * t),
                          canvas.withValues(alpha: 0),
                        ],
                        stops: const [0.0, 0.58, 1.0],
                      ),
                    ),
                    child: const SizedBox.expand(),
                  );
                  if (!enableBlur) return gradientScrim;
                  // 三段渐进模糊带（顶部最柔、向下渐弱），消除 BackdropFilter 的硬下边缘。
                  final bands = [
                    (top + space.sm, 1.8 * t),
                    (top * 0.88, 3.2 * t),
                    (top * 0.62, 5.0 * t),
                  ];
                  return Stack(
                    fit: StackFit.expand,
                    children: [
                      for (final (bandHeight, sigma) in bands)
                        Positioned(
                          top: 0,
                          left: 0,
                          right: 0,
                          height: bandHeight,
                          child: ClipRect(
                            child: BackdropFilter(
                              filter: ImageFilter.blur(
                                sigmaX: sigma,
                                sigmaY: sigma,
                              ),
                              child: const SizedBox.expand(),
                            ),
                          ),
                        ),
                      gradientScrim,
                    ],
                  );
                },
              ),
            ),
          ),
          Positioned(
            top: top,
            left: insets.left,
            right: insets.right,
            height: height,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: NoraFloatingGlass(
                    enableBlur: enableBlur,
                    height: height,
                    child: widget.leading,
                  ),
                ),
                for (final action in widget.actions) ...[
                  SizedBox(width: space.sm),
                  SizedBox.square(
                    dimension: height,
                    child: action._withHeight(height),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class NoraFloatingHeaderAction extends StatelessWidget {
  const NoraFloatingHeaderAction({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.statusColor,
    this.badgeLabel,
    this.height,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;
  final Color? statusColor;
  final String? badgeLabel;
  final double? height;

  NoraFloatingHeaderAction _withHeight(double value) =>
      NoraFloatingHeaderAction(
        key: key,
        icon: icon,
        tooltip: tooltip,
        onPressed: onPressed,
        statusColor: statusColor,
        badgeLabel: badgeLabel,
        height: value,
      );

  @override
  Widget build(BuildContext context) {
    final tokens = NoraThemeTokens.of(context);
    return NoraFloatingGlass(
      enableBlur: NoraFloatingGlass.blurEnabledOf(context),
      height: height,
      child: Tooltip(
        message: tooltip,
        child: InkWell(
          onTap: onPressed,
          child: Stack(
            alignment: Alignment.center,
            children: [
              if (badgeLabel case final label?)
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      icon,
                      size: tokens.heights.iconSm + 2,
                      color: tokens.colors.textPrimary,
                      applyTextScaling: false,
                    ),
                    Text(
                      label,
                      maxLines: 1,
                      textScaler: TextScaler.noScaling,
                      style: tokens.typo.label.copyWith(
                        fontSize: 9,
                        height: 1.05,
                        fontWeight: FontWeight.w700,
                        color: tokens.colors.textSecondary,
                      ),
                    ),
                  ],
                )
              else
                Icon(
                  icon,
                  size: tokens.heights.iconMd,
                  color: tokens.colors.textPrimary,
                  applyTextScaling: false,
                ),
              if (statusColor case final color?)
                PositionedDirectional(
                  top: tokens.space.sm + tokens.space.xxs,
                  end: tokens.space.sm + tokens.space.xxs,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: color,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: tokens.colors.canvasElevated,
                        width: 1.5,
                      ),
                    ),
                    child: SizedBox.square(dimension: tokens.space.sm + 1),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 播放三角形的重心偏左，向右移 1dp 以和圆形播放控件光学对齐。
class NoraFloatingPlayIcon extends StatelessWidget {
  const NoraFloatingPlayIcon({super.key, required this.size, this.color});

  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) => Transform.translate(
    offset: const Offset(1, 0),
    child: Icon(
      Icons.play_arrow_rounded,
      size: size,
      color: color,
      applyTextScaling: false,
    ),
  );
}
