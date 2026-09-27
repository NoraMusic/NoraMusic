import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/designsystem/cover_image.dart';
import 'package:noramusic/designsystem/nora_theme.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/features/library/application/local_music.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';

/// Mini player bar shown above the bottom navigation.
/// Tapping opens the full player at /player.
class GlobalPlayerBar extends ConsumerWidget {
  const GlobalPlayerBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(playerProvider);
    final track = state.currentTrack;
    final catalogTrack = state.catalogTrack;
    final localFile = catalogTrack?.key.sourceCode == SourceCode.local
        ? ref
              .watch(localMusicProvider)
              .files
              .where((file) => file.track.key == catalogTrack!.key)
              .firstOrNull
        : null;
    final ImageProvider? cover = localFile?.tags?.artwork != null
        ? MemoryImage(localFile!.tags!.artwork!)
        : catalogTrack?.coverUrl == null
        ? null
        : NetworkImage(catalogTrack!.coverUrl.toString());
    final isPlaying = state.isPlaying;
    final ext = NoraThemeExtension.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 8),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xB812161D) : NoraColors.glassLight,
        borderRadius: NoraRadii.large,
        border: Border.all(
          color: isDark ? const Color(0x14FFFFFF) : ext.border,
        ),
        boxShadow: NoraColors.cardShadow,
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => context.push('/player'),
          borderRadius: NoraRadii.large,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              children: [
                CoverImage(
                  semanticLabel: track == null ? '暂无播放' : '${track.title} 封面',
                  size: 44,
                  image: cover,
                  gradientColors:
                      track?.coverGradient ?? [ext.accent, ext.accentSecondary],
                  title: track?.title ?? '♪',
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        track?.title ?? '暂无播放',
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
                        state.playbackError ??
                            (state.isLoading
                                ? '正在加载音频'
                                : track?.artist ?? '点击任意歌曲开始播放'),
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
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Icon(Icons.graphic_eq, color: ext.accent, size: 20),
                ),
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
                    icon: state.isLoading
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : Icon(
                            isPlaying ? Icons.pause : Icons.play_arrow,
                            color: Colors.white,
                            size: 20,
                          ),
                    onPressed: track == null || state.isLoading
                        ? null
                        : () => ref.read(playerProvider.notifier).togglePlay(),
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
