import 'package:flutter/material.dart';

import '../../state/app_state.dart';
import '../../theme/tokens.dart';
import '../../widgets/app_svg.dart';
import '../../widgets/common.dart';
import '../../widgets/toast.dart';

class NavSettingsScreen extends StatefulWidget {
  const NavSettingsScreen({super.key});

  @override
  State<NavSettingsScreen> createState() => _NavSettingsScreenState();
}

class _NavSettingsScreenState extends State<NavSettingsScreen> {
  bool _swipe = true;
  bool _hideBar = true;
  bool _preload = false;
  int _nav = 0; // 0 bottom / 1 side

  @override
  void initState() {
    super.initState();
    appState.addListener(_onState);
  }

  void _onState() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    appState.removeListener(_onState);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final fs = appState.fontScale;
    final fontIdx = fs < 1.0 ? 0 : (fs > 1.0 ? 2 : 1);
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 190),
      children: [
        SubPageTop('导航与交互'),
        const SectionTitle('交互'),
        const SizedBox(height: 10),
        RiseIn(
          index: 0,
          child: CardBox(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
            child: Column(
              children: [
                _toggle(
                  '首页左右滑动',
                  '在底部导航页面间手势切换',
                  _swipe,
                  (v) => setState(() => _swipe = v),
                ),
                _toggle(
                  '键盘弹出时隐藏播放栏',
                  '输入时收起迷你播放器避免遮挡',
                  _hideBar,
                  (v) => setState(() => _hideBar = v),
                ),
                _toggle(
                  '页面预加载',
                  '提前加载相邻页面,切换更流畅',
                  _preload,
                  (v) => setState(() => _preload = v),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 18),
        const SectionTitle('导航方向'),
        const SizedBox(height: 10),
        RiseIn(
          index: 1,
          child: Row(
            children: [
              _navCard(
                '底部导航',
                '经典底部标签栏,单手可达',
                const [Color(0xFF3B82F6), Color(0xFF22D3EE)],
                '<path d="M4 17h16M4 17v3h16v-3"/>',
                0,
              ),
              const SizedBox(width: 10),
              _navCard(
                '侧边导航',
                '横屏/平板场景的侧边栏布局',
                const [Color(0xFF64748B), Color(0xFF334155)],
                '<path d="M4 4h4v16H4zM12 8h8M12 12h8M12 16h8"/>',
                1,
                badge: true,
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        const SectionTitle('全局字号'),
        const SizedBox(height: 10),
        RiseIn(
          index: 2,
          child: CardBox(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SegControl(
                  items: const ['小', '标准', '大'],
                  index: fontIdx,
                  onChanged: (i) {
                    appState.setFontScale(
                      i == 0 ? 0.92 : (i == 2 ? 1.08 : 1.0),
                    );
                    toast('字号已调整:${['小', '标准', '大'][i]}');
                  },
                ),
                const SizedBox(height: 10),
                Text('即时预览:调整后全局界面文字随之缩放。', style: ts(11.5, color: C.text2)),
              ],
            ),
          ),
        ),
        const SizedBox(height: 18),
        const SectionTitle('返回手势'),
        const SizedBox(height: 10),
        RiseIn(
          index: 3,
          child: CardBox(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('从屏幕左/右边缘向内滑动返回上一级', style: ts(13, w: FontWeight.w600)),
                const SizedBox(height: 6),
                Text(
                  '遵循系统返回手势;全屏播放页向下收起,详情页左滑返回。返回栈按访问顺序逐层回退。',
                  style: ts(12, color: C.text2, height: 1.6),
                ),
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
          const SizedBox(width: 12),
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

  Widget _navCard(
    String t,
    String d,
    List<Color> grad,
    String icon,
    int i, {
    bool badge = false,
  }) {
    final active = _nav == i;
    return Expanded(
      child: Pressable(
        onTap: () {
          setState(() => _nav = i);
          toast('已切换导航:$t');
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: C.surface,
            borderRadius: BorderRadius.circular(kRadiusM),
            border: Border.all(
              color: active ? C.accent : C.surfaceBorder,
              width: 1.5,
            ),
            boxShadow: active
                ? [
                    BoxShadow(
                      color: C.accent.withValues(alpha: 0.16),
                      blurRadius: 16,
                      offset: const Offset(0, 5),
                    ),
                  ]
                : null,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              EntryIcon(
                colors: grad,
                size: 38,
                radius: 11,
                child: AppSvg(icon, size: 17, color: Colors.white),
              ),
              const SizedBox(height: 9),
              Row(
                children: [
                  Flexible(
                    child: Text(t, style: ts(14, w: FontWeight.w700)),
                  ),
                  if (badge) ...[
                    const SizedBox(width: 6),
                    const AppBadge('即将支持'),
                  ],
                ],
              ),
              const SizedBox(height: 4),
              Text(d, style: ts(11, color: C.text2, height: 1.4)),
            ],
          ),
        ),
      ),
    );
  }
}
