import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/app/theme_mode_controller.dart';
import 'package:noramusic/designsystem/nora_components.dart';
import 'package:noramusic/designsystem/nora_theme.dart';
import 'package:noramusic/features/settings/presentation/settings_kit.dart';
import 'package:noramusic/features/settings/presentation/settings_state.dart';

/// 设置首页,与原型 SettingsScreen 一致。
/// 主题模式写 [themeModeProvider],开关写 [settingsProvider](会话内持久)。
class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key, this.backFallback = '/profile'});

  final String backFallback;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final themeMode = ref.watch(themeModeProvider);
    return SubPageScaffold(
      title: '设置',
      backFallback: backFallback,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _FakeSearchBox(),
          const SizedBox(height: 18),
          const SectionTitle('外观与主题'),
          const SizedBox(height: 10),
          PanelCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const _CardLabel('主题模式'),
                const SizedBox(height: 10),
                Row(
                  children: [
                    _ThemeCard(
                      name: '深色',
                      desc: '暗色背景\n夜间护眼',
                      active: themeMode == ThemeMode.dark,
                      onTap: () => ref
                          .read(themeModeProvider.notifier)
                          .setMode(ThemeMode.dark),
                    ),
                    const SizedBox(width: 10),
                    _ThemeCard(
                      name: '浅色',
                      desc: '明亮背景\n日间清晰',
                      active: themeMode == ThemeMode.light,
                      onTap: () => ref
                          .read(themeModeProvider.notifier)
                          .setMode(ThemeMode.light),
                    ),
                    const SizedBox(width: 10),
                    _ThemeCard(
                      name: '跟随系统',
                      desc: '随系统自动\n切换深浅色',
                      active: themeMode == ThemeMode.system,
                      onTap: () => ref
                          .read(themeModeProvider.notifier)
                          .setMode(ThemeMode.system),
                    ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: ToggleRow(
                    title: '背景光效',
                    description: '页面背景的蓝青氛围渐变层',
                    value: settings.ambientEffects,
                    onChanged: (v) =>
                        ref.read(settingsProvider.notifier).setAmbientEffects(v),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          const SectionTitle('播放'),
          const SizedBox(height: 10),
          EntryRow(
            icon: Icons.equalizer,
            colors: const [Color(0xFF3B82F6), Color(0xFF22D3EE)],
            title: '音质偏好',
            subtitle: '无损 · FLAC,建议 Wi-Fi 环境',
            onTap: () => context.push('/settings/effects'),
          ),
          PanelCard(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
            child: Column(
              children: [
                ToggleRow(
                  title: '淡入淡出',
                  description: '切歌时平滑过渡音量',
                  value: settings.crossfade,
                  onChanged: (v) =>
                      ref.read(settingsProvider.notifier).setCrossfade(v),
                ),
                ToggleRow(
                  title: '自动换源',
                  description: '当前源播放失败时自动尝试其他平台 · 仅在播放失败时生效',
                  value: settings.autoSourceSwitchEnabled,
                  onChanged: (v) => ref
                      .read(settingsProvider.notifier)
                      .setAutoSourceSwitchEnabled(v),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          const SectionTitle('下载与存储'),
          const SizedBox(height: 10),
          EntryRow(
            icon: Icons.download_rounded,
            title: '存储与缓存',
            subtitle: '查看缓存占用与清理',
            onTap: () => context.push('/settings/storage'),
          ),
          const SizedBox(height: 8),
          const SectionTitle('歌词'),
          const SizedBox(height: 10),
          EntryRow(
            icon: Icons.lyrics_outlined,
            colors: const [Color(0xFF38BDF8), Color(0xFF2563EB)],
            title: '悬浮歌词',
            subtitle: '桌面悬浮窗歌词样式与行为',
            onTap: () => context.push('/settings/floating-lyrics'),
          ),
          EntryRow(
            icon: Icons.bluetooth,
            colors: const [Color(0xFF2563EB), Color(0xFF0EA5E9)],
            title: '蓝牙歌词',
            badge: const NoraBadge('开发中', kind: NoraBadgeKind.dev),
            subtitle: '向车机等蓝牙设备同步歌词',
            onTap: () => context.push('/settings/bluetooth-lyrics'),
          ),
          const SizedBox(height: 8),
          const SectionTitle('音源与插件'),
          const SizedBox(height: 10),
          EntryRow(
            icon: Icons.settings_input_antenna,
            colors: const [Color(0xFF3B82F6), Color(0xFF22D3EE)],
            title: '音源管理',
            badge: const NoraBadge('开发中', kind: NoraBadgeKind.dev),
            subtitle: '内置 5 平台 · 自定义源',
            onTap: () => context.push('/settings/sources'),
          ),
          const SizedBox(height: 8),
          const SectionTitle('备份与同步'),
          const SizedBox(height: 10),
          EntryRow(
            icon: Icons.cloud_sync_outlined,
            colors: const [Color(0xFF34D399), Color(0xFF059669)],
            title: '云同步',
            subtitle: '喜欢 · 歌单 · 队列 · 设置',
            onTap: () => context.push('/account/sync'),
          ),
          EntryRow(
            icon: Icons.sync,
            colors: const [Color(0xFF60A5FA), Color(0xFF22D3EE)],
            title: 'LX 同步',
            badge: const NoraBadge('开发中', kind: NoraBadgeKind.dev),
            subtitle: '与洛雪桌面端同步歌单',
            onTap: () => context.push('/settings/lx-sync'),
          ),
          const SizedBox(height: 8),
          const SectionTitle('导航与交互'),
          const SizedBox(height: 10),
          EntryRow(
            icon: Icons.tune,
            colors: const [Color(0xFF64748B), Color(0xFF334155)],
            title: '导航与交互',
            subtitle: '字号 / 导航方向 / 手势 / 预加载',
            onTap: () => context.push('/settings/navigation'),
          ),
          const SizedBox(height: 8),
          const SectionTitle('系统'),
          const SizedBox(height: 10),
          EntryRow(
            icon: Icons.shield_outlined,
            colors: const [Color(0xFFFBBF24), Color(0xFFF97316)],
            title: '权限与后台运行',
            subtitle: '通知 / 悬浮窗 / 后台 / 存储',
            onTap: () => context.push('/settings/permissions'),
          ),
          EntryRow(
            icon: Icons.cast,
            colors: const [Color(0xFF14B8A6), Color(0xFF0EA5E9)],
            title: 'DLNA 投屏',
            badge: const NoraBadge('开发中', kind: NoraBadgeKind.dev),
            subtitle: '投放到局域网电视与音箱',
            onTap: () => context.push('/cast'),
          ),
          EntryRow(
            icon: Icons.build_outlined,
            colors: const [Color(0xFF94A3B8), Color(0xFF475569)],
            title: '维护与诊断',
            subtitle: '错误日志 / 数据迁移 / 诊断信息',
            onTap: () => context.push('/settings/maintenance'),
          ),
          const SizedBox(height: 8),
          const SectionTitle('关于'),
          const SizedBox(height: 10),
          EntryRow(
            icon: Icons.system_update_alt_outlined,
            colors: const [Color(0xFF38BDF8), Color(0xFF2563EB)],
            title: '检查更新与关于',
            subtitle: 'NoraMusic',
            onTap: () => context.push('/settings/update'),
          ),
        ],
      ),
    );
  }
}

/// 假搜索框:点击进入设置搜索页。
class _FakeSearchBox extends StatelessWidget {
  const _FakeSearchBox();

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    return Semantics(
      button: true,
      label: '搜索设置项',
      child: InkWell(
        onTap: () => context.push('/settings/search'),
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 12),
          decoration: BoxDecoration(
            color: ext.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: ext.border),
            boxShadow: NoraColors.cardShadow,
          ),
          child: Row(
            children: [
              Icon(Icons.search, size: 17, color: ext.textSecondary),
              const SizedBox(width: 10),
              Text(
                '搜索设置项…',
                style: TextStyle(fontSize: 14, color: ext.textSecondary),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CardLabel extends StatelessWidget {
  const _CardLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    return Text(
      text,
      style: TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: ext.textPrimary,
      ),
    );
  }
}

/// 主题模式卡:选中时 accent 1.5px 边框 + 淡渐变底 + 阴影。
class _ThemeCard extends StatelessWidget {
  const _ThemeCard({
    required this.name,
    required this.desc,
    required this.active,
    required this.onTap,
  });

  final String name;
  final String desc;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    return Expanded(
      child: Semantics(
        button: true,
        selected: active,
        label: name,
        child: GestureDetector(
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
            decoration: BoxDecoration(
              gradient: active
                  ? LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        ext.accent.withValues(alpha: 0.12),
                        ext.accentSecondary.withValues(alpha: 0.05),
                      ],
                    )
                  : null,
              color: active ? null : ext.surface,
              borderRadius: NoraRadii.medium,
              border: Border.all(
                color: active ? ext.accent : ext.border,
                width: 1.5,
              ),
              boxShadow: active
                  ? [
                      BoxShadow(
                        color: ext.accent.withValues(alpha: 0.18),
                        blurRadius: 18,
                        offset: const Offset(0, 6),
                      ),
                    ]
                  : null,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: ext.textPrimary,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  desc,
                  style: TextStyle(
                    fontSize: 10.5,
                    color: ext.textSecondary,
                    height: 1.5,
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
