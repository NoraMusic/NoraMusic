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
  /// 创建渐入列表项。
  const AnimatedListItem({
    super.key,
    required this.index,
    required this.child,
    this.staggerDelay = const Duration(milliseconds: 50),
    this.initialDelay = Duration.zero,
    this.slideDistance = 20.0,
    this.curve = NoraCurves.smooth,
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

  /// 创建淡入上移动画状态。
  @override
  State<AnimatedListItem> createState() => _AnimatedListItemState();
}

/// 按索引计算延迟，播放透明度与位移组合的入场动画。
class _AnimatedListItemState extends State<AnimatedListItem>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _opacityAnimation;
  late final Animation<Offset> _slideAnimation;

  /// 初始化补间并按交错延迟启动入场动画。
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

  /// 释放动画控制器。
  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// 将透明度与位移动画叠加到内容上。
  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        if (_controller.isCompleted) {
          return child!;
        }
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
  /// 创建淡入列表项。
  const FadeInListItem({
    super.key,
    required this.child,
    this.duration = NoraDurations.normal,
  });

  /// 列表项内容。
  final Widget child;
  /// 淡入时长。
  final Duration duration;

  /// 创建淡入动画状态。
  @override
  State<FadeInListItem> createState() => _FadeInListItemState();
}

/// 挂载后立即播放一次淡入。
class _FadeInListItemState extends State<FadeInListItem>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  /// 初始化控制器并立即启动淡入。
  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: widget.duration,
    );
    _controller.forward();
  }

  /// 释放动画控制器。
  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// 以淡入过渡渲染内容。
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
  /// 创建网格项动画。
  const AnimatedGridItem({
    super.key,
    required this.index,
    required this.child,
    this.columnCount = 2,
    this.staggerDelay = const Duration(milliseconds: 50),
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

  /// 创建缩放淡入动画状态。
  @override
  State<AnimatedGridItem> createState() => _AnimatedGridItemState();
}

/// 按行 + 列计算 2D 延迟，播放缩放与淡入组合动画。
class _AnimatedGridItemState extends State<AnimatedGridItem>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _scaleAnimation;
  late final Animation<double> _opacityAnimation;

  /// 初始化补间并按 2D 交错延迟启动动画。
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

  /// 释放动画控制器。
  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// 将缩放与淡入动画叠加到内容上，透明度裁剪到合法范围。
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
