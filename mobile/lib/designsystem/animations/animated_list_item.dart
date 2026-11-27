import 'package:flutter/material.dart';
import 'package:noramusic/designsystem/animations/nora_animations.dart';

/// 列表项动画包装器（无 Opacity SaveLayer，兼容 LiquidGlassBatch）。
///
/// 特性：
/// - 克制的位移微落位（translateY: 6 -> 0）
/// - 上限封顶的 Interval 交错，不产生空白等待与玻璃 UV 闪烁
class AnimatedListItem extends StatefulWidget {
  /// 创建入场列表项。
  const AnimatedListItem({
    super.key,
    required this.index,
    required this.child,
    this.staggerDelay = const Duration(milliseconds: 20),
    this.initialDelay = Duration.zero,
    this.slideDistance = 6.0,
    this.curve = NoraCurves.fastIn,
  });

  /// 列表中的位置，用于计算交错延迟。
  final int index;
  /// 列表项内容。
  final Widget child;
  /// 相邻项之间的交错延迟。
  final Duration staggerDelay;
  /// 整体起始延迟。
  final Duration initialDelay;
  /// 入场位移距离（逻辑像素）。
  final double slideDistance;
  /// 动画曲线。
  final Curve curve;

  /// 创建上移动画状态。
  @override
  State<AnimatedListItem> createState() => _AnimatedListItemState();
}

/// 按封顶索引计算交错区间，仅通过合成层位移完成入场，不使用 Opacity SaveLayer。
class _AnimatedListItemState extends State<AnimatedListItem>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<Offset> _slideAnimation;

  @override
  void initState() {
    super.initState();

    final clampedIndex = widget.index.clamp(0, 5);
    final delayMs =
        widget.initialDelay.inMilliseconds +
        (widget.staggerDelay.inMilliseconds * clampedIndex);
    const moveMs = 190;
    final totalMs = (delayMs + moveMs).clamp(moveMs, 600);
    final startFrac = (delayMs / totalMs).clamp(0.0, 0.7);

    _controller = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: totalMs),
    );

    final curvedAnimation = CurvedAnimation(
      parent: _controller,
      curve: Interval(startFrac, 1.0, curve: widget.curve),
    );

    _slideAnimation = Tween<Offset>(
      begin: Offset(0, widget.slideDistance),
      end: Offset.zero,
    ).animate(curvedAnimation);

    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) {
      return widget.child;
    }
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        return Transform.translate(
          offset: _slideAnimation.value,
          child: child,
        );
      },
      child: widget.child,
    );
  }
}

/// 简化版列表项入场动画（无 Opacity SaveLayer，无空白闪现）。
class FadeInListItem extends StatefulWidget {
  /// 创建入场列表项。
  const FadeInListItem({
    super.key,
    required this.child,
    this.duration = NoraDurations.fast,
  });

  /// 列表项内容。
  final Widget child;
  /// 入场时长。
  final Duration duration;

  @override
  State<FadeInListItem> createState() => _FadeInListItemState();
}

class _FadeInListItemState extends State<FadeInListItem>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<Offset> _slideAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: widget.duration,
    );
    _slideAnimation = Tween<Offset>(
      begin: const Offset(0, 4.0),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(parent: _controller, curve: NoraCurves.fastIn),
    );
    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) {
      return widget.child;
    }
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) => Transform.translate(
        offset: _slideAnimation.value,
        child: child,
      ),
      child: widget.child,
    );
  }
}

/// 网格项动画（支持 2D 封顶交错，无 Opacity SaveLayer 与回弹过冲）。
class AnimatedGridItem extends StatefulWidget {
  /// 创建网格项动画。
  const AnimatedGridItem({
    super.key,
    required this.index,
    required this.child,
    this.columnCount = 2,
    this.staggerDelay = const Duration(milliseconds: 20),
    this.initialDelay = Duration.zero,
  });

  /// 网格中的序号。
  final int index;
  /// 网格项内容。
  final Widget child;
  /// 每行列数，用于计算 2D 交错。
  final int columnCount;
  /// 相邻格之间的交错延迟。
  final Duration staggerDelay;
  /// 整体起始延迟。
  final Duration initialDelay;

  @override
  State<AnimatedGridItem> createState() => _AnimatedGridItemState();
}

class _AnimatedGridItemState extends State<AnimatedGridItem>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _scaleAnimation;

  @override
  void initState() {
    super.initState();

    final row = widget.index ~/ widget.columnCount;
    final col = widget.index % widget.columnCount;
    final step = (row + col).clamp(0, 5);
    final delayMs =
        widget.initialDelay.inMilliseconds +
        (widget.staggerDelay.inMilliseconds * step);
    const moveMs = 190;
    final totalMs = (delayMs + moveMs).clamp(moveMs, 600);
    final startFrac = (delayMs / totalMs).clamp(0.0, 0.7);

    _controller = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: totalMs),
    );

    _scaleAnimation = Tween<double>(
      begin: 0.97,
      end: 1.0,
    ).animate(
      CurvedAnimation(
        parent: _controller,
        curve: Interval(startFrac, 1.0, curve: NoraCurves.fastIn),
      ),
    );

    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) {
      return widget.child;
    }
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        return Transform.scale(
          scale: _scaleAnimation.value,
          child: child,
        );
      },
      child: widget.child,
    );
  }
}
