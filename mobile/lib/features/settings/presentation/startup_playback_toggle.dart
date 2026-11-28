import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/features/settings/presentation/settings_kit.dart';
import 'package:noramusic/features/settings/presentation/settings_state.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// 仅控制本机启动，不改变其他设备的播放行为。
class StartupPlaybackToggle extends ConsumerWidget {
  const StartupPlaybackToggle({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    return ToggleRow(
      icon: Icons.play_circle_outline_rounded,
      colors: [NoraTokens.of(context).colors.success],
      title: '打开软件自动播放',
      description: '恢复本机上次的队列、歌曲和播放模式',
      value: settings.autoPlayOnStartup,
      enabled: !settings.savingPlaybackSettings,
      onChanged: ref.read(settingsProvider.notifier).setAutoPlayOnStartup,
    );
  }
}
