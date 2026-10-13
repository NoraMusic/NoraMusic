import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/designsystem/nora_components.dart';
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
          const SizedBox(height: 18),
          EntryRow(
            icon: Icons.cloud_upload_outlined,
            title: 'NAS 备份',
            subtitle: '局域网音乐备份与自动备份',
            onTap: () => context.push('/settings/nas-backup'),
          ),
          const SizedBox(height: 18),
          const SectionTitle('外观与主题'),
          const SizedBox(height: 10),
          EntryRow(
            icon: Icons.palette_outlined,
            title: '主题设置',
            subtitle: '当前：$activeThemeName',
            onTap: () => context.push('/settings/theme'),
          ),
          EntryRow(
            icon: Icons.notifications_outlined,
            title: '通知设置',
            subtitle: '管理推送通知',
            onTap: () => context.push('/settings/notifications'),
          ),
          const SizedBox(height: 18),
          const SectionTitle('播放'),
          const SizedBox(height: 10),
          EntryRow(
            icon: Icons.equalizer,
            colors: const [Color(0xFF3B82F6), Color(0xFF22D3EE)],
            title: '最高音质',
            subtitle: '播放与下载音质上限',
            onTap: () => context.push('/settings/effects'),
          ),
          EntryRow(
            icon: Icons.settings_input_antenna,
            title: '音源管理',
            subtitle: '内置平台 · 自定义源',
            onTap: () => context.push('/settings/sources'),
          ),
          PanelCard(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
            child: Column(
              children: [
                const StartupPlaybackToggle(),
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
            icon: Icons.download_for_offline_outlined,
            title: '下载管理',
            subtitle: '查看下载任务与进度',
            onTap: () => context.push('/library/downloads'),
          ),
          EntryRow(
            icon: Icons.download_rounded,
            title: '存储与缓存',
            subtitle: '查看缓存占用与清理',
            onTap: () => context.push('/settings/storage'),
          ),
          const SizedBox(height: 8),
          const SectionTitle('导航与交互'),
          const SizedBox(height: 10),
          EntryRow(
            icon: Icons.tune,
            colors: const [Color(0xFF64748B), Color(0xFF334155)],
            title: '导航与交互',
            subtitle: '字号 / 手势 / 预加载',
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
            icon: Icons.build_outlined,
            colors: const [Color(0xFF94A3B8), Color(0xFF475569)],
            title: '维护与诊断',
            subtitle: '错误日志 / 数据迁移 / 诊断信息',
            onTap: () => context.push('/settings/maintenance'),
          ),
          const SizedBox(height: 8),
          const SectionTitle('智能助手'),
          const SizedBox(height: 10),
          PanelCard(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.fromLTRB(14, 2, 14, 2),
            child: ToggleRow(
              title: 'Agent 助手',
              description: agent.ready ? '已配置，可在应用左侧打开' : '配置模型后，在应用左侧打开音乐助手',
              value: agent.settings.enabled,
              enabled: !agent.saving,
              onChanged: (value) => _toggleAgent(context, ref, value),
            ),
          ),
          EntryRow(
            icon: Icons.auto_awesome_outlined,
            title: 'Agent 配置',
            subtitle: agent.ready
                ? '模型：${agent.settings.model}'
                : '设置模型地址和 API Key',
            onTap: () => context.push('/settings/agent'),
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
      builder: (dialogContext) => AlertDialog(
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
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    return Semantics(
      button: true,
      label: '搜索设置项',
      child: InkWell(
        onTap: () => context.push('/settings/search'),
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 12),
          decoration: BoxDecoration(
            color: tokens.colors.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: tokens.colors.hairline),
            boxShadow: tokens.elevation.raised,
          ),
          child: Row(
            children: [
              Icon(Icons.search, size: 17, color: tokens.colors.textSecondary),
              const SizedBox(width: 10),
              Text(
                '搜索设置项…',
                style: TextStyle(
                  fontSize: 14,
                  color: tokens.colors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
