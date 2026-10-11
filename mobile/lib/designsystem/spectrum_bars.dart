import 'package:flutter/material.dart';

/// 播放中频谱动画条(与原型 SpectrumBars 一致):播放时四根条起伏,暂停时静止。
class SpectrumBars extends StatefulWidget {
  /// 创建频谱动画条。
  const SpectrumBars({
    super.key,
    required this.playing,
    required this.color,
    this.height = 14,
  });

  /// 是否正在播放。
  final bool playing;
  /// 条体颜色。
  final Color color;
  /// 组件总高度。
  final double height;

  /// 创建频谱循环动画状态。
  @override
  State<SpectrumBars> createState() => _SpectrumBarsState();
}

/// 按播放状态启停循环,驱动四根条起伏。
class _SpectrumBarsState extends State<SpectrumBars>
    with SingleTickerProviderStateMixin {
  /// 循环动画控制器,一轮约 900ms。
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  /// 四根条的相位偏移,避免同步起伏。
  static const _phases = [0.0, 0.35, 0.7, 0.15];

  /// 初始化时同步一次播放状态。
  @override
  void initState() {
    super.initState();
    _sync();
  }

  /// 播放状态变化时启停控制器。
  @override
  void didUpdateWidget(SpectrumBars oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.playing != widget.playing) _sync();
  }

  /// 播放时循环动画，暂停时停在当前帧。
  void _sync() {
    if (widget.playing) {
      _controller.repeat();
    } else {
      _controller.stop();
    }
  }

  /// 释放动画控制器。
  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// 按当前动画值渲染四根圆角条。
  @override
  Widget build(BuildContext context) {
    final barWidth = widget.height / 5;
    return SizedBox(
      height: widget.height,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) => Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (var i = 0; i < 4; i++) ...[
              if (i > 0) SizedBox(width: barWidth * 0.6),
              Container(
                width: barWidth,
                height: widget.height * _fraction(i),
                decoration: BoxDecoration(
                  color: widget.color,
                  borderRadius: BorderRadius.circular(barWidth / 2),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// 用相位偏移计算第 i 根条的高度比例；暂停时返回静止高度。
  double _fraction(int i) {
    if (!widget.playing) return 0.35;
    final t = (_controller.value + _phases[i]) % 1.0;
    return 0.3 + 0.7 * (0.5 - (t - 0.5).abs()) * 2;
  }
}
