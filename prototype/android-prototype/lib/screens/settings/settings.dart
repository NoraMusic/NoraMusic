import 'package:flutter/material.dart';

import '../../core/router.dart';
import '../../state/app_state.dart';
import '../../theme/tokens.dart';
import '../../widgets/app_svg.dart';
import '../../widgets/common.dart';
import '../../widgets/toast.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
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
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 190),
      children: [
        SubPageTop('设置'),
        RiseIn(
          index: 0,
          child: Pressable(
            onTap: () => go('settings-search'),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 12),
              decoration: BoxDecoration(
                color: C.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: C.surfaceBorder),
              ),
              child: Row(
                children: [
                  AppSvg(
                    '<circle cx="11" cy="11" r="7"/><path d="M21 21l-4.3-4.3"/>',
                    size: 17,
                    color: C.text2,
                  ),
                  const SizedBox(width: 10),
                  Text('搜索设置项…', style: ts(14, color: C.text2)),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 18),
        const SectionTitle('外观与主题'),
        const SizedBox(height: 10),
        RiseIn(
          index: 1,
          child: CardBox(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('主题模式', style: ts(13, w: FontWeight.w600)),
                const SizedBox(height: 10),
                Row(
                  children: [
                    _themeCard('深色', '暗色背景\n夜间护眼', 'dark', 0),
                    const SizedBox(width: 10),
                    _themeCard('浅色', '明亮背景\n日间清晰', 'light', 1),
                    const SizedBox(width: 10),
                    _themeCard('跟随系统', '随系统自动\n切换深浅色', 'system', 2),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 14),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('背景光效', style: ts(14.5, w: FontWeight.w600)),
                            const SizedBox(height: 2),
                            Text(
                              '页面背景的蓝青氛围渐变层',
                              style: ts(11.5, color: C.text2),
                            ),
                          ],
                        ),
                      ),
                      AppSwitch(
                        value: appState.ambient,
                        onChanged: (v) => appState.setAmbient(v),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 18),
        const SectionTitle('播放'),
        const SizedBox(height: 10),
        RiseIn(
          index: 2,
          child: _Entry(
            grad: const [Color(0xFF3B82F6), Color(0xFF22D3EE)],
            icon: '<path d="M4 21v-7M4 10V3M12 21v-9M12 8V3M20 21v-5M20 12V3M1.5 14h5M9.5 8h5M17.5 16h5"/>',
            title: '音质偏好',
            sub: '无损 · FLAC,建议 Wi-Fi 环境',
            onTap: () => go('audio-effects'),
          ),
        ),
        RiseIn(
          index: 3,
          child: _ToggleEntry(
            grad: const [Color(0xFF0EA5E9), Color(0xFF2563EB)],
            icon: '<path d="M3 12h4l2-7 4 14 2-7h6"/>',
            title: '淡入淡出',
            sub: '切歌时平滑过渡音量',
            name: '淡入淡出',
            initial: false,
          ),
        ),
        RiseIn(
          index: 4,
          child: _ToggleEntry(
            grad: const [Color(0xFF34D399), Color(0xFF0EA5E9)],
            icon: '<path d="M21 12a9 9 0 1 1-2.6-6.4L21 8"/><path d="M21 3v5h-5"/>',
            title: '自动换源',
            sub: '当前源播放失败时自动尝试其他平台',
            name: '自动换源',
            initial: true,
          ),
        ),
        const SizedBox(height: 18),
        const SectionTitle('下载与存储'),
        const SizedBox(height: 10),
        RiseIn(
          index: 5,
          child: _Entry(
            grad: const [Color(0xFF0EA5E9), Color(0xFF2563EB)],
            icon: '<path d="M12 3v12M6 11l6 6 6-6M4 21h16"/>',
            title: '存储与缓存',
            sub: '已用 2.1GB · 缓存上限 1GB',
            numSub: true,
            onTap: () => go('storage'),
          ),
        ),
        const SizedBox(height: 18),
        const SectionTitle('歌词'),
        const SizedBox(height: 10),
        RiseIn(
          index: 6,
          child: _Entry(
            grad: const [Color(0xFF38BDF8), Color(0xFF2563EB)],
            icon: '<path d="M4 6h16M4 12h10M4 18h14"/>',
            title: '悬浮歌词',
            sub: '桌面悬浮窗歌词样式与行为',
            onTap: () => go('floating-lyrics'),
          ),
        ),
        RiseIn(
          index: 7,
          child: _Entry(
            grad: const [Color(0xFF2563EB), Color(0xFF0EA5E9)],
            icon: '<path d="M7 8l10 8-5 4V4l5 4L7 16"/>',
            title: '蓝牙歌词',
            badge: 'dev',
            sub: '向车机等蓝牙设备同步歌词',
            onTap: () => go('bt-lyrics'),
          ),
        ),
        const SizedBox(height: 18),
        const SectionTitle('音源与插件'),
        const SizedBox(height: 10),
        RiseIn(
          index: 8,
          child: _Entry(
            grad: const [Color(0xFF3B82F6), Color(0xFF22D3EE)],
            icon: '<path d="M12 2v4M12 18v4M2 12h4M18 12h4"/><circle cx="12" cy="12" r="5"/>',
            title: '音源管理',
            badge: 'dev',
            sub: '内置 5 平台 · 自定义源 2/20',
            numSub: true,
            onTap: () => go('sources'),
          ),
        ),
        const SizedBox(height: 18),
        const SectionTitle('备份与同步'),
        const SizedBox(height: 10),
        RiseIn(
          index: 9,
          child: _Entry(
            grad: const [Color(0xFF34D399), Color(0xFF059669)],
            icon: '<path d="M21 12a9 9 0 1 1-2.6-6.4L21 8"/><path d="M21 3v5h-5"/>',
            title: '云同步',
            sub: '喜欢 · 歌单 · 队列 · 设置',
            onTap: () => go('cloud-sync'),
          ),
        ),
        RiseIn(
          index: 10,
          child: _Entry(
            grad: const [Color(0xFF60A5FA), Color(0xFF22D3EE)],
            icon: '<path d="M4 9a8 8 0 0 1 14.9-3M20 15a8 8 0 0 1-14.9 3"/><path d="M18 2v4h-4M6 22v-4h4"/>',
            title: 'LX 同步',
            badge: 'dev',
            sub: '与洛雪桌面端同步歌单',
            onTap: () => go('lx-sync'),
          ),
        ),
        const SizedBox(height: 18),
        const SectionTitle('导航与交互'),
        const SizedBox(height: 10),
        RiseIn(
          index: 11,
          child: _Entry(
            grad: const [Color(0xFF64748B), Color(0xFF334155)],
            icon: '<path d="M4 6h16M4 12h16M4 18h10"/>',
            title: '导航与交互',
            sub: '字号 / 导航方向 / 手势 / 预加载',
            onTap: () => go('nav-settings'),
          ),
        ),
        const SizedBox(height: 18),
        const SectionTitle('系统'),
        const SizedBox(height: 10),
        RiseIn(
          index: 12,
          child: _Entry(
            grad: const [Color(0xFFFBBF24), Color(0xFFF97316)],
            icon: '<path d="M12 3l7 3v5c0 4.5-3 8.5-7 10-4-1.5-7-5.5-7-10V6l7-3z"/>',
            title: '权限与后台运行',
            sub: '4 项权限 · 3 项已授权',
            numSub: true,
            onTap: () => go('system-access'),
          ),
        ),
        RiseIn(
          index: 13,
          child: _Entry(
            grad: const [Color(0xFF14B8A6), Color(0xFF0EA5E9)],
            icon: '<rect x="2" y="4" width="20" height="13" rx="2"/><path d="M8 21h8M12 17v4"/>',
            title: 'DLNA 投屏',
            badge: 'dev',
            sub: '投放到局域网电视与音箱',
            onTap: () => go('cast'),
          ),
        ),
        RiseIn(
          index: 14,
          child: _Entry(
            grad: const [Color(0xFF94A3B8), Color(0xFF475569)],
            icon: '<path d="M14.7 6.3a4 4 0 0 0-5.4 5.4L3 18l3 3 6.3-6.3a4 4 0 0 0 5.4-5.4L14 13l-3-3 3.7-3.7z"/>',
            title: '维护与诊断',
            sub: '错误日志 / 数据迁移 / 诊断信息',
            onTap: () => go('maintenance'),
          ),
        ),
        const SizedBox(height: 18),
        const SectionTitle('关于'),
        const SizedBox(height: 10),
        RiseIn(
          index: 15,
          child: _Entry(
            grad: const [Color(0xFF38BDF8), Color(0xFF2563EB)],
            icon: '<path d="M12 3l8 4.5v9L12 21l-8-4.5v-9L12 3z"/><path d="M12 12l8-4.5M12 12v9M12 12L4 7.5"/>',
            title: '检查更新与关于',
            sub: 'NovaMusic v1.4.2',
            numSub: true,
            onTap: () => go('update'),
          ),
        ),
      ],
    );
  }

  Widget _themeCard(String name, String desc, String mode, int i) {
    final active = appState.themeMode == mode;
    return Expanded(
      child: Pressable(
        onTap: () {
          appState.setTheme(mode);
          toast('已切换主题:$name');
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
          decoration: BoxDecoration(
            color: C.surface,
            borderRadius: BorderRadius.circular(kRadiusM),
            border: Border.all(
              color: active ? C.accent : C.surfaceBorder,
              width: 1.5,
            ),
            gradient: active
                ? const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0x1F3B82F6), Color(0x0D22D3EE)],
                  )
                : null,
            boxShadow: active
                ? [
                    BoxShadow(
                      color: C.accent.withValues(alpha: 0.18),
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
              Text(desc, style: ts(10.5, color: C.text2, height: 1.5)),
            ],
          ),
        ),
      ),
    );
  }
}

class _Entry extends StatelessWidget {
  final List<Color> grad;
  final String icon;
  final String title;
  final String sub;
  final bool numSub;
  final String? badge;
  final VoidCallback onTap;
  const _Entry({
    required this.grad,
    required this.icon,
    required this.title,
    required this.sub,
    this.numSub = false,
    this.badge,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: C.surface,
          borderRadius: BorderRadius.circular(kRadiusM),
          border: Border.all(color: C.surfaceBorder),
        ),
        child: Row(
          children: [
            EntryIcon(
              colors: grad,
              size: 42,
              radius: 12,
              child: AppSvg(icon, size: 19, color: Colors.white),
            ),
            const SizedBox(width: 13),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: ts(15, w: FontWeight.w600),
                        ),
                      ),
                      if (badge != null) ...[
                        const SizedBox(width: 7),
                        AppBadge('开发中', kind: badge!),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    sub,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: numSub
                        ? numTs(12, color: C.text2)
                        : ts(12, color: C.text2),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(left: 8),
              child: AppSvg(
                '<path d="M9 6l6 6-6 6"/>',
                size: 18,
                color: C.text2,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ToggleEntry extends StatefulWidget {
  final List<Color> grad;
  final String icon;
  final String title;
  final String sub;
  final String name;
  final bool initial;
  const _ToggleEntry({
    required this.grad,
    required this.icon,
    required this.title,
    required this.sub,
    required this.name,
    required this.initial,
  });

  @override
  State<_ToggleEntry> createState() => _ToggleEntryState();
}

class _ToggleEntryState extends State<_ToggleEntry> {
  late bool v = widget.initial;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: C.surface,
        borderRadius: BorderRadius.circular(kRadiusM),
        border: Border.all(color: C.surfaceBorder),
      ),
      child: Row(
        children: [
          EntryIcon(
            colors: widget.grad,
            size: 42,
            radius: 12,
            child: AppSvg(widget.icon, size: 19, color: Colors.white),
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(widget.title, style: ts(15, w: FontWeight.w600)),
                const SizedBox(height: 2),
                Text(widget.sub, style: ts(12, color: C.text2)),
              ],
            ),
          ),
          AppSwitch(
            value: v,
            onChanged: (nv) {
              setState(() => v = nv);
              toast('${widget.name} ${nv ? "已开启" : "已关闭"}');
            },
          ),
        ],
      ),
    );
  }
}
