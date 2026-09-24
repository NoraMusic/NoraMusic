import 'package:flutter/material.dart';

import '../../theme/tokens.dart';
import '../../widgets/app_svg.dart';
import '../../widgets/common.dart';
import '../../widgets/toast.dart';
import '../together/d_widgets.dart';

const _waveA = [42.0, 70.0, 55.0, 88.0, 64.0, 96.0, 58.0, 78.0, 50.0, 66.0];
const _waveB = [36.0, 62.0, 48.0, 80.0, 58.0, 90.0, 52.0, 70.0, 44.0, 60.0];
const _waveDelays = [0.0, 0.15, 0.3, 0.45, 0.0, 0.3, 0.0, 0.45, 0.3, 0.15];

class AudioOutputCompareScreen extends StatefulWidget {
  const AudioOutputCompareScreen({super.key});

  @override
  State<AudioOutputCompareScreen> createState() =>
      _AudioOutputCompareScreenState();
}

class _AudioOutputCompareScreenState extends State<AudioOutputCompareScreen> {
  bool _activeA = true;

  void _set(bool a) {
    if (_activeA == a) return;
    setState(() => _activeA = a);
    toast('已切换输出:${a ? '本机扬声器' : '蓝牙耳机'}(演示)');
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 190),
      children: [
        SubPageTop('输出设备对比'),
        NoticeBar(
          warn: true,
          margin: const EdgeInsets.only(bottom: 18),
          icon: AppSvg(
            '<circle cx="12" cy="12" r="9"/><path d="M12 8v5M12 16.5h.01"/>',
            size: 15,
            color: C.text2,
          ),
          children: [
            Text('当前为波形示意,待真实双设备验收', style: ts(12, color: C.text2)),
            const Spacer(),
            const AppBadge('开发中', kind: 'dev'),
          ],
        ),
        RiseIn(
          index: 0,
          child: _CmpCard(
            active: _activeA,
            grad: const [Color(0xFF3B82F6), Color(0xFF22D3EE)],
            icon: const AppSvg(
              '<path d="M4 9v6h4l5 4V5L8 9H4z"/><path d="M16.5 8.5a5 5 0 0 1 0 7"/>',
              size: 20,
              color: Colors.white,
            ),
            name: '本机扬声器',
            badge: true,
            sub: '立体声 · 48kHz · 系统默认',
            heights: _waveA,
          ),
        ),
        RiseIn(
          index: 1,
          child: _CmpCard(
            active: !_activeA,
            grad: const [Color(0xFF0EA5E9), Color(0xFF34D399)],
            icon: const AppSvg(
              '<path d="M7 8l10 8-5 4V4l5 4L7 16"/>',
              size: 20,
              color: Colors.white,
            ),
            name: '蓝牙耳机',
            sub: 'AAC · 44.1kHz · 延迟约 120ms',
            heights: _waveB,
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 16),
          child: Row(
            children: [
              Expanded(
                child: AppButton(
                  'A · 扬声器',
                  ghost: !_activeA,
                  onTap: () => _set(true),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: AppButton(
                  'B · 蓝牙耳机',
                  ghost: _activeA,
                  onTap: () => _set(false),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 14),
          child: Text(
            'A/B 切换用于对比同一首歌在不同输出设备上的听感差异;\n正式版将接入真实音频路由切换。',
            textAlign: TextAlign.center,
            style: ts(11.5, color: C.text2, height: 1.6),
          ),
        ),
      ],
    );
  }
}

class _CmpCard extends StatelessWidget {
  final bool active;
  final List<Color> grad;
  final Widget icon;
  final String name;
  final bool badge;
  final String sub;
  final List<double> heights;

  const _CmpCard({
    required this.active,
    required this.grad,
    required this.icon,
    required this.name,
    required this.sub,
    required this.heights,
    this.badge = false,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 250),
      curve: Curves.ease,
      padding: const EdgeInsets.all(18),
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: C.surface,
        borderRadius: BorderRadius.circular(kRadiusL),
        border: Border.all(
          color: active ? C.accent : C.surfaceBorder,
          width: 1.5,
        ),
        boxShadow: active
            ? [
                BoxShadow(
                  color: C.accent.withValues(alpha: 0.2),
                  blurRadius: 24,
                  offset: const Offset(0, 8),
                ),
              ]
            : null,
      ),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: grad,
                  ),
                  borderRadius: BorderRadius.circular(13),
                ),
                alignment: Alignment.center,
                child: icon,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: ts(15, w: FontWeight.w700),
                          ),
                        ),
                        if (badge) ...[
                          const SizedBox(width: 8),
                          const AppBadge('输出中', kind: 'ok'),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(sub, style: ts(11.5, color: C.text2)),
                  ],
                ),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: SizedBox(
              height: 44,
              child: _CmpWave(active: active, heights: heights),
            ),
          ),
        ],
      ),
    );
  }
}

class _CmpWave extends StatefulWidget {
  final bool active;
  final List<double> heights;
  const _CmpWave({required this.active, required this.heights});

  @override
  State<_CmpWave> createState() => _CmpWaveState();
}

class _CmpWaveState extends State<_CmpWave>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctl;

  @override
  void initState() {
    super.initState();
    _ctl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    );
    if (widget.active) _ctl.repeat();
  }

  @override
  void didUpdateWidget(_CmpWave old) {
    super.didUpdateWidget(old);
    if (widget.active && !_ctl.isAnimating) {
      _ctl.repeat();
    } else if (!widget.active && _ctl.isAnimating) {
      _ctl.stop();
    }
  }

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.active) return _wave();
    return AnimatedBuilder(animation: _ctl, builder: (_, _) => _wave());
  }

  Widget _wave() {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (var i = 0; i < widget.heights.length; i++) ...[
          if (i > 0) const SizedBox(width: 3),
          Expanded(child: _bar(i)),
        ],
      ],
    );
  }

  Widget _bar(int i) {
    var scale = 1.0;
    if (widget.active) {
      final phase = ((_ctl.value + _waveDelays[i] / 1.2) % 1.0);
      final t = phase < 0.5
          ? Curves.easeInOut.transform(phase * 2)
          : Curves.easeInOut.transform((phase - 0.5) * 2);
      scale = phase < 0.5 ? 0.35 + 0.65 * t : 1.0 - 0.65 * t;
    }
    final h = 44.0 * widget.heights[i] / 100;
    return Transform.scale(
      scaleY: scale,
      child: Container(
        height: h,
        decoration: BoxDecoration(
          color: widget.active ? null : C.surface2,
          gradient: widget.active ? C.accentGrad : null,
          borderRadius: BorderRadius.circular(2),
        ),
      ),
    );
  }
}
