import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// 为同一应用或独立子树中的加载区共享扫光时钟。
class NoraShimmerScope extends StatefulWidget {
  const NoraShimmerScope({super.key, required this.child});

  final Widget child;

  @override
  State<NoraShimmerScope> createState() => _NoraShimmerScopeState();
}

class _NoraShimmerScopeState extends State<NoraShimmerScope>
    with SingleTickerProviderStateMixin {
  AnimationController? _controller;
  int _activeRegions = 0;

  Animation<double> _activate() {
    final controller = _controller ??= AnimationController(
      duration: MotionDurations.shimmerSweep,
      vsync: this,
    );
    if (_activeRegions++ == 0) controller.repeat();
    return controller.view;
  }

  void _deactivate() {
    if (--_activeRegions == 0) _controller!.stop();
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      _ShimmerClock(state: this, child: widget.child);
}

class _ShimmerClock extends InheritedWidget {
  const _ShimmerClock({required this.state, required super.child});

  final _NoraShimmerScopeState state;

  static _NoraShimmerScopeState? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_ShimmerClock>()?.state;

  @override
  bool updateShouldNotify(_ShimmerClock oldWidget) => state != oldWidget.state;
}

/// 一个加载区共用一层扫光和一个无障碍标签。嵌套加载区复用外层遮罩。
class NoraSkeletonGroup extends StatelessWidget {
  const NoraSkeletonGroup({super.key, required this.child, this.label = '加载中'});

  final Widget child;

  /// 图片等已有外部语义的占位可传 null。
  final String? label;

  @override
  Widget build(BuildContext context) {
    if (_SkeletonRegion.maybeOf(context) != null) return child;
    if (_ShimmerClock.maybeOf(context) == null) {
      return NoraShimmerScope(child: Builder(builder: _buildRegion));
    }
    return _buildRegion(context);
  }

  Widget _buildRegion(BuildContext context) {
    final tokens = NoraThemeTokens.of(context);
    final dark = tokens.brightness == Brightness.dark;
    final colors = tokens.colors;
    final base = Color.lerp(
      colors.surfaceSunken,
      colors.surfaceVariant,
      dark ? 0.48 : 0.36,
    )!;
    final highlight = Color.lerp(
      base,
      dark ? colors.surfaceVariant : colors.surface,
      dark ? 0.34 : 0.54,
    )!;
    final region = ExcludeSemantics(
      child: _SkeletonRegion(
        base: base,
        child: _ShimmerMask(base: base, highlight: highlight, child: child),
      ),
    );
    return label == null
        ? region
        : Semantics(label: label, container: true, child: region);
  }
}

class _SkeletonRegion extends InheritedWidget {
  const _SkeletonRegion({required this.base, required super.child});

  final Color base;

  static _SkeletonRegion? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_SkeletonRegion>();

  @override
  bool updateShouldNotify(_SkeletonRegion oldWidget) => base != oldWidget.base;
}

class _ShimmerMask extends StatefulWidget {
  const _ShimmerMask({
    required this.base,
    required this.highlight,
    required this.child,
  });

  final Color base;
  final Color highlight;
  final Widget child;

  @override
  State<_ShimmerMask> createState() => _ShimmerMaskState();
}

class _ShimmerMaskState extends State<_ShimmerMask> {
  static const _angle = math.pi / 12;

  _NoraShimmerScopeState? _clock;
  Animation<double>? _progress;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final clock = _ShimmerClock.maybeOf(context);
    final viewport = MediaQuery.maybeSizeOf(context);
    final enabled =
        viewport != null &&
        !viewport.isEmpty &&
        TickerMode.valuesOf(context).enabled &&
        !MediaQuery.disableAnimationsOf(context);
    final nextClock = enabled ? clock : null;
    if (nextClock == _clock) return;
    _clock?._deactivate();
    _clock = nextClock;
    _progress = nextClock?._activate();
  }

  @override
  void dispose() {
    _clock?._deactivate();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final progress = _progress;
    if (progress == null) return widget.child;
    final viewport = MediaQuery.sizeOf(context);
    final band = viewport.shortestSide * 0.55;
    final overscan = band + viewport.height * math.tan(_angle) / 2;
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: progress,
        child: widget.child,
        builder: (context, child) => ShaderMask(
          blendMode: BlendMode.srcIn,
          shaderCallback: (bounds) {
            // 所有区域都用同一视口坐标，光带扫过相邻模块时不会断开。
            final box = context.findRenderObject()! as RenderBox;
            final origin = box.localToGlobal(Offset.zero);
            final phase = MotionCurves.shimmerSweep.transform(progress.value);
            final x = (viewport.width + 2 * overscan) * phase - overscan;
            final center =
                Offset(x, viewport.height / 2) -
                (origin.isFinite ? origin : bounds.topLeft);
            return LinearGradient(
              colors: [widget.base, widget.highlight, widget.base],
              transform: const GradientRotation(_angle),
            ).createShader(
              Rect.fromCenter(center: center, width: band, height: band),
            );
          },
          child: child,
        ),
      ),
    );
  }
}

/// 矩形或圆形占位。放进 [NoraSkeletonGroup] 可合并绘制与朗读。
class NoraSkeletonBox extends StatelessWidget {
  const NoraSkeletonBox({
    super.key,
    this.width,
    this.height,
    this.borderRadius,
    this.isCircle = false,
  });

  final double? width;
  final double? height;
  final BorderRadius? borderRadius;
  final bool isCircle;

  @override
  Widget build(BuildContext context) {
    final region = _SkeletonRegion.maybeOf(context);
    final tokens = NoraThemeTokens.of(context);
    Widget shape(Color fill) => SizedBox(
      width:
          width ??
          (isCircle
              ? height ?? tokens.heights.iconLg
              : tokens.heights.rowCompact),
      height:
          height ??
          (isCircle ? width ?? tokens.heights.iconLg : tokens.space.lg),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: fill,
          shape: isCircle ? BoxShape.circle : BoxShape.rectangle,
          borderRadius: isCircle ? null : borderRadius ?? tokens.shape.rSm,
        ),
      ),
    );
    return region != null
        ? shape(region.base)
        : NoraSkeletonGroup(
            child: Builder(
              builder: (context) =>
                  shape(_SkeletonRegion.maybeOf(context)!.base),
            ),
          );
  }
}

/// 文本占位。每个宽度比例对应一行，并按字体缩放调整行高。
class NoraSkeletonLine extends StatelessWidget {
  const NoraSkeletonLine({
    super.key,
    this.widthFactors = const [0.72],
    this.style,
    this.alignment = AlignmentDirectional.centerStart,
  });

  final List<double> widthFactors;
  final TextStyle? style;
  final AlignmentGeometry alignment;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraThemeTokens.of(context);
    final textStyle = style ?? tokens.typo.body;
    final fontSize = textStyle.fontSize ?? tokens.space.lg;
    final lineHeight =
        MediaQuery.textScalerOf(context).scale(fontSize) *
        (textStyle.height ?? 1.2);
    return NoraSkeletonGroup(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.hasBoundedWidth
              ? constraints.maxWidth
              : tokens.heights.rowComfortable * 2;
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final factor in widthFactors)
                Align(
                  alignment: alignment,
                  child: Padding(
                    padding: EdgeInsets.symmetric(vertical: lineHeight * 0.2),
                    child: NoraSkeletonBox(
                      width: width * factor.clamp(0.0, 1.0),
                      height: lineHeight * 0.6,
                      borderRadius: tokens.shape.rPill,
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

/// 从首次加载的占位切换到实际内容时淡入。已就绪的首次构建直接显示。
class NoraSkeletonTransition extends StatefulWidget {
  const NoraSkeletonTransition({
    super.key,
    required this.loading,
    required this.skeleton,
    required this.child,
  }) : _sliver = false;

  const NoraSkeletonTransition.sliver({
    super.key,
    required this.loading,
    required this.skeleton,
    required this.child,
  }) : _sliver = true;

  final bool loading;
  final Widget skeleton;
  final Widget child;
  final bool _sliver;

  @override
  State<NoraSkeletonTransition> createState() => _NoraSkeletonTransitionState();
}

class _NoraSkeletonTransitionState extends State<NoraSkeletonTransition>
    with SingleTickerProviderStateMixin {
  AnimationController? _controller;
  Animation<double>? _opacity;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context) &&
        _controller?.isAnimating == true) {
      _controller!.value = 1;
    }
  }

  @override
  void didUpdateWidget(NoraSkeletonTransition oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.loading) {
      _controller?.stop();
    } else if (oldWidget.loading) {
      if (MediaQuery.disableAnimationsOf(context)) {
        _controller?.value = 1;
        return;
      }
      final controller = _controller ??= AnimationController(
        duration: MotionDurations.contentFade,
        vsync: this,
      );
      _opacity ??= controller.drive(
        CurveTween(curve: MotionCurves.contentFade),
      );
      controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.loading) return widget.skeleton;
    final opacity = _opacity;
    if (opacity == null) return widget.child;
    return widget._sliver
        ? SliverFadeTransition(
            opacity: opacity,
            alwaysIncludeSemantics: true,
            sliver: widget.child,
          )
        : FadeTransition(
            opacity: opacity,
            alwaysIncludeSemantics: true,
            child: widget.child,
          );
  }
}
