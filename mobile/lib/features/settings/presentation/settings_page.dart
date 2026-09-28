import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/designsystem/nora_components.dart';
import 'package:noramusic/designsystem/nora_theme.dart';
import 'package:noramusic/features/settings/presentation/settings_kit.dart';
import 'package:noramusic/features/settings/presentation/settings_state.dart';
import 'package:noramusic/theme/theme_controller.dart';

/// 设置首页,与原型 SettingsScreen 一致。
///
/// 主题相关的编辑动作**不在这一页** —— 这里是入口,点进 `/settings/theme`
/// 才是主题商店。旧版本在这一页内嵌了「深色/浅色/跟随系统」三张卡,那是
/// 调色板换肤时代的产物:本期只有一套浅色 token,「模式」已无从谈起。
class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key, this.backFallback = '/profile'});

  final String backFallback;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    // 只读名字,用来给入口行做副标题 —— 让用户不进子页也知道当前用的是哪套。
    final activeThemeName = ref.watch(activeThemeProvider).name;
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
          EntryRow(
            icon: Icons.palette_outlined,
            title: '主题设置',
            subtitle: '当前：$activeThemeName',
            onTap: () => context.push('/settings/theme'),
          ),
          PanelCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
            child: ToggleRow(
              title: '背景光效',
              description: '页面背景的氛围层',
              value: settings.ambientEffects,
              onChanged: (v) =>
                  ref.read(settingsProvider.notifier).setAmbientEffects(v),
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
                  description: '当前平台失败时尝试其他平台',
                  value: settings.autoSourceSwitchEnabled,
                  enabled: !settings.savingPlaybackSettings,
                  onChanged: (v) => ref
                      .read(settingsProvider.notifier)
                      .setAutoSourceSwitchEnabled(v),
                ),
                ToggleRow(
                  title: '失败继续下一首',
                  value: settings.skipOnPlaybackFailure,
                  enabled: !settings.savingPlaybackSettings,
                  onChanged: ref
                      .read(settingsProvider.notifier)
                      .setSkipOnPlaybackFailure,
                ),
                if (settings.playbackSettingsError case final message?)
                  NoticeBar(kind: NoticeBarKind.warn, text: message),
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
          EntryRow(
            icon: Icons.system_update_alt_outlined,
            colors: const [Color(0xFF38BDF8), Color(0xFF2563EB)],
            title: '检查更新',
            subtitle: '检查并安装最新版本',
            onTap: () => context.push('/settings/update'),
          ),
          const SizedBox(height: 8),
          const SectionTitle('关于'),
          const SizedBox(height: 10),
          EntryRow(
            icon: Icons.system_update_alt_outlined,
            colors: const [Color(0xFF38BDF8), Color(0xFF2563EB)],
            title: '关于',
            subtitle: 'NoraMusic',
            onTap: () => context.push('/settings/about'),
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
