import 'package:flutter/material.dart';

import '../../core/router.dart';
import '../../state/app_state.dart';
import '../../theme/tokens.dart';
import '../../widgets/app_svg.dart';
import '../../widgets/common.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  @override
  void initState() {
    super.initState();
    appState.addListener(_onState);
  }

  void _onState() => setState(() {});

  @override
  void dispose() {
    appState.removeListener(_onState);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final loggedIn = appState.loggedIn;
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 190),
      children: [
        PageHead(
          '我的',
          sub: '账号、统计与应用设置',
          trailing: IconBtn(
            icon: AppSvg(
              '<circle cx="12" cy="12" r="3"/><path d="M19.4 15a1.7 1.7 0 0 0 .3 1.9l.1.1a2 2 0 1 1-2.8 2.8l-.1-.1a1.7 1.7 0 0 0-1.9-.3 1.7 1.7 0 0 0-1 1.5V21a2 2 0 1 1-4 0v-.1a1.7 1.7 0 0 0-1-1.6 1.7 1.7 0 0 0-1.9.3l-.1.1a2 2 0 1 1-2.8-2.8l.1-.1a1.7 1.7 0 0 0 .3-1.9 1.7 1.7 0 0 0-1.5-1H3a2 2 0 1 1 0-4h.1a1.7 1.7 0 0 0 1.6-1 1.7 1.7 0 0 0-.3-1.9l-.1-.1a2 2 0 1 1 2.8-2.8l.1.1a1.7 1.7 0 0 0 1.9.3h.1a1.7 1.7 0 0 0 1-1.5V3a2 2 0 1 1 4 0v.1a1.7 1.7 0 0 0 1 1.5h.1a1.7 1.7 0 0 0 1.9-.3l.1-.1a2 2 0 1 1 2.8 2.8l-.1.1a1.7 1.7 0 0 0-.3 1.9v.1a1.7 1.7 0 0 0 1.5 1H21a2 2 0 1 1 0 4h-.1a1.7 1.7 0 0 0-1.5 1z"/>',
              size: 18,
              color: C.text,
            ),
            onTap: () => go('settings'),
          ),
        ),
        // 账号卡
        Pressable(
          onTap: () => go('account'),
          child: Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: C.surface,
              borderRadius: BorderRadius.circular(kRadiusL),
              border: Border.all(color: C.surfaceBorder),
            ),
            child: Row(
              children: [
                Container(
                  width: 56,
                  height: 56,
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      colors: [Color(0xFF3B82F6), Color(0xFF22D3EE)],
                    ),
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    loggedIn ? '乐' : 'N',
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            loggedIn ? '乐小星' : '未登录',
                            style: ts(15, w: FontWeight.w600),
                          ),
                          const SizedBox(width: 7),
                          const AppBadge('即将支持'),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        loggedIn ? '签名 · 在音乐里躲一躲。' : '登录后同步收藏与歌单',
                        style: ts(12, color: C.text2),
                      ),
                    ],
                  ),
                ),
                if (!loggedIn)
                  AppButton(
                    '登录',
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 9,
                    ),
                    fontSize: 13,
                    onTap: () => go('account'),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 24),
        const SectionTitle('本周听歌'),
        const SizedBox(height: 12),
        SizedBox(
          height: 122,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.all(2),
            children: const [
              _StatCard('12.5h', '听歌时长', '↑ 比上周 +18%'),
              _StatCard('217', '播放次数', '↑ 比上周 +9%'),
              _StatCard('43', '收藏新增', '↑ 比上周 +6%'),
              _StatCard('6', '活跃天数', '↑ 连续 6 天'),
            ],
          ),
        ),
        const SizedBox(height: 24),
        const SectionTitle('功能'),
        const SizedBox(height: 12),
        GridView.count(
          crossAxisCount: 3,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: 1.0,
          children: [
            RiseIn(
              index: 0,
              child: _FuncItem(
                colors: const [Color(0xFF64748B), Color(0xFF334155)],
                icon: '<circle cx="12" cy="12" r="3"/><path d="M12 2v3M12 19v3M2 12h3M19 12h3M4.9 4.9l2.1 2.1M17 17l2.1 2.1M4.9 19.1L7 17M17 7l2.1-2.1"/>',
                label: '设置',
                onTap: () => go('settings'),
              ),
            ),
            RiseIn(
              index: 1,
              child: _FuncItem(
                colors: const [Color(0xFF3B82F6), Color(0xFF22D3EE)],
                icon: '<path d="M12 2v4M12 18v4M2 12h4M18 12h4"/><circle cx="12" cy="12" r="5"/>',
                label: '音源管理',
                badge: const AppBadge('开发中', kind: 'dev'),
                onTap: () => go('sources'),
              ),
            ),
            RiseIn(
              index: 2,
              child: _FuncItem(
                colors: const [Color(0xFF0EA5E9), Color(0xFF2563EB)],
                icon: '<path d="M12 3v12M6 11l6 6 6-6M4 21h16"/>',
                label: '下载',
                onTap: () => go('downloads'),
              ),
            ),
            RiseIn(
              index: 3,
              child: _FuncItem(
                colors: const [Color(0xFFF59E0B), Color(0xFFEF4444)],
                icon: '<path d="M12 15a3 3 0 0 0 3-3V6a3 3 0 1 0-6 0v6a3 3 0 0 0 3 3z"/><path d="M19 10v2a7 7 0 0 1-14 0v-2M12 19v3"/>',
                label: '听歌识曲',
                badge: const AppBadge('暂不可用', kind: 'blocked'),
                onTap: () => go('recognition'),
              ),
            ),
            RiseIn(
              index: 4,
              child: _FuncItem(
                colors: const [Color(0xFF34D399), Color(0xFF059669)],
                icon: '<path d="M21 12a9 9 0 1 1-2.6-6.4L21 8"/><path d="M21 3v5h-5"/>',
                label: '云同步',
                badge: const AppBadge('开发中', kind: 'dev'),
                onTap: () => go('cloud-sync'),
              ),
            ),
            RiseIn(
              index: 5,
              child: _FuncItem(
                colors: null,
                icon: '<path d="M12 3l1.9 5.1L19 10l-5.1 1.9L12 17l-1.9-5.1L5 10l5.1-1.9L12 3z"/><path d="M19 15l.9 2.1L22 18l-2.1.9L19 21l-.9-2.1L16 18l2.1-.9L19 15z"/>',
                label: 'AI 助手',
                badge: const AppBadge('即将支持'),
                onTap: () => go('assistant'),
              ),
            ),
            RiseIn(
              index: 6,
              child: _FuncItem(
                colors: const [Color(0xFF14B8A6), Color(0xFF0EA5E9)],
                icon: '<rect x="2" y="4" width="20" height="13" rx="2"/><path d="M8 21h8M12 17v4"/>',
                label: '投屏',
                badge: const AppBadge('即将支持'),
                onTap: () => go('cast'),
              ),
            ),
            RiseIn(
              index: 7,
              child: _FuncItem(
                colors: const [Color(0xFF38BDF8), Color(0xFF2563EB)],
                icon: '<path d="M12 3l8 4.5v9L12 21l-8-4.5v-9L12 3z"/><path d="M12 12l8-4.5M12 12v9M12 12L4 7.5"/>',
                label: '检查更新',
                onTap: () => go('update'),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _StatCard extends StatelessWidget {
  final String num, label, trend;
  const _StatCard(this.num, this.label, this.trend);

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 150,
      margin: const EdgeInsets.only(right: 12),
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: C.surface,
        borderRadius: BorderRadius.circular(kRadiusM),
        border: Border.all(color: C.surfaceBorder),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(num, style: numTs(22, w: FontWeight.w800)),
          const SizedBox(height: 4),
          Text(label, style: ts(12, color: C.text2)),
          const SizedBox(height: 4),
          Text(
            trend,
            style: numTs(10.5, w: FontWeight.w500, color: C.accent),
          ),
        ],
      ),
    );
  }
}

class _FuncItem extends StatelessWidget {
  final List<Color>? colors; // null = 主题强调色渐变
  final String icon;
  final String label;
  final Widget? badge;
  final VoidCallback onTap;
  const _FuncItem({
    this.colors,
    required this.icon,
    required this.label,
    this.badge,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap,
      child: Stack(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(8, 13, 8, 10),
            decoration: BoxDecoration(
              color: C.surface,
              borderRadius: BorderRadius.circular(kRadiusM),
              border: Border.all(color: C.surfaceBorder),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                EntryIcon(
                  colors: colors ?? [C.accent, C.accent2],
                  size: 40,
                  radius: 13,
                  child: AppSvg(icon, size: 19, color: Colors.white),
                ),
                const SizedBox(height: 8),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: ts(12, w: FontWeight.w600),
                ),
              ],
            ),
          ),
          if (badge != null)
            Positioned(
              top: 7,
              right: 7,
              child: Transform.scale(scale: 0.86, child: badge),
            ),
        ],
      ),
    );
  }
}
