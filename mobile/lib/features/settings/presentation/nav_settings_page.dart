import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/designsystem/nora_components.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';
import 'package:noramusic/features/settings/presentation/settings_kit.dart';
import 'package:noramusic/features/settings/presentation/settings_state.dart';

/// 导航与交互设置页,与原型 NavSettingsScreen 一致。
/// 开关与字号写 [settingsProvider](会话内持久)。
class NavSettingsPage extends ConsumerWidget {
  const NavSettingsPage({super.key, this.backFallback = '/settings'});

  final String backFallback;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final notifier = ref.read(settingsProvider.notifier);
    return SubPageScaffold(
      title: '导航与交互',
      backFallback: backFallback,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionTitle('交互'),
          const SizedBox(height: 10),
          PanelCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
            child: Column(
              children: [
                ToggleRow(
                  title: '首页左右滑动',
                  description: '在底部导航页面间手势切换',
                  value: settings.homeSwipe,
                  onChanged: notifier.setHomeSwipe,
                ),
                ToggleRow(
                  title: '键盘弹出时隐藏播放栏',
                  description: '输入时收起迷你播放器避免遮挡',
                  value: settings.hidePlayerBarOnKeyboard,
                  onChanged: notifier.setHidePlayerBarOnKeyboard,
                ),
                ToggleRow(
                  title: '页面预加载',
                  description: '提前加载相邻页面,切换更流畅',
                  value: settings.preloadPages,
                  onChanged: notifier.setPreloadPages,
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          const SectionTitle('导航方向'),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _NavCard(
                icon: Icons.dock_outlined,
                colors: const [Color(0xFF3B82F6), Color(0xFF22D3EE)],
                title: '底部导航',
                desc: '经典底部标签栏,单手可达',
                active: true,
                onTap: () {},
              ),
              const SizedBox(width: 10),
              _NavCard(
                icon: Icons.vertical_split_outlined,
                colors: const [Color(0xFF64748B), Color(0xFF334155)],
                title: '侧边导航',
                desc: '横屏/平板场景的侧边栏布局',
                badge: const NoraBadge('即将支持'),
                onTap: () {
                  ScaffoldMessenger.of(context)
                    ..hideCurrentSnackBar()
                    ..showSnackBar(
                      const SnackBar(content: Text('侧边导航即将支持')),
                    );
                },
              ),
            ],
          ),
          const SizedBox(height: 18),
          const SectionTitle('全局字号'),
          const SizedBox(height: 10),
          PanelCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ChipSelector<double>(
                  options: const [(0.92, '小'), (1.0, '标准'), (1.08, '大')],
                  selected: _fontScaleOption(settings.fontScale),
                  onChanged: notifier.setFontScale,
                ),
                const SizedBox(height: 10),
                Text(
                  '即时预览:调整后全局界面文字随之缩放(当前仅记录偏好,全局缩放 P2 接入)。',
                  style: TextStyle(fontSize: 11.5, color: tokens(context).colors.textSecondary),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          const SectionTitle('返回手势'),
          const SizedBox(height: 10),
          PanelCard(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '从屏幕左/右边缘向内滑动返回上一级',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: tokens(context).colors.textPrimary,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '遵循系统返回手势;全屏播放页向下收起,详情页左滑返回。返回栈按访问顺序逐层回退。',
                  style: TextStyle(
                    fontSize: 12,
                    color: tokens(context).colors.textSecondary,
                    height: 1.6,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static NoraThemeTokens tokens(BuildContext context) =>
      Theme.of(context).extension<NoraThemeTokens>()!;

  static double _fontScaleOption(double fontScale) {
    if (fontScale < 1.0) return 0.92;
    if (fontScale > 1.0) return 1.08;
    return 1.0;
  }
}

/// 导航方向卡:选中为 accent 1.5px 边框 + 阴影;
/// 未支持项带 plan 徽章「即将支持」。
class _NavCard extends StatelessWidget {
  const _NavCard({
    required this.icon,
    required this.colors,
    required this.title,
    required this.desc,
    required this.onTap,
    this.active = false,
    this.badge,
  });

  final IconData icon;
  final List<Color> colors;
  final String title;
  final String desc;
  final VoidCallback onTap;
  final bool active;
  final Widget? badge;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    return Expanded(
      child: Semantics(
        button: true,
        selected: active,
        label: title,
        child: GestureDetector(
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: tokens.colors.surface,
              borderRadius: BorderRadius.circular(tokens.shape.md),
              border: Border.all(
                color: active ? tokens.colors.accent : tokens.colors.hairline,
                width: 1.5,
              ),
              boxShadow: active
                  ? [
                      BoxShadow(
                        color: tokens.colors.accent.withValues(alpha: 0.16),
                        blurRadius: 16,
                        offset: const Offset(0, 5),
                      ),
                    ]
                  : null,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                GradientIcon(
                  colors: colors,
                  size: 38,
                  radius: 11,
                  child: Icon(icon, size: 17, color: Colors.white),
                ),
                const SizedBox(height: 9),
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: tokens.colors.textPrimary,
                        ),
                      ),
                    ),
                    if (badge != null) ...[const SizedBox(width: 6), badge!],
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  desc,
                  style: TextStyle(
                    fontSize: 11,
                    color: tokens.colors.textSecondary,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
