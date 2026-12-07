import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';
import 'package:noramusic/features/settings/presentation/settings_kit.dart';
import 'package:noramusic/features/settings/presentation/settings_state.dart';

/// 导航与交互设置页：紧凑分组卡片，承载首页左右滑动与全局字号。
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
      child: PanelCard(
        hoverable: false,
        padding: EdgeInsets.zero,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ToggleRow(
              title: '首页左右滑动',
              value: settings.homeSwipe,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 10,
              ),
              onChanged: notifier.setHomeSwipe,
            ),
            Divider(
              height: 1,
              indent: 16,
              endIndent: 16,
              color: t.colors.hairline,
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '全局字号',
                      style: t.typo.body.copyWith(
                        fontWeight: FontWeight.w500,
                        color: t.colors.textPrimary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  _CompactFontScaleSegment(
                    selected: selectedScale,
                    onChanged: notifier.setFontScale,
                  ),
                ],
              ),
            ),
          ],
        ),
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

/// 紧凑三档字号分段胶囊（小 / 标准 / 大），高度 32px，单行右对齐。
class _CompactFontScaleSegment extends StatelessWidget {
  const _CompactFontScaleSegment({
    required this.selected,
    required this.onChanged,
  });

  final double selected;
  final ValueChanged<double> onChanged;

  static const _options = [(0.92, '小'), (1.0, '标准'), (1.08, '大')];

  @override
  Widget build(BuildContext context) {
    final t = NoraTokens.of(context);
    final isDark = t.brightness == Brightness.dark;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: t.colors.surfaceSunken,
        borderRadius: t.shape.rPill,
        border: Border.all(color: t.colors.hairline, width: 0.8),
      ),
      child: Padding(
        padding: const EdgeInsets.all(3),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (value, label) in _options)
              Semantics(
                button: true,
                selected: selected == value,
                label: label,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: selected == value ? null : () => onChanged(value),
                  child: AnimatedContainer(
                    duration: MotionDurations.resolve(
                      context,
                      MotionDurations.micro,
                      reduced: Duration.zero,
                    ),
                    curve: Curves.easeOutCubic,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: selected == value
                          ? t.colors.accent.withValues(
                              alpha: isDark ? 0.86 : 0.92,
                            )
                          : Colors.transparent,
                      borderRadius: t.shape.rPill,
                    ),
                    child: Text(
                      label,
                      style: t.typo.caption.copyWith(
                        fontWeight: selected == value
                            ? FontWeight.w700
                            : FontWeight.w600,
                        color: selected == value
                            ? t.colors.textOnAccent
                            : t.colors.textSecondary,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
