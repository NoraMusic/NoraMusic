import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:noramusic/designsystem/animations/nora_page_routes.dart';
import 'package:noramusic/designsystem/glass/nora_liquid_glass.dart';
import 'package:noramusic/theme/tokens/component_tokens.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

enum PlayerOptionsPane {
  comments(0.72),
  cast(0.31),
  download(null),
  playlist(null);

  const PlayerOptionsPane(this.heightFactor);
  final double? heightFactor;
}

/// 播放选项使用路由动画的实际位置联动面板、遮罩和底页。
class PlayerOptionsSheetRoute extends PopupRoute<void> {
  PlayerOptionsSheetRoute({
    required this.child,
    required this.barrierColor,
    required this.barrierLabel,
    required this.reduceMotion,
    required this.themes,
    this.onStageProgress,
  }) : super(settings: const RouteSettings(name: NoraPageEntry.playerMenu));

  final Widget child;
  final bool reduceMotion;
  final CapturedThemes themes;
  final void Function(double depth, double parallax)? onStageProgress;
  final _paneContent = ValueNotifier<Widget?>(null);
  late final AnimationController _paneProgress;
  late PlayerOptionsPane _targetPane;
  LocalHistoryEntry? _paneHistory;
  bool _dismissing = false;

  Duration get _pageDuration =>
      reduceMotion ? Duration.zero : MotionDurations.playerOptionsTransition;

  late final _stageChanges = Listenable.merge([
    animation,
    _paneProgress,
    secondaryAnimation,
    navigator!.userGestureInProgressNotifier,
  ]);
  double get _parallaxProgress {
    final progress = secondaryAnimation!.value;
    return reduceMotion
        ? 0.0
        : popGestureInProgress
        ? progress
        : Curves.easeOutCubic.transform(progress);
  }

  void _reportStageProgress() => onStageProgress?.call(
    animation!.value * (1.0 - _paneProgress.value),
    _parallaxProgress,
  );

  @override
  bool canTransitionTo(TransitionRoute<dynamic> nextRoute) =>
      nextRoute is NoraCupertinoPageRoute &&
      nextRoute.playerMenuTransition == NoraPlayerMenuTransition.parallax;

  @override
  final Color barrierColor;

  @override
  final String barrierLabel;

  @override
  bool get barrierDismissible => true;

  @override
  Duration get transitionDuration =>
      reduceMotion ? Duration.zero : MotionDurations.playerOptionsEnter;

  @override
  Duration get reverseTransitionDuration =>
      reduceMotion ? Duration.zero : MotionDurations.modalExit;

  @override
  void install() {
    super.install();
    _paneProgress = AnimationController(
      vsync: navigator!,
      duration: _pageDuration,
    );
    if (onStageProgress != null) {
      _stageChanges.addListener(_reportStageProgress);
    }
  }

  bool showPane(PlayerOptionsPane pane, Widget child) {
    if (!isCurrent ||
        _dismissing ||
        _paneHistory != null ||
        !_paneProgress.isDismissed) {
      return false;
    }
    final entry = LocalHistoryEntry(
      onRemove: () {
        _paneHistory = null;
        if (_dismissing) return;
        _paneContent.value = null;
        _paneProgress.animateBack(0.0, curve: Curves.easeOutCubic);
      },
    );
    _paneHistory = entry;
    addLocalHistoryEntry(entry);
    _targetPane = pane;
    _paneContent.value = child;
    _paneProgress.animateTo(1.0, curve: Curves.easeOutCubic);
    return true;
  }

  @override
  bool didPop(void result) {
    if (!willHandlePopInternally) _paneProgress.stop();
    return super.didPop(result);
  }

  @override
  void dispose() {
    if (onStageProgress != null) {
      _stageChanges.removeListener(_reportStageProgress);
    }
    _paneProgress.dispose();
    _paneContent.dispose();
    super.dispose();
  }

  @override
  Widget buildModalBarrier() => AnimatedModalBarrier(
    color: animation!.drive(
      ColorTween(begin: barrierColor.withValues(alpha: 0), end: barrierColor),
    ),
    dismissible: barrierDismissible,
    semanticsLabel: barrierLabel,
    barrierSemanticsDismissible: semanticsDismissible,
    onDismiss: dismiss,
  );

  SpringSimulation _springFrom(double progress) => SpringSimulation(
    MotionSpring.sheet,
    progress,
    1.0,
    0.0,
    tolerance: const Tolerance(distance: 0.0015, velocity: 0.04),
    snapToEnd: true,
  );

  @override
  Simulation? createSimulation({required bool forward}) =>
      forward && !reduceMotion ? _springFrom(0.0) : null;

  double _dragBy(double delta, double height) {
    if (!isCurrent || popGestureInProgress || height <= 0) return 0.0;
    final progress = animation!.value;
    controller!.value = (progress - delta / height).clamp(0.0, 1.0);
    // 上推回到完全展开后，把同一次手势余下的位移交还列表。
    return math.min(0.0, delta + (1.0 - progress) * height);
  }

  void _finishDrag(double downVelocity) {
    if (!isCurrent || popGestureInProgress) return;
    if (animation!.value <= 0.75 || downVelocity >= 700.0) {
      dismiss();
    } else {
      _restore();
    }
  }

  void dismiss() {
    if (!isCurrent || _dismissing) return;
    _dismissing = true;
    _paneHistory?.remove();
    navigator!.pop();
  }

  void _restore() {
    if (!isCurrent || popGestureInProgress || animation!.isCompleted) return;
    if (reduceMotion) {
      controller!.value = 1.0;
    } else {
      controller!.animateWith(_springFrom(animation!.value));
    }
  }

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) => themes.wrap(
    Align(
      alignment: Alignment.bottomCenter,
      child: SlideTransition(
        position: animation.drive(
          Tween<Offset>(begin: const Offset(0, 1), end: Offset.zero),
        ),
        child: _PlayerOptionsSheet(route: this, child: child),
      ),
    ),
  );

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => AnimatedBuilder(
    animation: Listenable.merge([
      secondaryAnimation,
      navigator!.userGestureInProgressNotifier,
    ]),
    child: child,
    builder: (context, child) {
      final progress = _parallaxProgress;
      return Stack(
        fit: StackFit.expand,
        children: [
          FractionalTranslation(
            translation: Offset(NoraPageEntry.playerMenuParallax * progress, 0),
            child: child,
          ),
          IgnorePointer(
            child: ColoredBox(
              color: barrierColor.withValues(alpha: barrierColor.a * progress),
            ),
          ),
        ],
      );
    },
  );
}

class _PlayerOptionsSheet extends StatefulWidget {
  const _PlayerOptionsSheet({required this.route, required this.child});

  final PlayerOptionsSheetRoute route;
  final Widget child;

  @override
  State<_PlayerOptionsSheet> createState() => _PlayerOptionsSheetState();
}

class _PlayerOptionsSheetState extends State<_PlayerOptionsSheet> {
  static const _borderRadius = BorderRadius.vertical(top: Radius.circular(28));
  static final _blur = ui.ImageFilter.blur(sigmaX: 24, sigmaY: 24);
  static const _paneHandleTop = 10.0;
  static const _paneHandleHeight = 4.5;
  static const _paneHandleGap = 12.0;
  static const _optionsPageKey = ValueKey('play-options');

  late final _scrollController = _PlayerOptionsScrollController(
    route: widget.route,
    sheetHeight: () => context.size!.height,
  );

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  static Widget _slidePage(Widget child, Animation<double> animation) {
    final offset = child.key == _optionsPageKey ? -0.18 : 0.18;
    return SlideTransition(
      position: animation.drive(
        Tween<Offset>(begin: Offset(offset, 0), end: Offset.zero),
      ),
      child: FadeTransition(opacity: animation, child: child),
    );
  }

  static Widget _layoutPages(Widget? current, List<Widget> outgoing) {
    Widget layer(Widget page, {required bool active}) {
      // 退场页保留自己的布局，面板高度只跟随当前页。
      final inset = active ? null : 0.0;
      return Positioned(
        key: page.key,
        top: inset,
        left: inset,
        right: inset,
        child: IgnorePointer(
          ignoring: !active,
          child: ExcludeSemantics(
            excluding: !active,
            child: ExcludeFocus(excluding: !active, child: page),
          ),
        ),
      );
    }

    return Stack(
      clipBehavior: Clip.none,
      fit: StackFit.passthrough,
      children: [
        for (final page in outgoing) layer(page, active: false),
        if (current != null) layer(current, active: true),
      ],
    );
  }

  Widget _buildPane(
    PlayerOptionsPane pane,
    Widget content,
    NoraThemeTokens tokens, {
    required BoxConstraints constraints,
    required double bottomInset,
  }) {
    final isComments = pane == PlayerOptionsPane.comments;
    final isDownload = pane == PlayerOptionsPane.download;
    final isPlaylist = pane == PlayerOptionsPane.playlist;
    final body = isComments
        ? content
        : SingleChildScrollView(
            primary: false,
            child: isDownload
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Semantics(
                        header: true,
                        namesRoute: true,
                        child: Text(
                          '选择下载音质',
                          style: tokens.typo.heading.copyWith(
                            color: tokens.colors.textPrimary,
                          ),
                        ),
                      ),
                      SizedBox(height: tokens.space.sm),
                      content,
                    ],
                  )
                : content,
          );
    return ConstrainedBox(
      key: ValueKey(pane),
      constraints: constraints,
      child: RepaintBoundary(
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            tokens.space.pageH,
            _paneHandleTop +
                (isComments
                    ? NoraSheetTokens.standard.handleHeight
                    : _paneHandleHeight) +
                (isDownload || isPlaylist ? 14 : _paneHandleGap),
            tokens.space.pageH,
            bottomInset > 0 ? bottomInset + 12.0 : 20.0,
          ),
          child: NoraGlassBackdropScope(enabled: false, child: body),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final route = widget.route;
    final tokens = NoraTokens.of(context);
    final sheet = tokens.components.sheet;
    final glass = tokens.glass;
    final isDark = tokens.brightness == Brightness.dark;
    final effectsEnabled = NoraGlassEffectsScope.enabledOf(context);
    final baseAlpha = effectsEnabled
        ? (isDark ? glass.lightOpacityDark : glass.lightOpacityLight)
        : 1.0;
    final media = MediaQuery.of(context);
    final view = View.of(context);
    final topInset = math.max(
      media.viewPadding.top,
      view.viewPadding.top / view.devicePixelRatio,
    );
    final bottomInset = math.max(
      media.viewPadding.bottom,
      view.viewPadding.bottom / view.devicePixelRatio,
    );
    final maxHeight = math.max(
      0.0,
      media.size.height - topInset - tokens.space.lg,
    );
    final optionsHeight = math.min(media.size.height * 0.92, maxHeight);
    BoxConstraints paneConstraints(PlayerOptionsPane pane) {
      final factor = pane.heightFactor;
      return factor == null
          ? BoxConstraints(maxHeight: maxHeight)
          : BoxConstraints.tightFor(
              height: math.min(media.size.height * factor, maxHeight),
            );
    }

    final handle = Align(
      alignment: Alignment.topCenter,
      child: Semantics(
        label: route.barrierLabel,
        button: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: route.dismiss,
          onVerticalDragUpdate: (details) =>
              route._dragBy(details.delta.dy, context.size!.height),
          onVerticalDragEnd: (details) =>
              route._finishDrag(details.primaryVelocity ?? 0.0),
          onVerticalDragCancel: route._restore,
          child: SizedBox(
            height: kMinInteractiveDimension,
            width: double.infinity,
            child: AnimatedBuilder(
              animation: route._paneProgress,
              builder: (context, _) {
                final progress = route._paneProgress.value;
                final commentsHandle =
                    progress > 0 &&
                    route._targetPane == PlayerOptionsPane.comments;
                final tint = Color.lerp(
                  tokens.colors.textSecondary.withValues(alpha: 0.42),
                  (isDark
                          ? tokens.colors.textOnAccent
                          : tokens.colors.textSecondary)
                      .withValues(alpha: 0.28),
                  progress,
                );
                return Padding(
                  padding: EdgeInsets.only(
                    top: ui.lerpDouble(
                      sheet.handleGap,
                      _paneHandleTop,
                      progress,
                    )!,
                  ),
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: tint,
                        borderRadius: tokens.shape.rPill,
                      ),
                      child: SizedBox(
                        width: ui.lerpDouble(
                          sheet.handleWidth,
                          commentsHandle
                              ? NoraSheetTokens.standard.handleWidth
                              : 38,
                          progress,
                        ),
                        height: ui.lerpDouble(
                          sheet.handleHeight,
                          commentsHandle
                              ? NoraSheetTokens.standard.handleHeight
                              : _paneHandleHeight,
                          progress,
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
    final options = SizedBox(
      key: _optionsPageKey,
      height: optionsHeight,
      child: RepaintBoundary(
        child: Padding(
          padding: const EdgeInsets.only(top: kMinInteractiveDimension),
          child: SingleChildScrollView(
            key: const PageStorageKey('player-options-scroll'),
            controller: _scrollController,
            physics: const ClampingScrollPhysics(
              parent: AlwaysScrollableScrollPhysics(),
            ),
            padding: EdgeInsets.fromLTRB(
              tokens.space.pageH,
              0,
              tokens.space.pageH,
              math.max(tokens.space.xl, bottomInset + tokens.space.md),
            ),
            child: widget.child,
          ),
        ),
      ),
    );
    final pages = ValueListenableBuilder<Widget?>(
      valueListenable: route._paneContent,
      builder: (context, content, _) => AnimatedSwitcher(
        duration: route._pageDuration,
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeOutCubic.flipped,
        transitionBuilder: _slidePage,
        layoutBuilder: _layoutPages,
        child: content == null
            ? options
            : _buildPane(
                route._targetPane,
                content,
                tokens,
                constraints: paneConstraints(route._targetPane),
                bottomInset: bottomInset,
              ),
      ),
    );
    final body = Material(
      type: MaterialType.transparency,
      child: SafeArea(
        top: false,
        bottom: false,
        child: Stack(
          children: [
            Positioned.fill(child: handle),
            if (route.reduceMotion)
              pages
            else
              AnimatedSize(
                duration: route._pageDuration,
                curve: Curves.easeOutCubic,
                alignment: Alignment.topCenter,
                clipBehavior: Clip.none,
                child: pages,
              ),
          ],
        ),
      ),
    );

    return Semantics(
      scopesRoute: true,
      explicitChildNodes: true,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          minWidth: double.infinity,
          maxHeight: maxHeight,
        ),
        child: ClipRRect(
          borderRadius: _borderRadius,
          child: BackdropFilter(
            enabled: effectsEnabled,
            filter: _blur,
            child: AnimatedBuilder(
              animation: route._paneProgress,
              child: RepaintBoundary(
                child: ScrollConfiguration(
                  behavior: ScrollConfiguration.of(context)
                      .copyWith(overscroll: false),
                  child: body,
                ),
              ),
              builder: (context, child) {
                final commentsProgress =
                    route._paneProgress.value > 0 &&
                        route._targetPane == PlayerOptionsPane.comments
                    ? route._paneProgress.value
                    : 0.0;
                final resolvedAlpha = ui.lerpDouble(
                  baseAlpha,
                  math.max(baseAlpha, isDark ? 0.92 : 0.94),
                  commentsProgress,
                )!;
                return DecoratedBox(
                  decoration: BoxDecoration(
                    color: tokens.colors.canvasElevated.withValues(
                      alpha: resolvedAlpha,
                    ),
                    borderRadius: _borderRadius,
                    border: Border.all(
                      color: tokens.colors.hairlineStrong,
                      width: glass.borderWidth,
                    ),
                  ),
                  child: child,
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _PlayerOptionsScrollController extends ScrollController {
  _PlayerOptionsScrollController({
    required this.route,
    required this.sheetHeight,
  });

  final PlayerOptionsSheetRoute route;
  final double Function() sheetHeight;

  @override
  ScrollPosition createScrollPosition(
    ScrollPhysics physics,
    ScrollContext context,
    ScrollPosition? oldPosition,
  ) => _PlayerOptionsScrollPosition(
    physics: physics,
    context: context,
    oldPosition: oldPosition,
    route: route,
    sheetHeight: sheetHeight,
  );
}

class _PlayerOptionsScrollPosition extends ScrollPositionWithSingleContext {
  _PlayerOptionsScrollPosition({
    required super.physics,
    required super.context,
    super.oldPosition,
    required this.route,
    required this.sheetHeight,
  });

  final PlayerOptionsSheetRoute route;
  final double Function() sheetHeight;
  bool _draggingSheet = false;

  @override
  void applyUserOffset(double delta) {
    if (!_draggingSheet && delta > 0) {
      final toTop = math.max(0.0, pixels - minScrollExtent);
      if (delta > toTop) {
        if (toTop > 0) super.applyUserOffset(toTop);
        delta -= toTop;
        _draggingSheet = true;
      }
    }
    if (_draggingSheet) {
      delta = route._dragBy(delta, sheetHeight());
      _draggingSheet = !route.animation!.isCompleted;
    }
    if (delta != 0) super.applyUserOffset(delta);
  }

  @override
  void goBallistic(double velocity) {
    if (!_draggingSheet) {
      super.goBallistic(velocity);
      return;
    }
    _draggingSheet = false;
    super.goBallistic(0.0);
    route._finishDrag(-velocity);
  }
}
