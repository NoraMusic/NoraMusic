import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:noramusic/designsystem/animations/nora_animations.dart';

/// 可按压的交互式组件包装器
///
/// 特性：
/// - onTapDown: 缩放到0.96 (150ms)
/// - onTapUp: 回弹到1.0 (250ms, spring curve)
/// - 可选触觉反馈
/// - 可选长按支持
class PressableWidget extends StatefulWidget {
  /// 创建可按压组件。
  const PressableWidget({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.scaleDown = 0.98,
    this.hapticFeedback = true,
    this.duration = const Duration(milliseconds: 100),
    this.curve = NoraCurves.spring,
    this.enabled = true,
  });

  /// 被包裹的内容。
  final Widget child;
  /// 点击回调。
  final VoidCallback? onTap;
  /// 长按回调。
  final VoidCallback? onLongPress;
  /// 按下时的缩放比例。
  final double scaleDown;
  /// 是否触发触觉反馈。
  final bool hapticFeedback;
  /// 按下动画时长。
  final Duration duration;
  /// 回弹动画曲线。
  final Curve curve;
  /// 是否可用，禁用时不响应手势。
  final bool enabled;

  /// 创建缩放按压状态。
  @override
  State<PressableWidget> createState() => _PressableWidgetState();
}

/// 按下缩小并触发轻触觉反馈，抬起后回弹到原尺寸。
class _PressableWidgetState extends State<PressableWidget>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _scaleAnimation;

  /// 初始化缩放补间动画。
  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: widget.duration,
      reverseDuration: const Duration(milliseconds: 150),
    );

    _scaleAnimation = Tween<double>(
      begin: 1.0,
      end: widget.scaleDown,
    ).animate(CurvedAnimation(
      parent: _controller,
      curve: widget.curve,
    ));
  }

  /// 释放动画控制器。
  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// 按下：播放缩小动画并触发轻触觉反馈。
  void _handleTapDown(TapDownDetails details) {
    if (!widget.enabled) return;
    _controller.forward();
    if (widget.hapticFeedback) {
      HapticFeedback.lightImpact();
    }
  }

  /// 抬起：回弹到原始尺寸。
  void _handleTapUp(TapUpDetails details) {
    if (!widget.enabled) return;
    _controller.reverse();
  }

  /// 手势取消：同样回弹到原始尺寸。
  void _handleTapCancel() {
    if (!widget.enabled) return;
    _controller.reverse();
  }

  /// 绑定手势并用缩放过渡包裹内容。
  @override
  Widget build(BuildContext context) {
    final disableMotion = MediaQuery.disableAnimationsOf(context);
    return GestureDetector(
      onTapDown: disableMotion ? null : _handleTapDown,
      onTapUp: disableMotion ? null : _handleTapUp,
      onTapCancel: disableMotion ? null : _handleTapCancel,
      onTap: widget.enabled ? widget.onTap : null,
      onLongPress: widget.enabled ? widget.onLongPress : null,
      behavior: HitTestBehavior.opaque,
      child: disableMotion
          ? widget.child
          : ScaleTransition(
              scale: _scaleAnimation,
              child: widget.child,
            ),
    );
  }
}

/// 简化版按压动画（仅透明度变化）
class OpacityPressable extends StatefulWidget {
  /// 创建透明度按压组件。
  const OpacityPressable({
    super.key,
    required this.child,
    this.onTap,
    this.opacityDown = 0.78,
    this.duration = NoraDurations.ultraFast,
    this.enabled = true,
  });

  /// 被包裹的内容。
  final Widget child;
  /// 点击回调。
  final VoidCallback? onTap;
  /// 按下时的透明度。
  final double opacityDown;
  /// 过渡时长。
  final Duration duration;
  /// 是否可用，禁用时不响应手势。
  final bool enabled;

  /// 创建透明度按压状态。
  @override
  State<OpacityPressable> createState() => _OpacityPressableState();
}

/// 按下时降低透明度、抬起时恢复的轻量按压反馈。
class _OpacityPressableState extends State<OpacityPressable>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _opacityAnimation;

  /// 初始化透明度补间动画。
  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: widget.duration,
    );

    _opacityAnimation = Tween<double>(
      begin: 1.0,
      end: widget.opacityDown,
    ).animate(_controller);
  }

  /// 释放动画控制器。
  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// 按下：播放变暗动画。
  void _handleTapDown(TapDownDetails details) {
    if (!widget.enabled) return;
    _controller.forward();
  }

  /// 抬起：恢复透明度。
  void _handleTapUp(TapUpDetails details) {
    if (!widget.enabled) return;
    _controller.reverse();
  }

  /// 手势取消：同样恢复透明度。
  void _handleTapCancel() {
    if (!widget.enabled) return;
    _controller.reverse();
  }

  /// 绑定手势并用淡入淡出过渡包裹内容。
  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: _handleTapDown,
      onTapUp: _handleTapUp,
      onTapCancel: _handleTapCancel,
      onTap: widget.enabled ? widget.onTap : null,
      behavior: HitTestBehavior.opaque,
      child: FadeTransition(
        opacity: _opacityAnimation,
        child: widget.child,
      ),
    );
  }
}

/// 抖动按钮（用于前进/后退等）
class ShakeButton extends StatefulWidget {
  /// 创建抖动按钮。
  const ShakeButton({
    super.key,
    required this.child,
    required this.onPressed,
    this.shakeDistance = 4.0,
    this.shakeDuration = const Duration(milliseconds: 280),
    this.hapticFeedback = true,
  });

  /// 按钮内容。
  final Widget child;
  /// 点击回调。
  final VoidCallback onPressed;
  /// 左右抖动幅度（逻辑像素）。
  final double shakeDistance;
  /// 抖动动画时长。
  final Duration shakeDuration;
  /// 是否触发触觉反馈。
  final bool hapticFeedback;

  /// 创建抖动动画状态。
  @override
  State<ShakeButton> createState() => _ShakeButtonState();
}

/// 点击时触发回调并播放一次水平抖动。
class _ShakeButtonState extends State<ShakeButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _shakeAnimation;

  /// 初始化衰减式抖动补间。
  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: widget.shakeDuration,
    );

    // 衰减抖动序列: 0 → 1.0 → -0.8 → 0.55 → -0.3 → 0
    _shakeAnimation = TweenSequence<double>([
      TweenSequenceItem(tween: Tween(begin: 0.0, end: 1.0), weight: 1),
      TweenSequenceItem(tween: Tween(begin: 1.0, end: -0.8), weight: 1),
      TweenSequenceItem(tween: Tween(begin: -0.8, end: 0.55), weight: 1),
      TweenSequenceItem(tween: Tween(begin: 0.55, end: -0.3), weight: 1),
      TweenSequenceItem(tween: Tween(begin: -0.3, end: 0.0), weight: 1),
    ]).animate(CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOutCubic,
    ));
  }

  /// 释放动画控制器。
  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// 触发回调、从头播放抖动并给出中等强度触觉反馈。
  void _handlePressed() {
    widget.onPressed();
    _controller.forward(from: 0.0);
    if (widget.hapticFeedback) {
      HapticFeedback.mediumImpact();
    }
  }

  /// 按抖动值水平平移内容。
  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: _handlePressed,
      child: AnimatedBuilder(
        animation: _shakeAnimation,
        builder: (context, child) {
          return Transform.translate(
            offset: Offset(_shakeAnimation.value * widget.shakeDistance, 0),
            child: child,
          );
        },
        child: widget.child,
      ),
    );
  }
}
