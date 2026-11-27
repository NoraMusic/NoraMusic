import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:noramusic/theme/tokens/motion_tokens.dart';

/// 声明式路由使用的 iOS 空间推入 Page：
/// 内部创建 [NoraCupertinoPageRoute]，同时保留原生左/右边缘滑动返回与中途取消回弹。
class NoraCupertinoPage<T> extends Page<T> {
  /// 创建支持 iOS 交互式返回的页面描述。
  const NoraCupertinoPage({
    super.key,
    super.name,
    super.arguments,
    super.restorationId,
    this.title,
    required this.child,
  });

  /// 页面标题（供 Cupertino 转场导航栏/无障碍语义使用）。
  final String? title;

  /// 页面主体。
  final Widget child;

  @override
  Route<T> createRoute(BuildContext context) => NoraCupertinoPageRoute<T>(
    settings: this,
    pageTitle: title,
    builder: (_) => child,
  );
}

/// 原生 Apple 风格空间转场路由（支持 1:1 跟手边缘滑动返回 + RTL 自动镜像）：
/// - 前进 Push：新页从起始侧外滑入（300ms），旧页联动视差偏移 28% 并叠加轻量压暗遮罩
/// - 返回 Pop：250ms 顺滑退出，支持边缘拖拽随时取消并自动回弹恢复
/// - 减弱动态效果：自动退化为柔和淡入淡出
class NoraCupertinoPageRoute<T> extends PageRoute<T>
    with CupertinoRouteTransitionMixin<T> {
  /// 创建标准空间推入路由。
  NoraCupertinoPageRoute({
    required this.builder,
    this.pageTitle,
    super.settings,
    this.maintainState = true,
    super.fullscreenDialog = false,
  });

  /// 页面构建器。
  final WidgetBuilder builder;

  /// 页面标题。
  final String? pageTitle;

  @override
  final bool maintainState;

  @override
  String? get title => pageTitle;

  @override
  Duration get transitionDuration => MotionDurations.pageEnter;

  @override
  Duration get reverseTransitionDuration => MotionDurations.pageExit;

  @override
  Widget buildContent(BuildContext context) => builder(context);

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (MediaQuery.disableAnimationsOf(context)) {
      return FadeTransition(
        opacity: CurvedAnimation(
          parent: animation,
          curve: MotionCurves.contentFade,
        ),
        child: child,
      );
    }

    // 保留 CupertinoRouteTransitionMixin 的原生边缘手势检测器与 1:1 跟手滑出，
    // 同时叠加轻量级下层压暗遮罩（无 Opacity SaveLayer）增强空间层次感。
    final cachedWithDim = Stack(
      fit: StackFit.passthrough,
      children: [
        RepaintBoundary(child: child),
        Positioned.fill(
          child: IgnorePointer(
            child: AnimatedBuilder(
              animation: secondaryAnimation,
              builder: (context, _) {
                final alpha = (0.08 * secondaryAnimation.value).clamp(0.0, 0.08);
                if (alpha <= 0.001) return const SizedBox.shrink();
                return ColoredBox(
                  color: Colors.black.withValues(alpha: alpha),
                );
              },
            ),
          ),
        ),
      ],
    );

    return super.buildTransitions(
      context,
      animation,
      secondaryAnimation,
      cachedWithDim,
    );
  }

  /// 构建空间联动推入转场（RTL 自动适配，无 SaveLayer 透明度闪烁）。
  static Widget buildSpatialPushTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final isRtl = Directionality.of(context) == TextDirection.rtl;
    final dir = isRtl ? -1.0 : 1.0;

    final primaryCurved = CurvedAnimation(
      parent: animation,
      curve: MotionCurves.pageEnter,
      reverseCurve: MotionCurves.pageExit,
    );
    final secondaryCurved = CurvedAnimation(
      parent: secondaryAnimation,
      curve: MotionCurves.pageEnter,
      reverseCurve: MotionCurves.pageExit,
    );

    final enterSlide = Tween<Offset>(
      begin: Offset(dir, 0.0),
      end: Offset.zero,
    ).animate(primaryCurved);

    final exitParallax = Tween<Offset>(
      begin: Offset.zero,
      end: Offset(-dir * 0.28, 0.0),
    ).animate(secondaryCurved);

    final cachedChild = RepaintBoundary(child: child);

    // 底层页面联动视差 + 顶部轻量压暗遮罩（不使用 Opacity SaveLayer）
    final parallaxed = SlideTransition(
      position: exitParallax,
      child: Stack(
        fit: StackFit.passthrough,
        children: [
          cachedChild,
          Positioned.fill(
            child: IgnorePointer(
              child: AnimatedBuilder(
                animation: secondaryCurved,
                builder: (context, _) {
                  final alpha = (0.08 * secondaryCurved.value).clamp(0.0, 0.08);
                  if (alpha <= 0.001) return const SizedBox.shrink();
                  return ColoredBox(
                    color: Colors.black.withValues(alpha: alpha),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );

    return SlideTransition(
      position: enterSlide,
      child: AnimatedBuilder(
        animation: primaryCurved,
        builder: (context, inner) {
          final value = primaryCurved.value;
          if (value <= 0.001 || value >= 0.999) {
            return inner!;
          }
          final shadowAlpha = (0.12 * (1.0 - ((value - 0.82).clamp(0.0, 0.18) / 0.18)))
              .clamp(0.0, 0.12);
          return DecoratedBox(
            decoration: BoxDecoration(
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: shadowAlpha),
                  blurRadius: 20,
                  offset: Offset(-dir * 4, 0),
                ),
              ],
            ),
            child: inner,
          );
        },
        child: parallaxed,
      ),
    );
  }
}

/// 模态全屏页（如全屏播放器）使用的声明式 Page：
/// 底部顺滑推入（320ms / 260ms），保持底层非透明以便下拉拖拽关闭时自然透出下层页面。
class NoraModalSheetPage<T> extends Page<T> {
  /// 创建底部模态展开页面。
  const NoraModalSheetPage({
    super.key,
    super.name,
    super.arguments,
    super.restorationId,
    required this.child,
  });

  /// 页面主体。
  final Widget child;

  @override
  Route<T> createRoute(BuildContext context) =>
      _NoraModalSheetRoute<T>(settings: this, builder: (_) => child);
}

class _NoraModalSheetRoute<T> extends PageRoute<T> {
  _NoraModalSheetRoute({
    required this.builder,
    super.settings,
  });

  final WidgetBuilder builder;

  @override
  bool get opaque => false;

  @override
  bool get barrierDismissible => false;

  @override
  Color? get barrierColor => null;

  @override
  String? get barrierLabel => null;

  @override
  bool get maintainState => true;

  @override
  Duration get transitionDuration => MotionDurations.modalEnter;

  @override
  Duration get reverseTransitionDuration => MotionDurations.modalExit;

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) =>
      builder(context);

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (MediaQuery.disableAnimationsOf(context)) {
      return FadeTransition(
        opacity: CurvedAnimation(
          parent: animation,
          curve: MotionCurves.contentFade,
        ),
        child: child,
      );
    }

    final curved = CurvedAnimation(
      parent: animation,
      curve: MotionCurves.modalEnter,
      reverseCurve: MotionCurves.modalExit,
    );

    final slide = Tween<Offset>(
      begin: const Offset(0.0, 1.0),
      end: Offset.zero,
    ).animate(curved);

    return Stack(
      fit: StackFit.expand,
      children: [
        IgnorePointer(
          child: AnimatedBuilder(
            animation: curved,
            builder: (context, _) {
              final alpha = (0.26 * curved.value).clamp(0.0, 0.26);
              if (alpha <= 0.001) return const SizedBox.shrink();
              return ColoredBox(
                color: Colors.black.withValues(alpha: alpha),
              );
            },
          ),
        ),
        SlideTransition(
          position: slide,
          child: RepaintBoundary(child: child),
        ),
      ],
    );
  }
}

/// 供 `ThemeData.pageTransitionsTheme` 使用的统一转场构建器：
/// 确保普通 `MaterialPageRoute` 与 `GoRoute` 页面保持一致的 iOS 空间联动手感。
class NoraPageTransitionsBuilder extends PageTransitionsBuilder {
  /// 创建全局统一页面转场构建器。
  const NoraPageTransitionsBuilder();

  static const _cupertinoBuilder = CupertinoPageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (MediaQuery.disableAnimationsOf(context)) {
      return FadeTransition(
        opacity: CurvedAnimation(
          parent: animation,
          curve: MotionCurves.contentFade,
        ),
        child: child,
      );
    }

    if (route.fullscreenDialog) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: MotionCurves.modalEnter,
        reverseCurve: MotionCurves.modalExit,
      );
      return SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0.0, 1.0),
          end: Offset.zero,
        ).animate(curved),
        child: RepaintBoundary(child: child),
      );
    }

    return _cupertinoBuilder.buildTransitions<T>(
      route,
      context,
      animation,
      secondaryAnimation,
      RepaintBoundary(child: child),
    );
  }
}
