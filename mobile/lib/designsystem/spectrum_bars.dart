import 'package:flutter/material.dart';

/// 播放中频谱动画条(与原型 SpectrumBars 一致):播放时四根条起伏,暂停时静止。
class SpectrumBars extends StatefulWidget {
  const SpectrumBars({
    super.key,
    required this.playing,
    required this.color,
    this.height = 14,
  });

  final bool playing;
  final Color color;
  final double height;

  @override
  State<SpectrumBars> createState() => _SpectrumBarsState();
}

class _SpectrumBarsState extends State<SpectrumBars>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  static const _phases = [0.0, 0.35, 0.7, 0.15];

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(SpectrumBars oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.playing != widget.playing) _sync();
  }

  void _sync() {
    if (widget.playing) {
      _controller.repeat();
    } else {
      _controller.stop();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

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

  double _fraction(int i) {
    if (!widget.playing) return 0.35;
    final t = (_controller.value + _phases[i]) % 1.0;
    return 0.3 + 0.7 * (0.5 - (t - 0.5).abs()) * 2;
  }
}
