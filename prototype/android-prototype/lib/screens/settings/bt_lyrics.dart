import 'package:flutter/material.dart';

import '../../theme/tokens.dart';
import '../../widgets/app_svg.dart';
import '../../widgets/common.dart';
import '../../widgets/toast.dart';

class BtLyricsScreen extends StatefulWidget {
  const BtLyricsScreen({super.key});

  @override
  State<BtLyricsScreen> createState() => _BtLyricsScreenState();
}

class _BtLyricsScreenState extends State<BtLyricsScreen> {
  bool _cur = true;
  bool _full = false;
  String _fmt = '歌名 - 歌手';

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 190),
      children: [
        SubPageTop('蓝牙歌词', trailing: const AppBadge('开发中', kind: 'dev')),
        RiseIn(
          index: 0,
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
                    '车机歌词显示协议各异,待真实车机验收。',
                    style: ts(12, color: C.text2),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        const SectionTitle('发送内容'),
        const SizedBox(height: 10),
        RiseIn(
          index: 1,
          child: CardBox(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
            child: Column(
              children: [
                _toggle(
                  '发送当前行',
                  '仅同步正在播放的一行歌词',
                  _cur,
                  (v) => setState(() => _cur = v),
                ),
                _toggle(
                  '发送完整歌词',
                  '设备支持时同步整首歌词',
                  _full,
                  (v) => setState(() => _full = v),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 18),
        const SectionTitle('已配对设备'),
        const SizedBox(height: 10),
        RiseIn(
          index: 2,
          child: CardBox(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            child: Column(
              children: [
                _dev('车载蓝牙·A4', '已配对 · 支持 AVRCP 元数据', const [
                  Color(0xFF2563EB),
                  Color(0xFF0EA5E9),
                ], true),
                Container(height: 1, color: C.surfaceBorder),
                _dev('客厅音箱', '已配对 · 仅支持标题栏', const [
                  Color(0xFF64748B),
                  Color(0xFF334155),
                ], false),
              ],
            ),
          ),
        ),
        const SizedBox(height: 18),
        const SectionTitle('显示格式'),
        const SizedBox(height: 10),
        RiseIn(
          index: 3,
          child: Wrap(
            spacing: 8,
            children: [
              for (final s in ['歌名 - 歌手', '仅歌词']) _chip(s),
            ],
          ),
        ),
        const SizedBox(height: 16),
        RiseIn(
          index: 4,
          child: AppButton('发送测试歌词', onTap: () => toast('已发送测试歌词(演示)')),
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

  Widget _dev(String name, String sub, List<Color> grad, bool isDefault) {
    return Pressable(
      onTap: () => toast('$name 已选中(演示)'),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            EntryIcon(
              colors: grad,
              size: 36,
              radius: 11,
              child: const AppSvg(
                '<path d="M7 8l10 8-5 4V4l5 4L7 16"/>',
                size: 17,
                color: Colors.white,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name, style: ts(14, w: FontWeight.w600)),
                  const SizedBox(height: 2),
                  Text(sub, style: ts(12, color: C.text2)),
                ],
              ),
            ),
            if (isDefault) const AppBadge('默认', kind: 'ok'),
          ],
        ),
      ),
    );
  }

  Widget _chip(String s) {
    final active = _fmt == s;
    return Pressable(
      onTap: () => setState(() => _fmt = s),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          gradient: active ? C.accentGrad : null,
          color: active ? null : C.surface2,
          borderRadius: BorderRadius.circular(999),
          boxShadow: active
              ? [
                  BoxShadow(
                    color: C.accent.withValues(alpha: 0.3),
                    blurRadius: 10,
                    offset: const Offset(0, 3),
                  ),
                ]
              : null,
        ),
        child: Text(
          s,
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
