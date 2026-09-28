import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/features/settings/presentation/settings_state.dart';
import 'package:noramusic/designsystem/ambient_blobs.dart';
import 'package:noramusic/designsystem/nora_theme.dart';

/// 页面统一背景:径向渐变底 + 柔和氛围光斑(默认开启,低不透明度)。
/// 替代各页散写的 Container + LinearGradient(backgroundGradient)。
class NoraPageBackdrop extends ConsumerWidget {
  const NoraPageBackdrop({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ext = NoraThemeExtension.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    // 浅色模式:从 canvas 到略深的灰;深色模式:从深黑到略浅的黑
    final gradientColors = isDark
        ? [
            const Color(0xFF0A0A0A),
            const Color(0xFF1A1A1A),
          ]
        : [
            ext.backgroundGradient.first,
            Color.lerp(ext.backgroundGradient.first, Colors.black, 0.03)!,
          ];

    return ColoredBox(
      color: gradientColors.first,
      child: Stack(
        fit: StackFit.expand,
        children: [
          // 径向渐变从中心向边缘扩散,营造呼吸感
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: Alignment.topCenter,
                radius: 1.5,
                colors: gradientColors,
              ),
            ),
          ),
          // 氛围光斑默认开启,降低不透明度到 0.12
          if (ref.watch(settingsProvider.select((s) => s.ambientEffects)))
            Opacity(
              opacity: 0.12,
              child: const AmbientBlobs(),
            ),
          child,
        ],
      ),
    );
  }
}
