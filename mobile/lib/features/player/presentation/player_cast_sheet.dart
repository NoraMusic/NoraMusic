import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/features/player/application/player_cast.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';

class PlayerCastSheet extends ConsumerWidget {
  const PlayerCastSheet({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(playerCastProvider);
    final controller = ref.read(playerCastProvider.notifier);
    final track = ref.watch(playerProvider).catalogTrack;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('投屏播放', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 12),
        Text(track?.title ?? '暂无播放歌曲'),
        const SizedBox(height: 8),
        const Text('手机与设备需连接同一 Wi-Fi'),
        if (state.message != null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text(state.message!),
          ),
        if (state.busy) ...[
          const LinearProgressIndicator(),
          TextButton.icon(
            onPressed: controller.cancel,
            icon: const Icon(Icons.close),
            label: const Text('取消操作'),
          ),
        ] else
          OutlinedButton.icon(
            onPressed: controller.scan,
            icon: const Icon(Icons.radar),
            label: const Text('扫描设备'),
          ),
        for (final device in state.devices)
          ListTile(
            leading: const Icon(Icons.tv),
            title: Text(device.name),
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
        if (state.connected != null) ...[
          Text('已连接：${state.connected!.name}'),
          Row(
            children: [
              IconButton(
                tooltip: state.transport == 'playing' ? '暂停投屏' : '继续投屏',
                onPressed: state.busy
                    ? null
                    : state.transport == 'playing'
                    ? controller.pause
                    : controller.resume,
                icon: Icon(
                  state.transport == 'playing' ? Icons.pause : Icons.play_arrow,
                ),
              ),
              IconButton(
                tooltip: '停止投屏',
                onPressed: state.busy ? null : controller.stop,
                icon: const Icon(Icons.stop),
              ),
            ],
          ),
        ],
      ],
    );
  }
}
