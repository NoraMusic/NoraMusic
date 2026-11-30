import 'dart:math' as math;

import 'package:flutter/cupertino.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

Duration _pageEnterDuration(Duration configured) =>
    configured.isNegative ? MotionDurations.pageEnter : configured;

Duration _pageExitDuration(Duration enter) =>
    enter < MotionDurations.pageExit ? enter : MotionDurations.pageExit;

mixin _NoraRouteMotion<T> on PageRoute<T> {
  bool get _disableMotion =>
      navigator?.context
          .getInheritedWidgetOfExactType<MediaQuery>()
          ?.data
          .disableAnimations ??
      false;

  @override
  TickerFuture didPush() {
    controller?.duration = transitionDuration;
    return super.didPush();
  }

  @override
  bool didPop(T? result) {
    controller?.reverseDuration = reverseTransitionDuration;
    return super.didPop(result);
  }
}

/// 播放菜单与从菜单直接打开的页面共用的路由标记。
abstract final class NoraPageEntry {
  static const playerMenu = 'player-menu';
  static const playerMenuParallax = -0.22;
}

/// 从播放选项进入的全屏页面所用的转场。
enum NoraPlayerMenuTransition { parallax, drive }

/// 声明式路由使用的页面，支持 Flutter 的边缘滑动返回。
class NoraCupertinoPage<T> extends Page<T> {
  const NoraCupertinoPage({
    super.key,
    super.name,
    super.arguments,
    super.restorationId,
    this.title,
    this.slideFromEdge = false,
    this.playerMenuTransition,
    required this.child,
  });

  final String? title;
  final bool slideFromEdge;
  final NoraPlayerMenuTransition? playerMenuTransition;
  final Widget child;

  @override
  Route<T> createRoute(BuildContext context) => NoraCupertinoPageRoute<T>(
    settings: this,
    pageTitle: title,
    slideFromEdge: slideFromEdge,
    playerMenuTransition: playerMenuTransition,
    builder: (_) => child,
  );
}

/// 普通页面共用主题转场，并保留 Cupertino 的跟手返回与取消处理。
class NoraCupertinoPageRoute<T> extends PageRoute<T>
    with CupertinoRouteTransitionMixin<T>, _NoraRouteMotion<T> {
  NoraCupertinoPageRoute({
    required this.builder,
    this.pageTitle,
    this.slideFromEdge = false,
    this.playerMenuTransition,
    super.settings,
    this.maintainState = true,
    super.fullscreenDialog = false,
  });

  static const _transitions = NoraPageTransitionsBuilder();

  final WidgetBuilder builder;
  final String? pageTitle;

  /// 采用 Cupertino 的整页侧滑，避免将两个页面的内容混合显示。
  final bool slideFromEdge;

  final NoraPlayerMenuTransition? playerMenuTransition;

  @override
  final bool maintainState;

  @override
  String? get title => pageTitle;

  @override
  Color? get barrierColor => null;

  Duration get _themedTransitionDuration {
    if (_disableMotion) return Duration.zero;
    final context = navigator?.context;
    return context == null
        ? MotionDurations.pageEnter
        : _pageEnterDuration(NoraTokens.of(context).motion.pageTransition);
  }

  @override
  Duration get transitionDuration => _disableMotion
      ? Duration.zero
      : switch (playerMenuTransition) {
          NoraPlayerMenuTransition.parallax => MotionDurations.playerMenuPush,
          NoraPlayerMenuTransition.drive =>
            MotionDurations.playerDriveTransition,
          null => _themedTransitionDuration,
        };

  @override
  Duration get reverseTransitionDuration => playerMenuTransition == null
      ? _pageExitDuration(_themedTransitionDuration)
      : transitionDuration;

  @override
  Widget buildContent(BuildContext context) => builder(context);

  @override
  bool canTransitionFrom(TransitionRoute<dynamic> previousRoute) =>
      (playerMenuTransition == NoraPlayerMenuTransition.parallax &&
          previousRoute.settings.name == NoraPageEntry.playerMenu) ||
      super.canTransitionFrom(previousRoute);

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final menuTransition = playerMenuTransition;
    if (menuTransition != null) {
      if (MediaQuery.disableAnimationsOf(context)) return child;
      // 复用 Cupertino 的边缘返回识别，将页面位移交给本路由的动画。
      return CupertinoRouteTransitionMixin.buildPageTransitions<T>(
        this,
        context,
        kAlwaysCompleteAnimation,
        kAlwaysDismissedAnimation,
        ValueListenableBuilder<bool>(
          valueListenable: navigator!.userGestureInProgressNotifier,
          child: RepaintBoundary(child: child),
          builder: (context, dragging, child) {
            final progress = dragging
                ? animation
                : animation.drive(CurveTween(curve: Curves.easeOutCubic));
            if (menuTransition == NoraPlayerMenuTransition.parallax) {
              return SlideTransition(
                position: progress.drive(
                  Tween<Offset>(begin: const Offset(1.0, 0), end: Offset.zero),
                ),
                child: child,
              );
            }
            return SlideTransition(
              position: progress.drive(
                Tween<Offset>(begin: const Offset(0, 0.08), end: Offset.zero),
              ),
              child: ScaleTransition(
                scale: progress.drive(Tween<double>(begin: 0.95, end: 1.0)),
                child: FadeTransition(opacity: progress, child: child),
              ),
            );
          },
        ),
      );
    }
    if (slideFromEdge && !MediaQuery.disableAnimationsOf(context)) {
      return CupertinoRouteTransitionMixin.buildPageTransitions<T>(
        this,
        context,
        animation,
        kAlwaysDismissedAnimation,
        RepaintBoundary(child: child),
      );
    }
    return _transitions.buildTransitions<T>(
      this,
      context,
      animation,
      secondaryAnimation,
      child,
    );
  }
}

/// 从底部展开的全屏页面，供播放器下拉时露出原页面。
class NoraModalSheetPage<T> extends Page<T> {
  const NoraModalSheetPage({
    super.key,
    super.name,
    super.arguments,
    super.restorationId,
    required this.child,
  });

  final Widget child;

  /// 更新下拉位移，由当前模态路由将它和进退场动画合成为同一位置。
  static void updateDismissOffset(BuildContext context, double logicalPixels) {
    final route = ModalRoute.of(context);
    if (route is _NoraModalSheetRoute &&
        route.isActive &&
        route.animation?.status != AnimationStatus.reverse) {
      route._dismissOffset.value = logicalPixels;
    }
  }

  @override
  Route<T> createRoute(BuildContext context) =>
      _NoraModalSheetRoute<T>(settings: this);
}

class _NoraModalSheetRoute<T> extends PageRoute<T> with _NoraRouteMotion<T> {
  _NoraModalSheetRoute({required NoraModalSheetPage<T> settings})
    : super(settings: settings);

  final _dismissOffset = ValueNotifier(0.0);

  @override
  bool get opaque => false;

  @override
  Color? get barrierColor => null;

  @override
  String? get barrierLabel => null;

  @override
  bool get maintainState => true;

  @override
  Duration get transitionDuration =>
      _disableMotion ? Duration.zero : MotionDurations.playerEnter;

  @override
  Duration get reverseTransitionDuration =>
      _disableMotion ? Duration.zero : MotionDurations.playerExit;

  @override
  void dispose() {
    _dismissOffset.dispose();
    super.dispose();
  }

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) => Semantics(
    scopesRoute: true,
    explicitChildNodes: true,
    child: (settings as NoraModalSheetPage<T>).child,
  );

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final disableMotion = MediaQuery.disableAnimationsOf(context);
    final height = math.max(1.0, MediaQuery.sizeOf(context).height);
    final shadow = NoraTokens.of(context).colors.shadow;
    final progress = disableMotion
        ? 1.0
        : popGestureInProgress
        ? animation.value
        : MotionCurves.routeTransition.transform(animation.value);

    return ValueListenableBuilder<double>(
      valueListenable: _dismissOffset,
      child: RepaintBoundary(child: child),
      builder: (context, dismissOffset, child) {
        final drag = disableMotion ? 0.0 : dismissOffset.clamp(0.0, height);
        // 退场从手指松开的位置走完剩余距离，遮罩随可见面积一起收起。
        final visibleFraction = progress * (1.0 - drag / height);
        final opacity = disableMotion
            ? 0.0
            : MotionTokens.standard.playerScrimAlpha * visibleFraction;

        return Stack(
          fit: StackFit.expand,
          children: [
            if (opacity > 0)
              IgnorePointer(
                child: ColoredBox(color: shadow.withValues(alpha: opacity)),
              ),
            Transform.translate(
              key: const ValueKey('nora-modal-slide'),
              offset: Offset(0.0, height * (1.0 - visibleFraction)),
              child: child,
            ),
          ],
        );
      },
    );
  }
}

/// GoRouter 和 Material 页面共用的转场实现。
class NoraPageTransitionsBuilder extends PageTransitionsBuilder {
  const NoraPageTransitionsBuilder({
    this.pageEnterDuration = MotionDurations.pageEnter,
  });

  final Duration pageEnterDuration;

  static final _timing = CurveTween(curve: MotionCurves.routeTransition);
  static final _pageSlide = Tween<Offset>(
    begin: Offset(MotionTokens.standard.pageSlideFraction, 0.0),
    end: Offset.zero,
  );
  static final _fullscreenSlide = Tween<Offset>(
    begin: const Offset(0.0, 1.0),
    end: Offset.zero,
  );

  @override
  Duration get transitionDuration => _pageEnterDuration(pageEnterDuration);

  @override
  Duration get reverseTransitionDuration =>
      _pageExitDuration(transitionDuration);

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final disableMotion = MediaQuery.disableAnimationsOf(context);
    final followGesture = !disableMotion && route.popGestureInProgress;
    final progress = disableMotion || followGesture
        ? kAlwaysCompleteAnimation
        : animation.drive(_timing);
    final page = RepaintBoundary(child: child);

    if (route.fullscreenDialog) {
      return SlideTransition(
        position: progress.drive(_fullscreenSlide),
        child: page,
      );
    }

    return FadeTransition(
      opacity: progress,
      child: SlideTransition(
        position: progress.drive(_pageSlide),
        textDirection: Directionality.of(context),
        child: CupertinoRouteTransitionMixin.buildPageTransitions<T>(
          route,
          context,
          followGesture ? animation : kAlwaysCompleteAnimation,
          kAlwaysDismissedAnimation,
          page,
        ),
      ),
    );
  }
}
