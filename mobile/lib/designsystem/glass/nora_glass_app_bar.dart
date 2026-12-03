import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:liquid_glass_easy/liquid_glass_easy.dart';
import 'package:noramusic/designsystem/glass/nora_liquid_glass.dart';
import 'package:noramusic/designsystem/nora_buttons.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// 把固定顶栏叠在页面的滚动视图之上，状态栏区域也参与背景采样。
class ImmersiveGlassAppBar extends StatefulWidget {
  const ImmersiveGlassAppBar({
    super.key,
    required this.header,
    required this.bodyBuilder,
    this.toolbarHeight,
    this.backdropBrightness,
    this.tint,
    this.toolbarInsets,
  });

  final Widget header;

  /// 将传入的顶部留白放进滚动视图的 padding 或首个 sliver。
  final Widget Function(double topPadding) bodyBuilder;

  /// 自定义工具栏的高度，不含状态栏。
  final double? toolbarHeight;

  /// 播放场景可指定和全局主题不同的背景亮度及玻璃底色。
  final Brightness? backdropBrightness;
  final Color? tint;

  /// 工具栏在系统安全区内的额外缩进，用于与滚动内容对齐。
  final EdgeInsets? toolbarInsets;

  @override
  State<ImmersiveGlassAppBar> createState() => _ImmersiveGlassAppBarState();
}

class _ImmersiveGlassAppBarState extends State<ImmersiveGlassAppBar> {
  static const _fadeDistance = 40.0;
  static const _maxBlur = 16.0;
  final _fraction = ValueNotifier(0.0);

  void _updateGlass(int depth, ScrollMetrics metrics) {
    if (depth == 0 && metrics.axis == Axis.vertical) {
      _fraction.value = (metrics.pixels / _fadeDistance).clamp(0.0, 1.0);
    }
  }

  @override
  void dispose() {
    _fraction.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = NoraTokens.of(context);
    final isDark =
        (widget.backdropBrightness ?? tokens.brightness) == Brightness.dark;
    final statusStyle = isDark
        ? SystemUiOverlayStyle.light
        : SystemUiOverlayStyle.dark;
    final topInset = MediaQuery.paddingOf(context).top;
    final toolbarHeight =
        widget.toolbarHeight ?? NoraGlassToolbar.heightOf(context);
    final toolbarInsets = widget.toolbarInsets;
    final effectsEnabled = NoraGlassEffectsScope.enabledOf(context);

    return Stack(
      fit: StackFit.expand,
      children: [
        SafeArea(
          top: false,
          bottom: false,
          child: NotificationListener<ScrollMetricsNotification>(
            onNotification: (notification) {
              _updateGlass(notification.depth, notification.metrics);
              return false;
            },
            child: NotificationListener<ScrollNotification>(
              onNotification: (notification) {
                _updateGlass(notification.depth, notification.metrics);
                return false;
              },
              child: widget.bodyBuilder(
                topInset + toolbarHeight + tokens.space.sm,
              ),
            ),
          ),
        ),
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: topInset + toolbarHeight,
          child: AnnotatedRegion<SystemUiOverlayStyle>(
            value: SystemUiOverlayStyle(
              statusBarColor: Colors.transparent,
              statusBarBrightness: statusStyle.statusBarBrightness,
              statusBarIconBrightness: statusStyle.statusBarIconBrightness,
              systemStatusBarContrastEnforced: false,
            ),
            child: Listener(
              behavior: HitTestBehavior.opaque,
              child: Stack(
                clipBehavior: Clip.none,
                fit: StackFit.expand,
                children: [
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    bottom: -14,
                    child: IgnorePointer(
                      child: ValueListenableBuilder<double>(
                        valueListenable: _fraction,
                        builder: (context, fraction, _) {
                          if (fraction == 0) return const SizedBox.shrink();

                          final surface =
                              widget.tint ?? tokens.colors.canvasElevated;
                          if (!effectsEnabled) {
                            return ColoredBox(
                              color: surface.withValues(alpha: 1.0),
                            );
                          }
                          // 对齐 Apple iOS 26/27 软羽化顶栏边缘（LiquidGlassScrollEdge）：
                          // 使用 easeInQuart 保持标题区足够模糊与遮蔽，底部 14px 柔和羽化融入内容。
                          final sigma = _maxBlur * fraction;
                          final tintAlpha = (isDark ? 0.78 : 0.72) * fraction;
                          return LiquidGlassScrollEdge(
                            edge: LiquidGlassEdge.top,
                            color: surface.withValues(alpha: tintAlpha),
                            blur: sigma,
                            curve: Curves.easeInCubic,
                            blurCurve: LiquidGlassScrollEdge.defaultBlurCurve,
                            style: LiquidGlassScrollEdgeStyle.soft,
                          );
                        },
                      ),
                    ),
                  ),
                  Padding(
                    padding: EdgeInsets.only(top: topInset),
                    child: SafeArea(
                      top: false,
                      bottom: false,
                      minimum: toolbarInsets == null
                          ? tokens.space.pageInsets
                          : EdgeInsets.zero,
                      child: toolbarInsets == null
                          ? widget.header
                          : Padding(
                              padding: toolbarInsets,
                              child: widget.header,
                            ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// 统一返回按钮、单行标题和操作位。标题会避让两侧实际占用的宽度。
class NoraGlassToolbar extends StatelessWidget {
  const NoraGlassToolbar({
    super.key,
    required this.onBack,
    this.title,
    this.showTitle = true,
    this.trailing,
    this.centerTitle = true,
    this.backIcon = Icons.arrow_back_ios_new_rounded,
    this.backButtonSize = 40,
    this.subtitle,
    this.titleLeading,
  });

  final VoidCallback onBack;
  final String? title;
  final bool showTitle;
  final Widget? trailing;
  final bool centerTitle;
  final IconData backIcon;
  final double backButtonSize;
  final String? subtitle;
  final Widget? titleLeading;

  /// 标准工具栏至少为 kToolbarHeight，给放大的文字保留完整高度。
  static double heightOf(BuildContext context, {bool hasSubtitle = false}) {
    final tokens = NoraTokens.of(context);
    final scaler = MediaQuery.textScalerOf(context);
    double lineHeight(TextStyle style) =>
        scaler.scale(style.fontSize!) * (style.height ?? 1.25);

    return math.max(
      kToolbarHeight,
      lineHeight(tokens.typo.title) +
          (hasSubtitle ? lineHeight(tokens.typo.caption) : 0) +
          tokens.space.sm,
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = NoraTokens.of(context);
    Widget? middle;
    if (title != null) {
      middle = NoraGlassTitle(title!, style: tokens.typo.title);
      if (subtitle != null) {
        middle = Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: centerTitle
              ? CrossAxisAlignment.center
              : CrossAxisAlignment.start,
          children: [
            middle,
            Text(
              subtitle!,
              maxLines: 1,
              overflow: TextOverflow.fade,
              softWrap: false,
              style: tokens.typo.caption.copyWith(
                color: tokens.colors.textSecondary,
              ),
            ),
          ],
        );
      }
      if (titleLeading != null) {
        middle = Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            titleLeading!,
            SizedBox(width: tokens.space.sm),
            Flexible(child: middle),
          ],
        );
      }
      middle = AnimatedOpacity(
        opacity: showTitle ? 1 : 0,
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : tokens.motion.fast,
        child: middle,
      );
    }

    return NavigationToolbar(
      centerMiddle: centerTitle,
      middleSpacing: tokens.space.sm,
      leading: Center(
        widthFactor: 1,
        child: NoraGlassIconButton(
          icon: backIcon,
          size: backButtonSize,
          tooltip: '返回',
          minTapSize: kMinInteractiveDimension,
          floating: true,
          onTap: onBack,
        ),
      ),
      middle: middle,
      trailing: trailing,
    );
  }
}

/// 标题放不下时只在文字区内渐隐，保留完整的无障碍名称。
class NoraGlassTitle extends StatelessWidget {
  const NoraGlassTitle(this.title, {super.key, this.style});

  final String title;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraTokens.of(context);
    final titleStyle = (style ?? tokens.typo.title).copyWith(
      color: style?.color ?? tokens.colors.textPrimary,
    );
    final label = Semantics(
      header: true,
      child: Text(
        title,
        maxLines: 1,
        softWrap: false,
        overflow: TextOverflow.fade,
        style: titleStyle,
      ),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final painter = TextPainter(
          text: TextSpan(
            text: title,
            style: DefaultTextStyle.of(context).style.merge(titleStyle),
          ),
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
          locale: Localizations.maybeLocaleOf(context),
          maxLines: 1,
        )..layout();
        final overflows = painter.width > constraints.maxWidth;
        painter.dispose();
        if (!overflows) return label;

        return ShaderMask(
          blendMode: BlendMode.dstIn,
          shaderCallback: (bounds) {
            final fade = math.min(0.2, tokens.space.sm / bounds.width);
            return LinearGradient(
              colors: const [
                Colors.transparent,
                Colors.white,
                Colors.white,
                Colors.transparent,
              ],
              stops: [0, fade, 1 - fade, 1],
            ).createShader(bounds);
          },
          child: label,
        );
      },
    );
  }
}
