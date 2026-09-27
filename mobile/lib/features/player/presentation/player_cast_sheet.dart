import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/designsystem/nora_theme.dart';
import 'package:noramusic/features/player/application/player_cast.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';

class PlayerCastSheet extends ConsumerWidget {
  const PlayerCastSheet({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ext = NoraThemeExtension.of(context);
    final state = ref.watch(playerCastProvider);
    final controller = ref.read(playerCastProvider.notifier);
    final track = ref.watch(playerProvider).catalogTrack;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 标题
        Text(
          '投屏播放',
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w700,
            color: ext.textPrimary,
          ),
        ),
        const SizedBox(height: 14),

        // 当前曲目信息卡片
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: ext.surfaceVariant,
            borderRadius: NoraRadii.medium,
          ),
          child: Row(
            children: [
              Icon(Icons.music_note, size: 20, color: ext.accent),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  track?.title ?? '暂无播放歌曲',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: ext.textPrimary,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // 提示信息
        Row(
          children: [
            Icon(Icons.info_outline, size: 16, color: ext.textSecondary),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                '手机与设备需连接同一 Wi-Fi',
                style: TextStyle(fontSize: 13, color: ext.textSecondary),
              ),
            ),
          ],
        ),

        if (state.message != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: ext.accent.withValues(alpha: 0.1),
                borderRadius: NoraRadii.small,
                border: Border.all(color: ext.accent.withValues(alpha: 0.2)),
              ),
              child: Text(
                state.message!,
                style: TextStyle(fontSize: 13, color: ext.accent),
              ),
            ),
          ),

        const SizedBox(height: 18),

        // 扫描按钮或加载指示器
        if (state.busy) ...[
          ClipRRect(
            borderRadius: NoraRadii.small,
            child: LinearProgressIndicator(
              backgroundColor: ext.surfaceVariant,
              valueColor: AlwaysStoppedAnimation<Color>(ext.accent),
            ),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: controller.cancel,
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 14),
              side: BorderSide(color: ext.border),
            ),
            icon: const Icon(Icons.close, size: 18),
            label: const Text('取消操作'),
          ),
        ] else
          FilledButton.icon(
            onPressed: controller.scan,
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 14),
              backgroundColor: ext.accent,
            ),
            icon: const Icon(Icons.radar, size: 20),
            label: const Text('扫描设备'),
          ),

        // 设备列表
        if (state.devices.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text(
            '可用设备',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: ext.textSecondary,
            ),
          ),
          const SizedBox(height: 8),
        ],

        for (final device in state.devices)
          Container(
            margin: const EdgeInsets.only(bottom: 8),
            decoration: BoxDecoration(
              color: ext.surface,
              borderRadius: NoraRadii.medium,
              border: Border.all(color: ext.border),
            ),
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
              leading: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: ext.accent.withValues(alpha: 0.1),
                  borderRadius: NoraRadii.small,
                ),
                child: Icon(Icons.tv, size: 22, color: ext.accent),
              ),
              title: Text(
                device.name,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: ext.textPrimary,
                ),
              ),
              trailing: Icon(
                Icons.arrow_forward_ios,
                size: 14,
                color: ext.textSecondary,
              ),
              enabled: !state.busy && track != null,
              onTap: () async {
                final confirmed = await showDialog<bool>(
                  context: context,
                  builder: (context) => AlertDialog(
                    title: const Text('发送到投屏设备？'),
                    content: Text('将「${track!.title}」的音频地址发送给 ${device.name}。'),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(context, false),
                        child: const Text('取消'),
                      ),
                      FilledButton(
                        onPressed: () => Navigator.pop(context, true),
                        child: const Text('播放'),
                      ),
                    ],
                  ),
                );
                if (context.mounted && confirmed == true) {
                  await controller.play(device, track!);
                }
              },
            ),
          ),

        // 已连接设备控制
        if (state.connected != null) ...[
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  ext.accent.withValues(alpha: 0.15),
                  ext.accentSecondary.withValues(alpha: 0.15),
                ],
              ),
              borderRadius: NoraRadii.medium,
              border: Border.all(color: ext.accent.withValues(alpha: 0.3)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(Icons.check_circle, size: 20, color: ext.accent),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '已连接：${state.connected!.name}',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: ext.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: state.busy
                            ? null
                            : state.transport == 'playing'
                            ? controller.pause
                            : controller.resume,
                        style: OutlinedButton.styleFrom(
                          side: BorderSide(color: ext.border),
                        ),
                        icon: Icon(
                          state.transport == 'playing' ? Icons.pause : Icons.play_arrow,
                          size: 18,
                        ),
                        label: Text(state.transport == 'playing' ? '暂停' : '继续'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: state.busy ? null : controller.stop,
                        style: FilledButton.styleFrom(
                          backgroundColor: ext.error,
                        ),
                        icon: const Icon(Icons.stop, size: 18),
                        label: const Text('停止'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}
