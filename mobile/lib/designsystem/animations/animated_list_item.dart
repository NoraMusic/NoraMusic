import 'package:flutter/material.dart';
import 'package:noramusic/designsystem/animations/nora_animations.dart';

/// 列表项动画包装器
///
/// 特性：
/// - 依次渐入（stagger）
/// - 透明度 0→1
/// - 位移 translateY: 20→0
/// - 可选延迟
class AnimatedListItem extends StatefulWidget {
  const AnimatedListItem({
    super.key,
    required this.index,
    required this.child,
    this.staggerDelay = const Duration(milliseconds: 50),
    this.initialDelay = Duration.zero,
    this.slideDistance = 20.0,
    this.curve = NoraCurves.smooth,
  });

  final int index;
  final Widget child;
  final Duration staggerDelay;
  final Duration initialDelay;
  final double slideDistance;
  final Curve curve;

  @override
  State<AnimatedListItem> createState() => _AnimatedListItemState();
}

class _AnimatedListItemState extends State<AnimatedListItem>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _opacityAnimation;
  late final Animation<Offset> _slideAnimation;

  @override
  void initState() {
    super.initState();

    _controller = AnimationController(
      vsync: this,
      duration: NoraDurations.normal,
    );

    final curvedAnimation = CurvedAnimation(
      parent: _controller,
      curve: widget.curve,
    );

    _opacityAnimation = Tween<double>(
      begin: 0.0,
      end: 1.0,
    ).animate(curvedAnimation);

    _slideAnimation = Tween<Offset>(
      begin: Offset(0, widget.slideDistance),
      end: Offset.zero,
    ).animate(curvedAnimation);

    // 计算延迟时间并启动动画
    final delay = widget.initialDelay + (widget.staggerDelay * widget.index);
    Future.delayed(delay, () {
      if (mounted) {
        _controller.forward();
      }
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        return Opacity(
          opacity: _opacityAnimation.value,
          child: Transform.translate(
            offset: _slideAnimation.value,
            child: child,
          ),
        );
      },
      child: widget.child,
    );
  }
}

/// 简化版列表项动画（无延迟）
class FadeInListItem extends StatefulWidget {
  const FadeInListItem({
    super.key,
    required this.child,
    this.duration = NoraDurations.normal,
  });

  final Widget child;
  final Duration duration;

  @override
  State<FadeInListItem> createState() => _FadeInListItemState();
}

class _FadeInListItemState extends State<FadeInListItem>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: widget.duration,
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
    return FadeTransition(
      opacity: _controller,
      child: widget.child,
    );
  }
}

/// 网格项动画（支持2D stagger）
class AnimatedGridItem extends StatefulWidget {
  const AnimatedGridItem({
    super.key,
    required this.index,
    required this.child,
    this.columnCount = 2,
    this.staggerDelay = const Duration(milliseconds: 50),
    this.initialDelay = Duration.zero,
  });

  final int index;
  final Widget child;
  final int columnCount;
  final Duration staggerDelay;
  final Duration initialDelay;

  @override
  State<AnimatedGridItem> createState() => _AnimatedGridItemState();
}

class _AnimatedGridItemState extends State<AnimatedGridItem>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _scaleAnimation;
  late final Animation<double> _opacityAnimation;

  @override
  void initState() {
    super.initState();

    _controller = AnimationController(
      vsync: this,
      duration: NoraDurations.normal,
    );

    final curvedAnimation = CurvedAnimation(
      parent: _controller,
      curve: NoraCurves.emphasize,
    );

    _scaleAnimation = Tween<double>(
      begin: 0.8,
      end: 1.0,
    ).animate(curvedAnimation);

    _opacityAnimation = Tween<double>(
      begin: 0.0,
      end: 1.0,
    ).animate(curvedAnimation);

    // 计算2D延迟（行+列）
    final row = widget.index ~/ widget.columnCount;
    final col = widget.index % widget.columnCount;
    final delay = widget.initialDelay +
                  (widget.staggerDelay * (row + col));

    Future.delayed(delay, () {
      if (mounted) {
        _controller.forward();
      }
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        return Opacity(
          // easeOutBack 会产生轻微回弹，透明度必须保持在 Flutter 的合法范围内。
          opacity: _opacityAnimation.value.clamp(0.0, 1.0),
          child: Transform.scale(
            scale: _scaleAnimation.value,
            child: child,
          ),
        );
      },
      child: widget.child,
    );
  }
}
