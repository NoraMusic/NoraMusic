import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/designsystem/glass/nora_liquid_glass.dart';
import 'package:noramusic/designsystem/nora_sheet.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';
import 'package:noramusic/features/settings/presentation/settings_kit.dart';
import 'package:noramusic/features/settings/presentation/settings_state.dart';
import 'package:noramusic/features/settings/presentation/startup_playback_toggle.dart';
import 'package:noramusic/features/agent/application/agent_settings.dart';
import 'package:noramusic/theme/theme_controller.dart';

/// 设置首页,与原型 SettingsScreen 一致。
///
/// 主题相关的编辑动作**不在这一页** —— 这里是入口,点进 `/settings/theme`
/// 才是主题商店。旧版本在这一页内嵌了「深色/浅色/跟随系统」三张卡,那是
/// 调色板换肤时代的产物:本期只有一套浅色 token,「模式」已无从谈起。
class SettingsPage extends ConsumerWidget {
  /// 创建设置首页。
  const SettingsPage({super.key, this.backFallback = '/profile'});

  /// 返回栈为空时的兜底路由。
  final String backFallback;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final agent = ref.watch(agentSettingsProvider);
    // 只读名字,用来给入口行做副标题 —— 让用户不进子页也知道当前用的是哪套。
    final activeThemeName = ref.watch(activeThemeProvider).name;
    return SubPageScaffold(
      title: '设置',
      backFallback: backFallback,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _FakeSearchBox(),
          const SizedBox(height: 14),
          SettingsGroupCard(
            children: [
              EntryRow(
                inGroup: true,
                icon: Icons.cloud_upload_outlined,
                colors: const [Color(0xFF0EA5E9), Color(0xFF38BDF8)],
                title: 'NAS 备份',
                subtitle: '局域网音乐备份与自动备份',
                onTap: () => context.push('/settings/nas-backup'),
              ),
            ],
          ),
          const SettingsSectionHeader('外观与主题'),
          SettingsGroupCard(
            children: [
              EntryRow(
                inGroup: true,
                icon: Icons.palette_outlined,
                title: '主题设置',
                subtitle: '当前：$activeThemeName',
                onTap: () => context.push('/settings/theme'),
              ),
              EntryRow(
                inGroup: true,
                icon: Icons.notifications_none_rounded,
                colors: const [Color(0xFFF59E0B), Color(0xFFF97316)],
                title: '通知设置',
                subtitle: '管理推送通知',
                onTap: () => context.push('/settings/notifications'),
              ),
            ],
          ),
          const SettingsSectionHeader('播放'),
          SettingsGroupCard(
            dividerIndent: 14,
            children: [
              EntryRow(
                inGroup: true,
                icon: Icons.equalizer_rounded,
                colors: const [Color(0xFF3B82F6), Color(0xFF22D3EE)],
                title: '最高音质',
                subtitle: '播放与下载音质上限',
                onTap: () => context.push('/settings/effects'),
              ),
              EntryRow(
                inGroup: true,
                icon: Icons.podcasts_rounded,
                colors: const [Color(0xFF8B5CF6), Color(0xFFA855F7)],
                title: '音源管理',
                subtitle: '内置平台 · 自定义源',
                onTap: () => context.push('/settings/sources'),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 14),
                child: StartupPlaybackToggle(),
              ),
              ToggleRow(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                title: '淡入淡出',
                description: '切歌时平滑过渡音量',
                value: settings.crossfade,
                onChanged: (v) =>
                    ref.read(settingsProvider.notifier).setCrossfade(v),
              ),
              ToggleRow(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                title: '自动换源',
                description: '当前平台失败时尝试其他平台',
                value: settings.autoSourceSwitchEnabled,
                enabled: !settings.savingPlaybackSettings,
                onChanged: (v) => ref
                    .read(settingsProvider.notifier)
                    .setAutoSourceSwitchEnabled(v),
              ),
              ToggleRow(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                title: '失败继续下一首',
                value: settings.skipOnPlaybackFailure,
                enabled: !settings.savingPlaybackSettings,
                onChanged: ref
                    .read(settingsProvider.notifier)
                    .setSkipOnPlaybackFailure,
              ),
            ],
          ),
          if (settings.playbackSettingsError case final message?)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: NoticeBar(kind: NoticeBarKind.warn, text: message),
            ),
          const SettingsSectionHeader('下载与存储'),
          SettingsGroupCard(
            children: [
              EntryRow(
                inGroup: true,
                icon: Icons.download_for_offline_outlined,
                colors: const [Color(0xFF10B981), Color(0xFF34D399)],
                title: '下载管理',
                subtitle: '查看下载任务与进度',
                onTap: () => context.push('/library/downloads'),
              ),
              EntryRow(
                inGroup: true,
                icon: Icons.pie_chart_outline_rounded,
                colors: const [Color(0xFF06B6D4), Color(0xFF0EA5E9)],
                title: '存储与缓存',
                subtitle: '查看缓存占用与清理',
                onTap: () => context.push('/settings/storage'),
              ),
            ],
          ),
          const SettingsSectionHeader('导航与交互'),
          SettingsGroupCard(
            children: [
              EntryRow(
                inGroup: true,
                icon: Icons.tune_rounded,
                colors: const [Color(0xFF6366F1), Color(0xFF4F46E5)],
                title: '导航与交互',
                subtitle: '字号 / 手势 / 预加载',
                onTap: () => context.push('/settings/navigation'),
              ),
            ],
          ),
          const SettingsSectionHeader('系统'),
          SettingsGroupCard(
            children: [
              EntryRow(
                inGroup: true,
                icon: Icons.shield_outlined,
                colors: const [Color(0xFFF59E0B), Color(0xFFF97316)],
                title: '权限与后台运行',
                subtitle: '通知 / 悬浮窗 / 后台 / 存储',
                onTap: () => context.push('/settings/permissions'),
              ),
              EntryRow(
                inGroup: true,
                icon: Icons.build_outlined,
                colors: const [Color(0xFF64748B), Color(0xFF475569)],
                title: '维护与诊断',
                subtitle: '错误日志 / 数据迁移 / 诊断信息',
                onTap: () => context.push('/settings/maintenance'),
              ),
            ],
          ),
          const SettingsSectionHeader('智能助手'),
          SettingsGroupCard(
            dividerIndent: 14,
            children: [
              ToggleRow(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                title: 'Agent 助手',
                description: agent.ready ? '已配置，可在应用左侧打开' : '配置模型后，在应用左侧打开音乐助手',
                value: agent.settings.enabled,
                enabled: !agent.saving,
                onChanged: (value) => _toggleAgent(context, ref, value),
              ),
              EntryRow(
                inGroup: true,
                icon: Icons.auto_awesome_outlined,
                colors: const [Color(0xFFEC4899), Color(0xFFF43F5E)],
                title: 'Agent 配置',
                subtitle: agent.ready
                    ? '模型：${agent.settings.model}'
                    : '设置模型地址和 API Key',
                onTap: () => context.push('/settings/agent'),
              ),
            ],
          ),
          const SettingsSectionHeader('关于'),
          SettingsGroupCard(
            children: [
              EntryRow(
                inGroup: true,
                icon: Icons.info_outline_rounded,
                colors: const [Color(0xFF3B82F6), Color(0xFF2563EB)],
                title: '关于',
                subtitle: 'NoraMusic',
                onTap: () => context.push('/settings/about'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// 切换 Agent 助手:关闭直接生效;开启前先弹窗说明数据外发范围,
  /// 开启后若模型配置不完整则提示补全。
  Future<void> _toggleAgent(
    BuildContext context,
    WidgetRef ref,
    bool value,
  ) async {
    if (!value) {
      await ref.read(agentSettingsProvider.notifier).setEnabled(false);
      return;
    }
    final accepted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => NoraGlassDialog(
        title: const Text('启用 Agent？'),
        content: const Text('Agent 会把你的输入和必要的歌曲信息发送到你配置的模型服务，并只能操作搜索、播放和本地歌单。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('启用'),
          ),
        ],
      ),
    );
    if (accepted == true && context.mounted) {
      await ref.read(agentSettingsProvider.notifier).setEnabled(true);
      if (!ref.read(agentSettingsProvider).ready && context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('请先完成 Agent 配置并测试连接')));
      }
    }
  }
}

/// 假搜索框:点击进入设置搜索页。
class _FakeSearchBox extends StatelessWidget {
  const _FakeSearchBox();

  @override
  Widget build(BuildContext context) {
    final tokens = NoraThemeTokens.of(context);
    return Semantics(
      button: true,
      label: '搜索设置项',
      child: NoraLiquidGlassSurface(
        intensity: GlassIntensity.light,
        borderRadius: BorderRadius.circular(14),
        interactiveTouch: true,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: () => context.push('/settings/search'),
            borderRadius: BorderRadius.circular(14),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              child: Row(
                children: [
                  Icon(
                    Icons.search_rounded,
                    size: 18,
                    color: tokens.colors.textTertiary,
                  ),
                  const SizedBox(width: 10),
                  Text(
                    '搜索设置项…',
                    style: tokens.typo.body.copyWith(
                      color: tokens.colors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
