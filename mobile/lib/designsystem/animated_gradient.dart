import 'package:flutter/material.dart';

/// 动态渐变背景组件
///
/// 提供缓慢流动的渐变效果,适用于页面背景或装饰层。
/// 渐变方向在四个角之间循环移动,营造柔和的动态视觉效果。
class AnimatedGradientBackground extends StatefulWidget {
  /// 创建动态渐变背景组件。
  const AnimatedGradientBackground({
    super.key,
    required this.colors,
    this.duration = const Duration(seconds: 8),
    this.child,
  });

  /// 渐变色列表,至少需要 2 个颜色
  final List<Color> colors;

  /// 完整循环周期,默认 8 秒
  final Duration duration;

  /// 可选的子组件,会覆盖在渐变背景之上
  final Widget? child;

  /// 创建渐变方向动画状态。
  @override
  State<AnimatedGradientBackground> createState() =>
      _AnimatedGradientBackgroundState();
}

/// 驱动渐变两端对齐点沿矩形轨迹循环移动。
class _AnimatedGradientBackgroundState
    extends State<AnimatedGradientBackground>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<AlignmentGeometry> _topAlignment;
  late Animation<AlignmentGeometry> _bottomAlignment;

  /// 构建顶/底对齐点的轨迹补间并循环播放。
  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      duration: widget.duration,
      vsync: this,
    );

    // 顶部对齐点按矩形轨迹移动: 左上 → 右上 → 右下 → 左下 → 左上
    _topAlignment = TweenSequence<AlignmentGeometry>([
      TweenSequenceItem(
        tween: AlignmentTween(
          begin: Alignment.topLeft,
          end: Alignment.topRight,
        ),
        weight: 1,
      ),
      TweenSequenceItem(
        tween: AlignmentTween(
          begin: Alignment.topRight,
          end: Alignment.bottomRight,
        ),
        weight: 1,
      ),
      TweenSequenceItem(
        tween: AlignmentTween(
          begin: Alignment.bottomRight,
          end: Alignment.bottomLeft,
        ),
        weight: 1,
      ),
      TweenSequenceItem(
        tween: AlignmentTween(
          begin: Alignment.bottomLeft,
          end: Alignment.topLeft,
        ),
        weight: 1,
      ),
    ]).animate(_controller);

    // 底部对齐点与顶部相反方向移动,形成交错效果
    _bottomAlignment = TweenSequence<AlignmentGeometry>([
      TweenSequenceItem(
        tween: AlignmentTween(
          begin: Alignment.bottomRight,
          end: Alignment.bottomLeft,
        ),
        weight: 1,
      ),
      TweenSequenceItem(
        tween: AlignmentTween(
          begin: Alignment.bottomLeft,
          end: Alignment.topLeft,
        ),
        weight: 1,
      ),
      TweenSequenceItem(
        tween: AlignmentTween(
          begin: Alignment.topLeft,
          end: Alignment.topRight,
        ),
        weight: 1,
      ),
      TweenSequenceItem(
        tween: AlignmentTween(
          begin: Alignment.topRight,
          end: Alignment.bottomRight,
        ),
        weight: 1,
      ),
    ]).animate(_controller);

    _controller.repeat();
  }

  /// 释放动画控制器。
  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// 按当前动画位置渲染线性渐变背景。
  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        return Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: _topAlignment.value,
              end: _bottomAlignment.value,
              colors: widget.colors,
            ),
          ),
          child: child,
        );
      },
      child: widget.child,
    );
  }
}
