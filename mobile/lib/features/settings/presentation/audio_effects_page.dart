import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/designsystem/nora_components.dart';
import 'package:noramusic/designsystem/nora_theme.dart';
import 'package:noramusic/routing/route_pages.dart';

const _eqFreqs = ['31', '62', '125', '250', '500', '1k', '2k', '4k', '8k', '16k'];

const _eqPresets = {
  '流行': [2, 4, 6, 4, 0, -2, 0, 2, 4, 5],
  '摇滚': [5, 4, 2, -2, -4, -2, 2, 5, 6, 6],
  '古典': [4, 3, 0, 0, 0, 0, -2, -2, 0, 3],
  '人声': [-2, -4, -2, 2, 5, 6, 5, 3, 1, 0],
  '自定义': [0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
};

const _presetOrder = ['流行', '摇滚', '古典', '人声', '自定义'];

const _dspItems = [
  ('低音增强', '强化低频下潜与弹性'),
  ('环绕混响', '模拟厅堂空间感'),
  ('声道平衡', '校正左右声道偏差'),
  ('响度均衡', '平滑不同歌曲间的音量差'),
];

/// 音质与音效页,与原型 AudioEffectsScreen 一致(本地状态,待 P1 接入真实 DSP)。
class AudioEffectsPage extends StatefulWidget {
  const AudioEffectsPage({super.key, this.backFallback = '/settings'});

  final String backFallback;

  @override
  State<AudioEffectsPage> createState() => _AudioEffectsPageState();
}

class _AudioEffectsPageState extends State<AudioEffectsPage> {
  String _quality = '无损';
  String _preset = '自定义';
  List<int> _eq = List.of(_eqPresets['自定义']!);
  final List<bool> _dsp = List.filled(_dspItems.length, false);

  void _setPreset(String name) {
    setState(() {
      _preset = name;
      _eq = List.of(_eqPresets[name]!);
    });
  }

  void _onBand(int i, int db) {
    setState(() {
      _eq[i] = db;
      _preset = '自定义';
    });
  }

  void _resetAll() {
    setState(() {
      _quality = '无损';
      _preset = '自定义';
      _eq = List.of(_eqPresets['自定义']!);
      _dsp.fillRange(0, _dsp.length, false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: ext.backgroundGradient,
          ),
        ),
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 40),
            children: [
              _PageTop(
                title: '音质与音效',
                onBack: () => routeBack(context, widget.backFallback),
              ),
              const Padding(
                padding: EdgeInsets.only(top: 4),
                child: SectionTitle('音质偏好'),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  _qualityCard('流畅', '128kbps', '省流量,弱网首选'),
                  const SizedBox(width: 10),
                  _qualityCard('高品', '320kbps', '兼顾音质与流量'),
                  const SizedBox(width: 10),
                  _qualityCard('无损', 'FLAC', '建议 Wi-Fi 环境'),
                ],
              ),
              const SizedBox(height: 24),
              SectionTitle(
                '均衡器',
                trailing: Text(
                  '十段 · ±12dB',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: ext.textSecondary,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [for (final p in _presetOrder) _presetChip(p)],
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.fromLTRB(8, 16, 8, 12),
                decoration: BoxDecoration(
                  color: ext.surface,
                  borderRadius: NoraRadii.medium,
                  border: Border.all(color: ext.border),
                  boxShadow: NoraColors.cardShadow,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    for (var i = 0; i < _eqFreqs.length; i++) ...[
                      if (i > 0) const SizedBox(width: 5),
                      Expanded(
                        child: _EqBand(
                          freq: _eqFreqs[i],
                          db: _eq[i],
                          onChanged: (v) => _onBand(i, v),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 24),
              const SectionTitle('DSP 增强'),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                decoration: BoxDecoration(
                  color: ext.surface,
                  borderRadius: NoraRadii.medium,
                  border: Border.all(color: ext.border),
                  boxShadow: NoraColors.cardShadow,
                ),
                child: Column(
                  children: [
                    for (var i = 0; i < _dspItems.length; i++)
                      _DspRow(
                        title: _dspItems[i].$1,
                        desc: _dspItems[i].$2,
                        value: _dsp[i],
                        onChanged: (v) => setState(() => _dsp[i] = v),
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(top: 16),
                child: SizedBox(
                  width: double.infinity,
                  child: OutlinedButton(
                    onPressed: _resetAll,
                    child: const Text('全部重置'),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(top: 16),
                child: _EntryRow(
                  icon: Icons.volume_up_outlined,
                  title: '输出设备 A/B 对比',
                  badge: const NoraBadge('开发中', kind: NoraBadgeKind.dev),
                  sub: '对比本机扬声器与蓝牙耳机的播放效果',
                  onTap: () => context.push('${widget.backFallback}/output'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _qualityCard(String name, String line1, String line2) {
    final ext = NoraThemeExtension.of(context);
    final active = _quality == name;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _quality = name),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
          decoration: BoxDecoration(
            gradient: active
                ? LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      ext.accent.withValues(alpha: 0.12),
                      ext.accentSecondary.withValues(alpha: 0.05),
                    ],
                  )
                : null,
            color: active ? null : ext.surface,
            borderRadius: NoraRadii.medium,
            border: Border.all(
              color: active ? ext.accent : ext.border,
              width: 1.5,
            ),
            boxShadow: active
                ? [
                    BoxShadow(
                      color: ext.accent.withValues(alpha: 0.18),
                      blurRadius: 18,
                      offset: const Offset(0, 6),
                    ),
                  ]
                : null,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                name,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: ext.textPrimary,
                ),
              ),
              const SizedBox(height: 5),
              Text(
                '$line1\n$line2',
                style: TextStyle(
                  fontSize: 10.5,
                  color: ext.textSecondary,
                  height: 1.5,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _presetChip(String name) {
    final ext = NoraThemeExtension.of(context);
    final active = _preset == name;
    return GestureDetector(
      onTap: () => _setPreset(name),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          gradient: active
              ? LinearGradient(colors: [ext.accent, ext.accentSecondary])
              : null,
          color: active ? null : ext.surfaceVariant,
          borderRadius: NoraRadii.full,
          boxShadow: active
              ? [
                  BoxShadow(
                    color: ext.accent.withValues(alpha: 0.3),
                    blurRadius: 10,
                    offset: const Offset(0, 3),
                  ),
                ]
              : null,
        ),
        child: Text(
          name,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: active ? Colors.white : ext.textSecondary,
          ),
        ),
      ),
    );
  }
}

class _PageTop extends StatelessWidget {
  const _PageTop({required this.title, required this.onBack});

  final String title;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          Tooltip(
            message: '返回',
            child: GestureDetector(
              onTap: onBack,
              child: Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: ext.surface,
                  shape: BoxShape.circle,
                  border: Border.all(color: ext.border),
                ),
                alignment: Alignment.center,
                child: Icon(Icons.arrow_back, size: 18, color: ext.textPrimary),
              ),
            ),
          ),
          Expanded(
            child: Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: ext.textPrimary,
              ),
            ),
          ),
          const SizedBox(width: 38),
        ],
      ),
    );
  }
}

class _EqBand extends StatefulWidget {
  const _EqBand({
    required this.freq,
    required this.db,
    required this.onChanged,
  });

  final String freq;
  final int db;
  final ValueChanged<int> onChanged;

  @override
  State<_EqBand> createState() => _EqBandState();
}

class _EqBandState extends State<_EqBand> {
  static const _h = 132.0;
  bool _drag = false;
  final _key = GlobalKey();

  void _apply(Offset globalPos) {
    final box = _key.currentContext?.findRenderObject() as RenderBox?;
    if (box == null) return;
    final y = box.globalToLocal(globalPos).dy;
    final pct = (1 - y / box.size.height).clamp(0.0, 1.0);
    final db = ((pct - 0.5) * 24).round();
    if (db != widget.db) widget.onChanged(db);
  }

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    final fillH = _h * (0.5 + widget.db / 24 * 0.5);
    final dur = _drag ? Duration.zero : const Duration(milliseconds: 400);
    return Column(
      children: [
        SizedBox(
          height: 12,
          child: Center(
            child: Text(
              widget.db > 0 ? '+${widget.db}' : '${widget.db}',
              style: TextStyle(fontSize: 9.5, color: ext.accent),
            ),
          ),
        ),
        const SizedBox(height: 7),
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onVerticalDragStart: (d) {
            setState(() => _drag = true);
            _apply(d.globalPosition);
          },
          onVerticalDragUpdate: (d) => _apply(d.globalPosition),
          onVerticalDragEnd: (_) => setState(() => _drag = false),
          onVerticalDragCancel: () => setState(() => _drag = false),
          onTapDown: (d) => _apply(d.globalPosition),
          child: Container(
            key: _key,
            width: 25,
            height: _h,
            decoration: BoxDecoration(
              color: ext.surfaceVariant,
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
                    curve: Curves.easeOutCubic,
                    height: fillH,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.bottomCenter,
                        end: Alignment.topCenter,
                        colors: [ext.accent, ext.accentSecondary],
                      ),
                      borderRadius: BorderRadius.circular(9),
                    ),
                  ),
                ),
                AnimatedPositioned(
                  duration: dur,
                  curve: Curves.easeOutCubic,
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
        Text(widget.freq, style: TextStyle(fontSize: 9.5, color: ext.textSecondary)),
      ],
    );
  }
}

class _DspRow extends StatelessWidget {
  const _DspRow({
    required this.title,
    required this.desc,
    required this.value,
    required this.onChanged,
  });

  final String title;
  final String desc;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: ext.textPrimary,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  desc,
                  style: TextStyle(fontSize: 11.5, color: ext.textSecondary),
                ),
              ],
            ),
          ),
          Switch(value: value, onChanged: onChanged),
        ],
      ),
    );
  }
}

class _EntryRow extends StatelessWidget {
  const _EntryRow({
    required this.icon,
    required this.title,
    required this.sub,
    required this.onTap,
    this.badge,
  });

  final IconData icon;
  final String title;
  final String sub;
  final VoidCallback onTap;
  final Widget? badge;

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: ext.surface,
          borderRadius: NoraRadii.medium,
          border: Border.all(color: ext.border),
          boxShadow: NoraColors.cardShadow,
        ),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF0EA5E9), Color(0xFF2563EB)],
                ),
                borderRadius: NoraRadii.small,
              ),
              alignment: Alignment.center,
              child: Icon(icon, size: 19, color: Colors.white),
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
                          title,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: ext.textPrimary,
                          ),
                        ),
                      ),
                      if (badge != null) ...[
                        const SizedBox(width: 6),
                        badge!,
                      ],
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    sub,
                    style: TextStyle(fontSize: 11.5, color: ext.textSecondary),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right, size: 18, color: ext.textSecondary),
          ],
        ),
      ),
    );
  }
}
