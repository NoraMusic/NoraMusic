import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/core/platform/app_platform.dart';
import 'package:noramusic/designsystem/nora_sheet.dart';
import 'package:noramusic/features/player/domain/track_transition.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';
import 'package:noramusic/features/settings/presentation/settings_kit.dart';
import 'package:noramusic/features/settings/presentation/settings_state.dart';
import 'package:noramusic/features/settings/presentation/startup_playback_toggle.dart';
import 'package:noramusic/features/settings/presentation/car_bluetooth_entry.dart';
import 'package:noramusic/features/agent/application/agent_settings.dart';
import 'package:noramusic/theme/theme_controller.dart';

String _transitionLabel(TrackTransitionMode mode) => switch (mode) {
  TrackTransitionMode.shortFade => '短淡入淡出',
  TrackTransitionMode.adaptive => '智能过渡',
  TrackTransitionMode.fixedThreeSeconds => '固定 3 秒交叉淡化',
};

Future<void> _chooseTransition(
  BuildContext context,
  WidgetRef ref,
  TrackTransitionMode current,
) async {
  final tokens = NoraTokens.of(context);
  final choice = await showNoraSheet<TrackTransitionMode>(
    context,
    title: '自动切歌过渡',
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final mode in TrackTransitionMode.values)
          Semantics(
            selected: mode == current,
            child: ListTile(
              titleTextStyle: tokens.typo.bodyStrong.copyWith(
                color: tokens.colors.textPrimary,
              ),
              subtitleTextStyle: tokens.typo.caption.copyWith(
                color: tokens.colors.textSecondary,
              ),
              iconColor: tokens.colors.accent,
              title: Text(_transitionLabel(mode)),
              subtitle: Text(switch (mode) {
                TrackTransitionMode.shortFade => '切歌时短暂渐变音量',
                TrackTransitionMode.adaptive => '按本地和完整缓存歌曲的首尾响度衔接',
                TrackTransitionMode.fixedThreeSeconds => '本地和完整缓存歌曲重叠播放，供对照试听',
              }),
              trailing: mode == current
                  ? const Icon(Icons.check_rounded)
                  : null,
              onTap: () => Navigator.of(context, rootNavigator: true).pop(mode),
            ),
          ),
      ],
    ),
  );
  if (!context.mounted || choice == null || choice == current) return;
  await ref.read(settingsProvider.notifier).setTrackTransition(choice);
}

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
    final tokens = NoraTokens.of(context);
    final colors = tokens.colors;
    final media = MediaQuery.of(context);
    // TabShell 的 padding.bottom 已包含悬浮栏高度，大字号时为播放器的两行文字追加空间。
    final bottomPadding = math.max(
      media.viewPadding.bottom + SettingsTokens.bottomChromeClearance,
      media.padding.bottom +
          _scaledLineHeightIncrease(media.textScaler, tokens.typo.caption) +
          _scaledLineHeightIncrease(media.textScaler, tokens.typo.label),
    );
    // 只读名字,用来给入口行做副标题 —— 让用户不进子页也知道当前用的是哪套。
    final activeThemeName = ref.watch(activeThemeProvider).name;
    return SubPageScaffold(
      title: '设置',
      backFallback: backFallback,
      horizontalPadding: SettingsTokens.pagePadding,
      bottomPadding: bottomPadding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _SettingsSearchButton(),
          const SizedBox(height: 14),
          SettingsGroupCard(
            children: [
              EntryRow(
                inGroup: true,
                icon: Icons.cloud_upload_outlined,
                colors: const [Color(0xFF0EA5E9), Color(0xFF38BDF8)],
                title: 'NAS 备份',
                subtitle: isIOS ? '手动备份至局域网 NAS' : '局域网音乐备份与自动备份',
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
              if (!isIOS)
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
            children: [
              EntryRow(
                inGroup: true,
                icon: Icons.equalizer_rounded,
                colors: const [Color(0xFF3B82F6), Color(0xFF22D3EE)],
                title: '最高音质',
                subtitle: '播放音质上限与均衡器',
                onTap: () => context.push('/settings/effects'),
              ),
              EntryRow(
                inGroup: true,
                icon: Icons.podcasts_rounded,
                colors: SettingsTokens.violetIconColors,
                title: '音源管理',
                subtitle: '内置平台 · 自定义源',
                onTap: () => context.push('/settings/sources'),
              ),
              const StartupPlaybackToggle(),
              if (isAndroid) const CarBluetoothEntry(),
              ToggleRow(
                icon: Icons.graphic_eq_rounded,
                colors: SettingsTokens.indigoIconColors,
                title: '淡入淡出',
                description: '在切歌时渐变音量',
                value: settings.crossfade,
                enabled: !settings.savingPlaybackSettings,
                onChanged: ref.read(settingsProvider.notifier).setCrossfade,
              ),
              if (settings.crossfade)
                EntryRow(
                  inGroup: true,
                  icon: Icons.swap_horiz_rounded,
                  colors: SettingsTokens.indigoIconColors,
                  title: '自动切歌过渡',
                  subtitle: _transitionLabel(settings.trackTransition),
                  onTap: settings.savingPlaybackSettings
                      ? null
                      : () => _chooseTransition(
                          context,
                          ref,
                          settings.trackTransition,
                        ),
                ),
              if (!isIOS)
                ToggleRow(
                  icon: Icons.sync_rounded,
                  colors: [colors.warning],
                  title: '自动换源',
                  description: '当前平台失败时尝试其他平台',
                  value: settings.autoSourceSwitchEnabled,
                  enabled: !settings.savingPlaybackSettings,
                  onChanged: (v) => ref
                      .read(settingsProvider.notifier)
                      .setAutoSourceSwitchEnabled(v),
                ),
              ToggleRow(
                icon: Icons.skip_next_rounded,
                colors: [colors.accent],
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
                colors: SettingsTokens.indigoIconColors,
                title: '导航与交互',
                subtitle: '字号 / 手势 / 预加载',
                onTap: () => context.push('/settings/navigation'),
              ),
            ],
          ),
          const SettingsSectionHeader('系统'),
          SettingsGroupCard(
            children: [
              if (!isIOS)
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
            children: [
              ToggleRow(
                icon: Icons.smart_toy_outlined,
                colors: SettingsTokens.violetIconColors,
                title: 'Agent 助手',
                description: agent.ready
                    ? '已配置，可在发现页搜索栏右侧打开'
                    : '配置模型后，在发现页搜索栏右侧打开音乐助手',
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

  static double _scaledLineHeightIncrease(TextScaler scaler, TextStyle style) {
    final fontSize = style.fontSize ?? 0.0;
    return (scaler.scale(fontSize) - fontSize) * (style.height ?? 1.0);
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

/// 点击进入设置搜索页。
class _SettingsSearchButton extends StatelessWidget {
  const _SettingsSearchButton();

  @override
  Widget build(BuildContext context) {
    final tokens = NoraTokens.of(context);
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: kMinInteractiveDimension),
      child: PanelCard(
        hoverable: false,
        borderRadius: SettingsTokens.cardRadius,
        insetBorder: false,
        onTap: () => context.push('/settings/search'),
        padding: EdgeInsets.symmetric(
          horizontal: tokens.space.lg,
          vertical: tokens.space.md,
        ),
        child: Semantics(
          label: '搜索设置项',
          excludeSemantics: true,
          child: Row(
            children: [
              Icon(
                Icons.search_rounded,
                size: 18,
                color: tokens.colors.textSecondary,
              ),
              SizedBox(width: tokens.space.sm),
              Expanded(
                child: Text(
                  '搜索设置项…',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: tokens.typo.body.copyWith(
                    color: tokens.colors.textSecondary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
