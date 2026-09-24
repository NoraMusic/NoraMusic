import 'package:flutter/material.dart';

import '../../core/router.dart';
import '../../theme/tokens.dart';
import '../../widgets/app_svg.dart';
import '../../widgets/common.dart';
import '../../widgets/toast.dart';

class FloatingLyricsScreen extends StatefulWidget {
  const FloatingLyricsScreen({super.key});

  @override
  State<FloatingLyricsScreen> createState() => _FloatingLyricsScreenState();
}

class _FloatingLyricsScreenState extends State<FloatingLyricsScreen> {
  bool _show = true;
  bool _lock = false;
  bool _dual = false;
  bool _anim = true;
  double _size = 15;
  Color _color = Colors.white;
  int _align = 1; // 0左 1中 2右
  double _mask = 45;

  static const _colors = [
    Color(0xFFFFFFFF),
    Color(0xFF3B82F6),
    Color(0xFF22D3EE),
    Color(0xFFFBBF24),
    Color(0xFF34D399),
  ];

  @override
  Widget build(BuildContext context) {
    final align = [TextAlign.left, TextAlign.center, TextAlign.right][_align];
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 190),
      children: [
        SubPageTop('悬浮歌词'),
        RiseIn(
          index: 0,
          child: Pressable(
            onTap: () => go('system-access'),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
              decoration: BoxDecoration(
                color: C.warn.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(kRadiusS),
                border: Border.all(color: C.warn.withValues(alpha: 0.25)),
              ),
              child: Row(
                children: [
                  AppSvg(
                    '<circle cx="12" cy="12" r="9"/><path d="M12 8v5M12 16.5h.01"/>',
                    size: 15,
                    color: C.warn,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '悬浮窗权限需系统授权,点击前往开启',
                      style: ts(12, color: C.text2),
                    ),
                  ),
                  AppSvg('<path d="M9 6l6 6-6 6"/>', size: 15, color: C.text2),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 16),
        const SectionTitle('实时预览'),
        const SizedBox(height: 10),
        RiseIn(
          index: 1,
          child: Container(
            height: 110,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(kRadiusM),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [C.bg2, C.bg],
              ),
              border: Border.all(color: C.surfaceBorder),
            ),
            padding: const EdgeInsets.all(18),
            alignment: Alignment.center,
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: _mask / 100),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                '耳机里的旋律 陪我走过人海',
                textAlign: align,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: _size,
                  fontWeight: FontWeight.w600,
                  color: _color,
                  decoration: TextDecoration.none,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 18),
        const SectionTitle('行为'),
        const SizedBox(height: 10),
        RiseIn(
          index: 2,
          child: CardBox(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
            child: Column(
              children: [
                _toggle(
                  '显示悬浮歌词',
                  '在桌面悬浮窗显示当前歌词',
                  _show,
                  (v) => setState(() => _show = v),
                ),
                _toggle(
                  '锁定位置',
                  '锁定后不可拖动,防止误触',
                  _lock,
                  (v) => setState(() => _lock = v),
                ),
                _toggle(
                  '双行显示',
                  '当前行 + 下一行预告',
                  _dual,
                  (v) => setState(() => _dual = v),
                ),
                _toggle(
                  '滚动动画',
                  '歌词切换时的平滑滚动效果',
                  _anim,
                  (v) => setState(() => _anim = v),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 18),
        const SectionTitle('样式'),
        const SizedBox(height: 10),
        RiseIn(
          index: 3,
          child: CardBox(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('字号', style: ts(13.5, w: FontWeight.w600)),
                    Text(
                      '${_size.round()}px',
                      style: numTs(12, color: C.text2),
                    ),
                  ],
                ),
                _slider(_size, 12, 24, (v) => setState(() => _size = v)),
                Padding(
                  padding: const EdgeInsets.only(top: 16, bottom: 4),
                  child: Text('颜色', style: ts(13.5, w: FontWeight.w600)),
                ),
                Row(
                  children: [
                    for (var i = 0; i < _colors.length; i++)
                      Padding(
                        padding: const EdgeInsets.only(right: 12),
                        child: Pressable(
                          onTap: () => setState(() => _color = _colors[i]),
                          child: Container(
                            width: 30,
                            height: 30,
                            decoration: BoxDecoration(
                              color: _colors[i],
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: _color == _colors[i]
                                    ? C.accent
                                    : C.surfaceBorder,
                                width: _color == _colors[i] ? 3 : 1,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 16, bottom: 4),
                  child: Text('对齐', style: ts(13.5, w: FontWeight.w600)),
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: SegControl(
                    items: const ['左', '中', '右'],
                    index: _align,
                    onChanged: (i) => setState(() => _align = i),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 16, bottom: 8),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('背景遮罩', style: ts(13.5, w: FontWeight.w600)),
                      Text(
                        '${_mask.round()}%',
                        style: numTs(12, color: C.text2),
                      ),
                    ],
                  ),
                ),
                _slider(_mask, 0, 90, (v) => setState(() => _mask = v)),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _toggle(String t, String d, bool v, ValueChanged<bool> on) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 13),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(t, style: ts(14.5, w: FontWeight.w600)),
                const SizedBox(height: 2),
                Text(d, style: ts(11.5, color: C.text2)),
              ],
            ),
          ),
          AppSwitch(
            value: v,
            onChanged: (nv) {
              on(nv);
              toast('$t ${nv ? "已开启" : "已关闭"}');
            },
          ),
        ],
      ),
    );
  }

  Widget _slider(
    double value,
    double min,
    double max,
    ValueChanged<double> on,
  ) {
    return SliderTheme(
      data: SliderThemeData(
        trackHeight: 4,
        activeTrackColor: C.accent,
        inactiveTrackColor: C.surface2,
        thumbColor: Colors.white,
        thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 9),
        overlayShape: const RoundSliderOverlayShape(overlayRadius: 16),
        overlayColor: C.accent.withValues(alpha: 0.15),
      ),
      child: Slider(value: value, min: min, max: max, onChanged: on),
    );
  }
}
