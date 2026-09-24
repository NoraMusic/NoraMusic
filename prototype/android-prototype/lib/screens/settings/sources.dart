import 'package:flutter/material.dart';

import '../../state/app_state.dart';
import '../../theme/tokens.dart';
import '../../widgets/app_svg.dart';
import '../../widgets/common.dart';
import '../../widgets/toast.dart';
import 'settings_sheets.dart';

class SourcesScreen extends StatefulWidget {
  const SourcesScreen({super.key});

  @override
  State<SourcesScreen> createState() => _SourcesScreenState();
}

class _SourcesScreenState extends State<SourcesScreen> {
  bool _aggOn = true;
  bool _losslessOn = false;

  static const _plats = [
    ('聚合', 'all'),
    ('酷我', 'kw'),
    ('酷狗', 'kg'),
    ('QQ', 'tx'),
    ('网易', 'wy'),
    ('咪咕', 'mg'),
  ];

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
        SubPageTop('音源与插件'),
        RiseIn(
          index: 0,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
            decoration: BoxDecoration(
              color: C.accent.withValues(alpha: 0.09),
              borderRadius: BorderRadius.circular(kRadiusS),
              border: Border.all(color: C.accent.withValues(alpha: 0.28)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 1),
                  child: AppSvg(
                    '<circle cx="12" cy="12" r="9"/><path d="M12 8v5M12 16.5h.01"/>',
                    size: 15,
                    color: C.accent,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '自定义源基于洛雪 JS 协议,运行在受限沙箱中,仅暴露声明的桥接能力。',
                    style: ts(12, color: C.text2, height: 1.5),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        const SectionTitle('默认平台'),
        const SizedBox(height: 10),
        RiseIn(
          index: 1,
          child: CardBox(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '设置后,发现首页默认展示该平台的推荐歌单与榜单;仍可在发现页搜索框临时切换。',
                  style: ts(11.5, color: C.text2, height: 1.5),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [for (final p in _plats) _platChip(p.$1, p.$2)],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 18),
        const SectionTitle('内置平台'),
        const SizedBox(height: 10),
        RiseIn(
          index: 2,
          child: CardBox(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            child: Column(
              children: const [
                _PlatRow('酷我', 'kw · 搜索 / 歌单 / 排行 / 播放'),
                _PlatRow('酷狗', 'kg · 搜索 / 歌单 / 排行 / 播放'),
                _PlatRow('QQ', 'tx · 搜索 / 歌单 / 排行 / 播放'),
                _PlatRow('网易', 'wy · 搜索 / 歌单 / 排行 / 播放'),
                _PlatRow('咪咕', 'mg · 搜索 / 歌单 / 排行 / 播放', last: true),
              ],
            ),
          ),
        ),
        const SizedBox(height: 18),
        SectionTitle(
          '自定义源',
          trailing: Text('2/20', style: numTs(12, color: C.text2)),
        ),
        const SizedBox(height: 10),
        RiseIn(
          index: 3,
          child: _CustomSrcCard(
            grad: const [Color(0xFF3B82F6), Color(0xFF22D3EE)],
            title: '聚合音源·示例',
            active: true,
            sub: 'v1.2.0 · 状态:就绪',
            sw: _aggOn,
            onToggle: (v) => setState(() => _aggOn = v),
            caps: const ['搜索', '歌单', '排行', '无损'],
            actions: [
              _MiniBtn('日志', onTap: () => sheetSrcLog(context)),
              _MiniBtn(
                '更新 v1.3.0',
                color: C.warn,
                onTap: () => toast('已检查更新:聚合音源·示例'),
              ),
              _MiniBtn(
                '删除',
                color: C.danger,
                onTap: () => toast('删除自定义源为演示功能'),
              ),
            ],
          ),
        ),
        RiseIn(
          index: 4,
          child: _CustomSrcCard(
            grad: const [Color(0xFF0EA5E9), Color(0xFF34D399)],
            title: '无损专线·示例',
            active: false,
            sub: 'v0.9.4 · 状态:未激活',
            sw: _losslessOn,
            onToggle: (v) => setState(() => _losslessOn = v),
            caps: const ['搜索', '无损'],
            actions: [
              _MiniBtn('日志', onTap: () => sheetSrcLog(context)),
              _MiniBtn(
                '删除',
                color: C.danger,
                onTap: () => toast('删除自定义源为演示功能'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 4),
        RiseIn(
          index: 5,
          child: AppButton(
            '导入自定义源',
            icon: const AppSvg(
              '<path d="M12 5v14M5 12h14"/>',
              size: 15,
              color: Colors.white,
            ),
            onTap: () => sheetSrcImport(context),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Text(
            '最多可导入 20 个自定义源,当前已用 2 个',
            textAlign: TextAlign.center,
            style: ts(11.5, color: C.text2),
          ),
        ),
      ],
    );
  }

  Widget _platChip(String name, String id) {
    final active = appState.discoverSrc == id;
    return Pressable(
      onTap: () {
        appState.discoverSrc = id;
        appState.searchSrc = id;
        setState(() {});
        toast('默认平台:$name');
      },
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

class _PlatRow extends StatelessWidget {
  final String name;
  final String sub;
  final bool last;
  const _PlatRow(this.name, this.sub, {this.last = false});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 13),
      decoration: last
          ? null
          : BoxDecoration(
              border: Border(bottom: BorderSide(color: C.surfaceBorder)),
            ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name, style: ts(14.5, w: FontWeight.w600)),
                const SizedBox(height: 2),
                Text(sub, style: numTs(11.5, color: C.text2)),
              ],
            ),
          ),
          const AppBadge('正常', kind: 'ok'),
        ],
      ),
    );
  }
}

class _MiniBtn extends StatelessWidget {
  final String label;
  final Color? color;
  final VoidCallback onTap;
  const _MiniBtn(this.label, {this.color, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
        decoration: BoxDecoration(
          color: C.surface2,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          label,
          style: ts(11, w: FontWeight.w700, color: color ?? C.text),
        ),
      ),
    );
  }
}

class _CustomSrcCard extends StatelessWidget {
  final List<Color> grad;
  final String title;
  final bool active;
  final String sub;
  final bool sw;
  final ValueChanged<bool> onToggle;
  final List<String> caps;
  final List<_MiniBtn> actions;
  const _CustomSrcCard({
    required this.grad,
    required this.title,
    required this.active,
    required this.sub,
    required this.sw,
    required this.onToggle,
    required this.caps,
    required this.actions,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: C.surface,
        borderRadius: BorderRadius.circular(kRadiusM),
        border: Border.all(color: C.surfaceBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              EntryIcon(
                colors: grad,
                size: 38,
                radius: 11,
                child: const AppSvg(
                  '<path d="M12 2v4M12 18v4M2 12h4M18 12h4"/><circle cx="12" cy="12" r="5"/>',
                  size: 17,
                  color: Colors.white,
                ),
              ),
              const SizedBox(width: 10),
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
                        if (active) ...[
                          const SizedBox(width: 7),
                          const AppBadge('已激活', kind: 'ok'),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(sub, style: numTs(12, color: C.text2)),
                  ],
                ),
              ),
              AppSwitch(value: sw, onChanged: onToggle),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(top: 10, bottom: 10),
            child: Wrap(
              children: [
                for (final cap in caps)
                  Container(
                    margin: const EdgeInsets.only(right: 4, bottom: 2, top: 2),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: C.surface2,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(cap, style: ts(10, color: C.text2)),
                  ),
              ],
            ),
          ),
          Row(
            children: [
              for (var i = 0; i < actions.length; i++) ...[
                if (i > 0) const SizedBox(width: 8),
                actions[i],
              ],
            ],
          ),
        ],
      ),
    );
  }
}
