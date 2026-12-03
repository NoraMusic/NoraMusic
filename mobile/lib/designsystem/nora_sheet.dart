import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:noramusic/designsystem/glass/nora_liquid_glass.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// 液态玻璃弹层与弹窗的轻柔遮罩色，避免深黑遮罩把底层插画/封面压暗发灰，同时足够隔离底层列表与底栏。
Color noraGlassBarrierColor(NoraThemeTokens tokens) =>
    tokens.brightness == Brightness.dark
    ? Colors.black.withValues(alpha: 0.42)
    : Colors.black.withValues(alpha: 0.18);

/// 统一的底部弹层展开/收起动画规格（320ms 展开 / 260ms 收起，尊重减弱动态效果）。
AnimationStyle noraSheetAnimationStyle(BuildContext context) {
  if (MediaQuery.disableAnimationsOf(context)) {
    return const AnimationStyle(
      duration: Duration(milliseconds: 120),
      reverseDuration: Duration(milliseconds: 100),
      curve: Curves.easeOut,
      reverseCurve: Curves.easeIn,
    );
  }
  return const AnimationStyle(
    duration: MotionDurations.modalEnter,
    reverseDuration: MotionDurations.modalExit,
    curve: MotionCurves.modalEnter,
    reverseCurve: MotionCurves.modalExit,
  );
}

/// 全局统一液态玻璃模态弹窗（320ms 轻缩放 0.94 -> 1.0 + 淡入，支持减弱动态效果）。
Future<T?> showNoraDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
  AnimationStyle? animationStyle,
  double initialScale = 0.94,
}) {
  final tokens = NoraThemeTokens.of(context);
  return showGeneralDialog<T>(
    context: context,
    useRootNavigator: true,
    barrierDismissible: barrierDismissible,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor: noraGlassBarrierColor(tokens),
    transitionDuration:
        animationStyle?.duration ??
        MotionDurations.resolve(
          context,
          MotionDurations.modalEnter,
          reduced: const Duration(milliseconds: 120),
        ),
    pageBuilder: (dialogContext, _, _) => builder(dialogContext),
    transitionBuilder: (dialogContext, animation, secondaryAnimation, child) {
      final disableMotion = MediaQuery.disableAnimationsOf(dialogContext);
      final fade = FadeTransition(
        opacity: CurvedAnimation(
          parent: animation,
          curve: MotionCurves.contentFade,
        ),
        child: child,
      );
      if (disableMotion) return fade;
      return ScaleTransition(
        scale: CurvedAnimation(
          parent: animation,
          curve: animationStyle?.curve ?? MotionCurves.modalEnter,
          reverseCurve: animationStyle?.reverseCurve ?? MotionCurves.modalExit,
        ).drive(Tween<double>(begin: initialScale, end: 1.0)),
        child: fade,
      );
    },
  );
}

/// 全局底部弹层容器,与原型 showAppSheet 一致:
/// 抓手 + 可选标题 + 可滚动内容，默认采用四角悬浮的重度液态玻璃面板。
/// [heightFactor] 非空时弹层固定为屏高 × heightFactor,内容区自滚动;
/// 为空时按内容自适应高度。
/// [fullBleed] 让面板贴合屏幕左右与底部，内容负责避让两侧和底部系统安全区。
/// [handleSize] 指定弹层顶部抓手的尺寸。
/// [avoidKeyboard] 控制弹层是否随键盘抬起。没有输入框的底层菜单可以固定在原位。
/// 弹层内通过 `Navigator.pop(context, value)` 可把结果带回给调用方。
/// [replaces] 与新弹层在同一帧交接，保留新弹层原有的退场动画。
Future<T?> showNoraSheet<T>(
  BuildContext context, {
  String? title,
  double? heightFactor,
  bool fullBleed = false,
  bool avoidKeyboard = true,
  Size handleSize = const Size(38, 4.5),
  AnimationStyle? animationStyle,
  RouteSettings? routeSettings,
  PopupRoute<dynamic>? replaces,
  required Widget child,
}) {
  final navigator = Navigator.of(context, rootNavigator: true);
  if (replaces != null &&
      (!replaces.isCurrent || replaces.navigator != navigator)) {
    return Future<T?>.value();
  }
  final tokens = NoraTokens.of(context);
  final isDark = tokens.brightness == Brightness.dark;

  Widget buildSheet(BuildContext sheetContext) {
    final media = MediaQuery.of(sheetContext);
    final view = View.of(sheetContext);
    // 悬浮弹层采用同心贴底外边距（iOS 约 10px 贴合屏幕圆角），不再空出 34px 把底部导航栏露在弹层下方。
    final bottomMargin = fullBleed
        ? 0.0
        : math.max(media.padding.bottom * 0.30, 8.0);
    final sideMargin = fullBleed ? 0.0 : 10.0;
    final viewTopInset = view.padding.top / view.devicePixelRatio;
    final keyboardInset = avoidKeyboard ? media.viewInsets.bottom : 0.0;
    final maxSheetHeight = math.max(
      180.0,
      media.size.height - viewTopInset - 16.0 - keyboardInset,
    );
    final rawBottomInset = math.max(
      media.padding.bottom,
      math.max(
        media.viewPadding.bottom,
        view.viewPadding.bottom / view.devicePixelRatio,
      ),
    );
    final bottomSafeInset = keyboardInset > 0 ? 0.0 : rawBottomInset;
    final bottomContentPadding = bottomSafeInset > 0
        ? bottomSafeInset + 12.0
        : 20.0;
    final handle = Center(
      child: Container(
        width: handleSize.width,
        height: handleSize.height,
        decoration: BoxDecoration(
          color: isDark
              ? Colors.white.withValues(alpha: 0.28)
              : tokens.colors.textSecondary.withValues(alpha: 0.28),
          borderRadius: BorderRadius.circular(999),
        ),
      ),
    );
    final titleWidgets = [
      if (title != null) ...[
        const SizedBox(height: 14),
        Text(
          title,
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: tokens.colors.textPrimary,
          ),
        ),
        SizedBox(height: fullBleed ? 8 : 6),
      ] else
        const SizedBox(height: 12),
    ];

    final double? clampedHeight = heightFactor == null
        ? null
        : (media.size.height * heightFactor).clamp(
            fullBleed ? 180.0 : 120.0,
            fullBleed
                ? maxSheetHeight
                : math.max(120.0, media.size.height - bottomMargin - 48.0),
          );

    final Widget body;
    if (fullBleed) {
      if (clampedHeight != null) {
        body = SizedBox(
          height: clampedHeight,
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              tokens.space.pageH,
              10,
              tokens.space.pageH,
              bottomContentPadding,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                handle,
                ...titleWidgets,
                Expanded(child: child),
              ],
            ),
          ),
        );
      } else {
        body = ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxSheetHeight),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: EdgeInsets.fromLTRB(
                  tokens.space.pageH,
                  10,
                  tokens.space.pageH,
                  0,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [handle, ...titleWidgets],
                ),
              ),
              Flexible(
                child: SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(
                    tokens.space.pageH,
                    0,
                    tokens.space.pageH,
                    bottomContentPadding,
                  ),
                  child: child,
                ),
              ),
            ],
          ),
        );
      }
    } else {
      final floatingBottomPad = math.max(14.0, bottomSafeInset * 0.55);
      final floatingPadding = EdgeInsets.fromLTRB(
        16,
        10,
        16,
        floatingBottomPad,
      );
      body = clampedHeight != null
          ? Padding(
              padding: floatingPadding,
              child: SizedBox(
                height: clampedHeight,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    handle,
                    ...titleWidgets,
                    Expanded(child: child),
                  ],
                ),
              ),
            )
          : SingleChildScrollView(
              child: Padding(
                padding: floatingPadding,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [handle, ...titleWidgets, child],
                ),
              ),
            );
    }

    return Padding(
      padding: EdgeInsets.fromLTRB(
        sideMargin,
        0,
        sideMargin,
        bottomMargin +
            (fullBleed || heightFactor == null ? keyboardInset : 0.0),
      ),
      child: NoraLiquidGlassSurface(
        intensity: GlassIntensity.heavy,
        width: fullBleed ? double.infinity : null,
        borderRadius: fullBleed
            ? const BorderRadius.vertical(top: Radius.circular(28))
            : BorderRadius.circular(28),
        floatingShadow: true,
        excludeFromBatch: true,
        child: ScrollConfiguration(
          behavior: ScrollConfiguration.of(sheetContext)
              .copyWith(overscroll: false),
          child: Material(
            type: MaterialType.transparency,
            child: SafeArea(
              left: true,
              top: false,
              right: true,
              bottom: false,
              child: body,
            ),
          ),
        ),
      ),
    );
  }

  final motion = animationStyle ?? noraSheetAnimationStyle(context);
  final result = showModalBottomSheet<T>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    constraints: fullBleed ? const BoxConstraints(minWidth: double.infinity) : null,
    backgroundColor: Colors.transparent,
    elevation: 0,
    clipBehavior: Clip.none,
    barrierColor: noraGlassBarrierColor(tokens),
    routeSettings: routeSettings,
    sheetAnimationStyle: replaces == null
        ? motion
        : motion.copyWith(duration: Duration.zero),
    builder: buildSheet,
  );
  if (replaces != null) navigator.removeRoute(replaces);
  return result;
}

/// 统一液态玻璃模态对话框，替代不透明的 Material `AlertDialog`。
///
/// 使用重度液态玻璃表面、`OverflowBar` 胶囊操作按钮，并兼容传入标准
/// `TextButton` / `FilledButton` 子节点以保持语义和交互一致性。
class NoraGlassDialog extends StatelessWidget {
  const NoraGlassDialog({
    super.key,
    this.title,
    this.content,
    this.actions,
    this.lite = false,
    this.equalWidthActions = false,
    this.insetPadding = const EdgeInsets.symmetric(
      horizontal: 28,
      vertical: 24,
    ),
    this.maxWidth = 440,
  });

  final Widget? title;
  final Widget? content;
  final List<Widget>? actions;
  final bool lite;
  final bool equalWidthActions;
  final EdgeInsets insetPadding;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final isDark = tokens.brightness == Brightness.dark;
    final hasActions = actions != null && actions!.isNotEmpty;

    return Dialog(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      insetPadding: insetPadding,
      child: ConstrainedBox(
        constraints: BoxConstraints(minWidth: 280, maxWidth: maxWidth),
        child: NoraLiquidGlassSurface(
          intensity: GlassIntensity.heavy,
          borderRadius: BorderRadius.circular(24),
          lite: lite,
          floatingShadow: true,
          excludeFromBatch: true,
          tint: tokens.colors.canvasElevated.withAlpha(isDark ? 0xCC : 0xDC),
          padding: const EdgeInsets.fromLTRB(22, 22, 22, 18),
          child: ScrollConfiguration(
            behavior: ScrollConfiguration.of(context).copyWith(overscroll: false),
            child: Material(
              type: MaterialType.transparency,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (title != null) ...[
                    DefaultTextStyle(
                      style: tokens.typo.heading.copyWith(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: tokens.colors.textPrimary,
                      ),
                      child: title!,
                    ),
                    SizedBox(
                      height: content != null ? 14 : (hasActions ? 18 : 0),
                    ),
                  ],
                  if (content != null) ...[
                    Flexible(
                      child: DefaultTextStyle(
                        style: tokens.typo.body.copyWith(
                          fontSize: 14,
                          height: 1.5,
                          color: tokens.colors.textSecondary,
                        ),
                        child: content!,
                      ),
                    ),
                    if (hasActions) const SizedBox(height: 20),
                  ],
                  if (hasActions)
                    Theme(
                      data: Theme.of(context).copyWith(
                        textButtonTheme: TextButtonThemeData(
                          style: TextButton.styleFrom(
                            backgroundColor: isDark
                                ? Colors.white.withValues(alpha: 0.10)
                                : tokens.colors.textPrimary.withValues(
                                    alpha: 0.06,
                                  ),
                            foregroundColor: tokens.colors.textPrimary,
                            minimumSize: Size(72, equalWidthActions ? 44 : 40),
                            padding: const EdgeInsets.symmetric(horizontal: 18),
                            shape: const StadiumBorder(),
                          ),
                        ),
                        filledButtonTheme: FilledButtonThemeData(
                          style: FilledButton.styleFrom(
                            backgroundColor: tokens.colors.accent,
                            foregroundColor: tokens.colors.textOnAccent,
                            disabledBackgroundColor: tokens.colors.accent
                                .withValues(alpha: 0.36),
                            disabledForegroundColor: tokens.colors.textOnAccent
                                .withValues(alpha: 0.78),
                            minimumSize: Size(76, equalWidthActions ? 44 : 40),
                            padding: const EdgeInsets.symmetric(horizontal: 20),
                            shape: const StadiumBorder(),
                          ),
                        ),
                      ),
                      child: equalWidthActions
                          ? Row(
                              spacing: 10,
                              children: [
                                for (final action in actions!)
                                  Expanded(child: action),
                              ],
                            )
                          : OverflowBar(
                              alignment: MainAxisAlignment.end,
                              spacing: 10,
                              overflowSpacing: 8,
                              children: actions!,
                            ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 统一液态玻璃列表选择对话框，替代不透明的 Material `SimpleDialog`。
class NoraGlassSimpleDialog extends StatelessWidget {
  const NoraGlassSimpleDialog({
    super.key,
    this.title,
    this.children,
    this.insetPadding = const EdgeInsets.symmetric(
      horizontal: 28,
      vertical: 24,
    ),
  });

  final Widget? title;
  final List<Widget>? children;
  final EdgeInsets insetPadding;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    return Dialog(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      insetPadding: insetPadding,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 280, maxWidth: 440),
        child: NoraLiquidGlassSurface(
          intensity: GlassIntensity.heavy,
          borderRadius: BorderRadius.circular(24),
          floatingShadow: true,
          excludeFromBatch: true,
          padding: const EdgeInsets.fromLTRB(22, 22, 22, 16),
          child: ScrollConfiguration(
            behavior: ScrollConfiguration.of(context).copyWith(overscroll: false),
            child: Material(
              type: MaterialType.transparency,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (title != null) ...[
                    DefaultTextStyle(
                      style: tokens.typo.heading.copyWith(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: tokens.colors.textPrimary,
                      ),
                      child: title!,
                    ),
                    const SizedBox(height: 12),
                  ],
                  if (children != null && children!.isNotEmpty)
                    Flexible(
                      child: SingleChildScrollView(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: children!,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
