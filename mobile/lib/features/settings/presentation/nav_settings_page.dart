import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/designsystem/nora_components.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';
import 'package:noramusic/features/settings/presentation/settings_kit.dart';
import 'package:noramusic/features/settings/presentation/settings_state.dart';

/// 导航与交互设置页,与原型 NavSettingsScreen 一致。
/// 开关与字号写 [settingsProvider](会话内持久)。
class NavSettingsPage extends ConsumerWidget {
  /// 创建导航与交互设置页。
  const NavSettingsPage({super.key, this.backFallback = '/settings'});

  /// 返回栈为空时的兜底路由。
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
                  title: '页面预加载',
                  description: '提前加载相邻页面,切换更流畅',
                  value: settings.preloadPages,
                  onChanged: notifier.setPreloadPages,
                ),
              ],
            ),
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
                  style: TextStyle(
                    fontSize: 11.5,
                    color: tokens(context).colors.textSecondary,
                  ),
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

  /// 读取当前主题的 Nora token 扩展。
  static NoraThemeTokens tokens(BuildContext context) =>
      Theme.of(context).extension<NoraThemeTokens>()!;

  /// 把任意字号缩放值归到最近的预设档位(小 / 标准 / 大)。
  static double _fontScaleOption(double fontScale) {
    if (fontScale < 1.0) return 0.92;
    if (fontScale > 1.0) return 1.08;
    return 1.0;
  }
}
