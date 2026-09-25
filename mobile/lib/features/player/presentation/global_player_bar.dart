import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/designsystem/nora_theme.dart';

class GlobalPlaybackNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void toggle() => state = !state;
}

/// Global playback state placeholder.
/// P1-07 will replace this with the real PlaybackSnapshot stream.
final globalPlaybackProvider = NotifierProvider<GlobalPlaybackNotifier, bool>(
  GlobalPlaybackNotifier.new,
);

/// Mini player bar shown above the bottom navigation.
/// Tapping opens the full player at /player.
class GlobalPlayerBar extends ConsumerWidget {
  const GlobalPlayerBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isPlaying = ref.watch(globalPlaybackProvider);
    final theme = Theme.of(context);
    final colors = theme.extension<NoraColors>();
    final colorScheme = theme.colorScheme;

    return Material(
      color: colors?.surface ?? colorScheme.surface,
      elevation: 8,
      child: InkWell(
        onTap: () => context.push('/player'),
        child: Container(
          height: 64,
          padding: const EdgeInsets.symmetric(horizontal: NoraSpacing.s16),
          decoration: BoxDecoration(
            border: Border(
              top: BorderSide(
                color: colors?.divider ?? colorScheme.outlineVariant,
                width: 0.5,
              ),
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: colors?.surfaceVariant ?? colorScheme.surfaceContainerHighest,
                  borderRadius: NoraRadii.small,
                ),
                child: Icon(
                  Icons.music_note_outlined,
                  color: colors?.textSecondary ?? colorScheme.onSurfaceVariant,
                  size: 20,
                ),
              ),
              const SizedBox(width: NoraSpacing.s12),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '未在播放',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colors?.textPrimary ?? colorScheme.onSurface,
                      ),
                    ),
                    Text(
                      '点击进入播放器',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors?.textSecondary ?? colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: isPlaying ? '暂停' : '播放',
                icon: Icon(
                  isPlaying ? Icons.pause : Icons.play_arrow,
                  color: colors?.accent ?? colorScheme.primary,
                ),
                onPressed: () {
                  ref.read(globalPlaybackProvider.notifier).toggle();
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
