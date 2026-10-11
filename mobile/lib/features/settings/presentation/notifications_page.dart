import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/designsystem/nora_components.dart';
import 'package:noramusic/features/settings/presentation/settings_kit.dart';
import 'package:noramusic/features/settings/presentation/settings_state.dart';

/// 我的 > 通知设置。
///
/// 当前只配置一起听的两类消息；播放控制通知仍由系统媒体服务管理。
class NotificationsPage extends ConsumerWidget {
  /// 创建通知设置页。
  const NotificationsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final controller = ref.read(settingsProvider.notifier);
    return SubPageScaffold(
      title: '通知设置',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const NoticeBar(
            kind: NoticeBarKind.info,
            icon: Icons.notifications_none,
            text: '仅在房间保持连接时接收你开启的消息提醒，播放控制通知由系统播放器管理。',
          ),
          const SizedBox(height: 18),
          const SectionTitle('一起听'),
          const SizedBox(height: 10),
          PanelCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
            child: Column(
              children: [
                IgnorePointer(
                  ignoring: settings.savingNotificationSettings,
                  child: ToggleRow(
                    title: '聊天消息',
                    description: '房间连接期间收到新的聊天消息时提醒我',
                    value: settings.togetherChatNotifications,
                    onChanged: controller.setTogetherChatNotifications,
                  ),
                ),
                const Divider(height: 1),
                IgnorePointer(
                  ignoring: settings.savingNotificationSettings,
                  child: ToggleRow(
                    title: '点歌审批',
                    description: '房间连接期间有新的点歌申请或审批结果时提醒我',
                    value: settings.togetherApprovalNotifications,
                    onChanged: controller.setTogetherApprovalNotifications,
                  ),
                ),
              ],
            ),
          ),
          if (settings.notificationSettingsError case final error?) ...[
            const SizedBox(height: 10),
            NoticeBar(kind: NoticeBarKind.warn, text: error),
          ],
        ],
      ),
    );
  }
}
