import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../core/router.dart';
import '../../data/mock_data.dart';
import '../../theme/tokens.dart';
import '../../widgets/app_svg.dart';
import '../../widgets/common.dart';
import '../../widgets/toast.dart';
import '../together/d_widgets.dart';

const _presetOrder = ['流行', '摇滚', '古典', '人声', '自定义'];
const _dspItems = [
  ('低音增强', '强化低频下潜与弹性'),
  ('环绕混响', '模拟厅堂空间感'),
  ('声道平衡', '校正左右声道偏差'),
  ('响度均衡', '平滑不同歌曲间的音量差'),
];

class AudioEffectsScreen extends StatefulWidget {
  const AudioEffectsScreen({super.key});

  @override
  State<AudioEffectsScreen> createState() => _AudioEffectsScreenState();
}

class _AudioEffectsScreenState extends State<AudioEffectsScreen> {
  String _quality = '无损';
  String _preset = '自定义';
  List<int> _eq = List.of(EQ_PRESETS['自定义']!);
  final List<bool> _dsp = List.filled(_dspItems.length, false);

  void _setQuality(String name) {
    setState(() => _quality = name);
    toast('音质偏好已设为「$name」(播放时生效)');
  }

  void _setPreset(String name) {
    setState(() {
      _preset = name;
      _eq = List.of(EQ_PRESETS[name]!);
    });
    toast('已应用「$name」预设');
  }

  void _onBand(int i, int db) {
    setState(() {
      _eq[i] = db;
      _preset = '自定义';
    });
  }

  void _setDsp(int i, bool v) {
    setState(() => _dsp[i] = v);
    toast('${_dspItems[i].$1}${v ? ' 已开启' : ' 已关闭'}');
  }

  void _resetAll() {
    setState(() {
      _quality = '无损';
      _preset = '自定义';
      _eq = List.of(EQ_PRESETS['自定义']!);
      _dsp.fillRange(0, _dsp.length, false);
    });
    toast('已重置全部音质与音效设置');
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 190),
      children: [
        SubPageTop('音质与音效'),
        RiseIn(
          index: 0,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.only(top: 4),
                child: SectionTitle('音质偏好'),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  _qCard('流畅', '128kbps', '省流量,弱网首选'),
                  const SizedBox(width: 10),
                  _qCard('高品', '320kbps', '兼顾音质与流量'),
                  const SizedBox(width: 10),
                  _qCard('无损', 'FLAC', '建议 Wi-Fi 环境'),
                ],
              ),
            ],
          ),
        ),
        RiseIn(
          index: 1,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 24),
              SectionTitle(
                '均衡器',
                trailing: Text(
                  '十段 · ±12dB',
                  style: ts(12, w: FontWeight.w500, color: C.text2),
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [for (final p in _presetOrder) _presetChip(p)],
              ),
              const SizedBox(height: 12),
              CardBox(
                padding: const EdgeInsets.fromLTRB(8, 16, 8, 12),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    for (var i = 0; i < EQ_FREQ.length; i++) ...[
                      if (i > 0) const SizedBox(width: 5),
                      Expanded(
                        child: _EqBand(
                          freq: EQ_FREQ[i],
                          db: _eq[i],
                          onChanged: (v) => _onBand(i, v),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
        RiseIn(
          index: 2,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 24),
              const SectionTitle('DSP 增强'),
              const SizedBox(height: 12),
              CardBox(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 4,
                ),
                child: Column(
                  children: [
                    for (var i = 0; i < _dspItems.length; i++)
                      DspRow(
                        title: _dspItems[i].$1,
                        desc: _dspItems[i].$2,
                        trailing: AppSwitch(
                          value: _dsp[i],
                          onChanged: (v) => _setDsp(i, v),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
        RiseIn(
          index: 3,
          child: Padding(
            padding: const EdgeInsets.only(top: 16),
            child: SizedBox(
              width: double.infinity,
              child: AppButton('全部重置', ghost: true, onTap: _resetAll),
            ),
          ),
        ),
        RiseIn(
          index: 4,
          child: Padding(
            padding: const EdgeInsets.only(top: 16),
            child: EntryRow(
              grad: const [Color(0xFF0EA5E9), Color(0xFF2563EB)],
              icon: const AppSvg(
                '<path d="M4 9v6h4l5 4V5L8 9H4z"/><path d="M16.5 8.5a5 5 0 0 1 0 7M19 6a8.5 8.5 0 0 1 0 12"/>',
                size: 19,
                color: Colors.white,
              ),
              title: '输出设备 A/B 对比',
              titleExtra: const AppBadge('开发中', kind: 'dev'),
              sub: '对比本机扬声器与蓝牙耳机的播放效果',
              arrow: true,
              onTap: () => go('audio-output-compare'),
            ),
          ),
        ),
      ],
    );
  }

  Widget _qCard(String name, String line1, String line2) {
    final active = _quality == name;
    return Expanded(
      child: Pressable(
        onTap: () => _setQuality(name),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
          decoration: BoxDecoration(
            gradient: active
                ? const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0x1F3B82F6), Color(0x0D22D3EE)],
                  )
                : null,
            color: active ? null : C.surface,
            borderRadius: BorderRadius.circular(kRadiusM),
            border: Border.all(
              color: active ? C.accent : C.surfaceBorder,
              width: 1.5,
            ),
            boxShadow: active
                ? [
                    BoxShadow(
                      color: const Color(0xFF3B82F6).withValues(alpha: 0.18),
                      blurRadius: 18,
                      offset: const Offset(0, 6),
                    ),
                  ]
                : null,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(name, style: ts(14, w: FontWeight.w700)),
              const SizedBox(height: 5),
              Text(
                '$line1\n$line2',
                style: ts(10.5, color: C.text2, height: 1.5),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _presetChip(String name) {
    final active = _preset == name;
    return Pressable(
      onTap: () => _setPreset(name),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          gradient: active ? C.accentGrad : null,
          color: active ? null : C.surface2,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: Colors.transparent),
          boxShadow: active
              ? [
                  BoxShadow(
                    color: const Color(0xFF3B82F6).withValues(alpha: 0.3),
                    blurRadius: 10,
                    offset: const Offset(0, 3),
                  ),
                ]
              : null,
        ),
        child: Text(
          name,
          style: ts(
            13,
            w: FontWeight.w600,
            color: active ? Colors.white : C.text2,
          ),
        ),
      ),
    );
  }
}

class _EqBand extends StatefulWidget {
  final String freq;
  final int db;
  final ValueChanged<int> onChanged;
  const _EqBand({
    required this.freq,
    required this.db,
    required this.onChanged,
  });

  @override
  State<_EqBand> createState() => _EqBandState();
}

class _EqBandState extends State<_EqBand> {
  static const _h = 132.0;
  bool _drag = false;
  final _key = GlobalKey();

  Drag _startDrag(Offset position) {
    setState(() => _drag = true);
    _apply(position);
    return _BandDrag(this);
  }

  void _apply(Offset globalPos) {
    final box = _key.currentContext?.findRenderObject() as RenderBox?;
    if (box == null) return;
    final y = box.globalToLocal(globalPos).dy;
    final pct = (1 - y / box.size.height).clamp(0.0, 1.0);
    final db = ((pct - 0.5) * 24).round();
    if (db != widget.db) widget.onChanged(db);
  }

  void _endDrag() {
    if (_drag) setState(() => _drag = false);
  }

  @override
  Widget build(BuildContext context) {
    final fillH = _h * (0.5 + widget.db / 24 * 0.5);
    final dur = _drag ? Duration.zero : const Duration(milliseconds: 400);
    return Column(
      children: [
        SizedBox(
          height: 12,
          child: Center(
            child: Text(
              widget.db > 0 ? '+${widget.db}' : '${widget.db}',
              style: numTs(9.5, color: C.accent),
            ),
          ),
        ),
        const SizedBox(height: 7),
        RawGestureDetector(
          behavior: HitTestBehavior.opaque,
          gestures: <Type, GestureRecognizerFactory>{
            ImmediateMultiDragGestureRecognizer:
                GestureRecognizerFactoryWithHandlers<
                  ImmediateMultiDragGestureRecognizer
                >(
                  () => ImmediateMultiDragGestureRecognizer(),
                  (r) => r.onStart = _startDrag,
                ),
          },
          child: Container(
            key: _key,
            width: 25,
            height: _h,
            decoration: BoxDecoration(
              color: C.surface2,
              borderRadius: BorderRadius.circular(9),
            ),
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: AnimatedContainer(
                    duration: dur,
                    curve: kEase,
                    height: fillH,
                    decoration: BoxDecoration(
                      gradient: C.accentGrad,
                      borderRadius: BorderRadius.circular(9),
                    ),
                  ),
                ),
                AnimatedPositioned(
                  duration: dur,
                  curve: kEase,
                  left: 3,
                  bottom: fillH - 7,
                  child: Container(
                    width: 19,
                    height: 13,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(7),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.35),
                          blurRadius: 8,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 7),
        Text(widget.freq, style: ts(9.5, color: C.text2)),
      ],
    );
  }
}

class _BandDrag extends Drag {
  final _EqBandState s;
  _BandDrag(this.s);

  @override
  void update(DragUpdateDetails d) => s._apply(d.globalPosition);

  @override
  void end(DragEndDetails d) => s._endDrag();

  @override
  void cancel() => s._endDrag();
}
