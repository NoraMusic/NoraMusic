import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/designsystem/glass/glass_card.dart';
import 'package:noramusic/designsystem/nora_buttons.dart';
import 'package:noramusic/designsystem/nora_sheet.dart';
import 'package:noramusic/features/player/application/player_cast.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// 播放器投屏弹层:展示当前曲目、扫描同网段设备、发送音频并接管远端播控。
class PlayerCastSheet extends ConsumerWidget {
  /// 创建投屏弹层;所有状态来自 [playerCastProvider],无需外部参数。
  const PlayerCastSheet({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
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
            color: tokens.colors.textPrimary,
          ),
        ),
        const SizedBox(height: 14),

        // 当前曲目信息卡片
        GlassCard(
          intensity: GlassIntensity.light,
          lite: true,
          enableBlur: false,
          padding: const EdgeInsets.all(14),
          borderRadius: BorderRadius.circular(tokens.shape.md),
          child: Row(
            children: [
              Icon(Icons.music_note, size: 20, color: tokens.colors.accent),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  track?.title ?? '暂无播放歌曲',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: tokens.colors.textPrimary,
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
            Icon(
              Icons.info_outline,
              size: 16,
              color: tokens.colors.textSecondary,
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                '手机与设备需连接同一 Wi-Fi',
                style: TextStyle(
                  fontSize: 13,
                  color: tokens.colors.textSecondary,
                ),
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
                color: tokens.colors.accent.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(tokens.shape.sm),
                border: Border.all(
                  color: tokens.colors.accent.withValues(alpha: 0.2),
                ),
              ),
              child: Text(
                state.message!,
                style: TextStyle(fontSize: 13, color: tokens.colors.accent),
              ),
            ),
          ),

        const SizedBox(height: 18),

        // 扫描按钮或加载指示器
        if (state.busy) ...[
          ClipRRect(
            borderRadius: BorderRadius.circular(tokens.shape.sm),
            child: LinearProgressIndicator(
              backgroundColor: tokens.colors.surfaceVariant,
              valueColor: AlwaysStoppedAnimation<Color>(tokens.colors.accent),
            ),
          ),
          const SizedBox(height: 12),
          NoraSecondaryButton(
            label: '取消操作',
            icon: Icons.close,
            fullWidth: true,
            onPressed: controller.cancel,
          ),
        ] else
          NoraPrimaryButton(
            label: '扫描设备',
            icon: Icons.radar,
            fullWidth: true,
            onPressed: controller.scan,
          ),

        // 设备列表
        if (state.devices.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text(
            '可用设备',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: tokens.colors.textSecondary,
            ),
          ),
          const SizedBox(height: 8),
        ],

        for (final device in state.devices)
          GlassCard(
            intensity: GlassIntensity.light,
            lite: true,
            enableBlur: false,
            margin: const EdgeInsets.only(bottom: 8),
            padding: EdgeInsets.zero,
            borderRadius: BorderRadius.circular(tokens.shape.md),
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 4,
              ),
              leading: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: tokens.colors.accent.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(tokens.shape.sm),
                ),
                child: Icon(Icons.tv, size: 22, color: tokens.colors.accent),
              ),
              title: Text(
                device.name,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: tokens.colors.textPrimary,
                ),
              ),
              trailing: Icon(
                Icons.arrow_forward_ios,
                size: 14,
                color: tokens.colors.textSecondary,
              ),
              enabled: !state.busy && track != null,
              // 二次确认后把当前曲目的音频地址交给设备播放,本地随即静音。
              onTap: () async {
                final confirmed = await showDialog<bool>(
                  context: context,
                  builder: (context) => NoraGlassDialog(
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
                  tokens.colors.accent.withValues(alpha: 0.15),
                  tokens.colors.accentPress.withValues(alpha: 0.15),
                ],
              ),
              borderRadius: BorderRadius.circular(tokens.shape.md),
              border: Border.all(
                color: tokens.colors.accent.withValues(alpha: 0.3),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.check_circle,
                      size: 20,
                      color: tokens.colors.accent,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '已连接：${state.connected!.name}',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: tokens.colors.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  '手机已静音 · 播放控制已交给电视，手机切歌会同步投屏',
                  style: TextStyle(
                    fontSize: 12,
                    color: tokens.colors.textSecondary,
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: NoraSecondaryButton(
                        label: state.transport == 'playing' ? '暂停' : '继续',
                        icon: state.transport == 'playing'
                            ? Icons.pause
                            : Icons.play_arrow,
                        onPressed: state.busy
                            ? null
                            : state.transport == 'playing'
                            ? controller.pause
                            : controller.resume,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: NoraPrimaryButton(
                        label: '停止',
                        icon: Icons.stop,
                        onPressed: state.busy ? null : controller.stop,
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
