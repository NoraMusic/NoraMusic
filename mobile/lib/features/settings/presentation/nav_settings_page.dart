import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/designsystem/nora_buttons.dart';
import 'package:noramusic/designsystem/nora_components.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';
import 'package:noramusic/features/settings/presentation/settings_kit.dart';
import 'package:noramusic/features/settings/presentation/settings_state.dart';

/// 导航与交互设置页。
/// 开关与字号写 [settingsProvider](会话内持久)。
class NavSettingsPage extends ConsumerWidget {
  /// 创建导航与交互设置页。
  const NavSettingsPage({super.key, this.backFallback = '/settings'});

  /// 返回栈为空时的兜底路由。
  final String backFallback;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = tokens(context);
    final settings = ref.watch(settingsProvider);
    final notifier = ref.read(settingsProvider.notifier);
    final selectedScale = _fontScaleOption(settings.fontScale);

    return SubPageScaffold(
      title: '导航与交互',
      backFallback: backFallback,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SectionTitle('交互'),
          SizedBox(height: t.space.sm),
          PanelCard(
            padding: EdgeInsets.symmetric(
              horizontal: t.space.lg,
              vertical: t.space.xs,
            ),
            child: ToggleRow(
              title: '首页左右滑动',
              value: settings.homeSwipe,
              onChanged: notifier.setHomeSwipe,
            ),
          ),
          SizedBox(height: t.space.lg),
          const SectionTitle('全局字号'),
          SizedBox(height: t.space.sm),
          PanelCard(
            padding: EdgeInsets.all(t.space.md),
            child: Row(
              children: [
                for (final (index, option) in const [
                  (0.92, '小'),
                  (1.0, '标准'),
                  (1.08, '大'),
                ].indexed) ...[
                  if (index > 0) SizedBox(width: t.space.sm),
                  Expanded(
                    child: NoraGlassPillButton(
                      label: option.$2,
                      selected: selectedScale == option.$1,
                      fullWidth: true,
                      lite: true,
                      enableBlur: false,
                      height: 38,
                      padding: EdgeInsets.zero,
                      textStyle: t.typo.caption.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                      onTap: () => notifier.setFontScale(option.$1),
                    ),
                  ),
                ],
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
