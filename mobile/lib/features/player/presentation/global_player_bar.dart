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
    final ext = NoraThemeExtension.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      margin: const EdgeInsets.fromLTRB(18, 0, 18, 8),
      decoration: BoxDecoration(
        color: isDark ? NoraColors.glassDark : NoraColors.glassLight,
        borderRadius: NoraRadii.large,
        boxShadow: NoraColors.cardShadow,
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => context.push('/player'),
          borderRadius: NoraRadii.large,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                // Cover placeholder
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [ext.accent, ext.accentSecondary],
                    ),
                    borderRadius: NoraRadii.small,
                  ),
                  alignment: Alignment.center,
                  child: const Icon(
                    Icons.music_note,
                    color: Colors.white,
                    size: 24,
                  ),
                ),
                const SizedBox(width: 12),
                // Song info
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'The Truth That You Leave',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: ext.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Pianoboy高至豪',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: ext.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                // Playing indicator
                if (isPlaying)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: Icon(
                      Icons.graphic_eq,
                      color: ext.accent,
                      size: 20,
                    ),
                  ),
                // Play/Pause button
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [ext.accent, ext.accentSecondary],
                    ),
                    shape: BoxShape.circle,
                  ),
                  child: IconButton(
                    icon: Icon(
                      isPlaying ? Icons.pause : Icons.play_arrow,
                      color: Colors.white,
                      size: 20,
                    ),
                    onPressed: () {
                      ref.read(globalPlaybackProvider.notifier).toggle();
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
