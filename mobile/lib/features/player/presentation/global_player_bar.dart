import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/designsystem/cover_image.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';
import 'package:noramusic/designsystem/glass/glass_bottom_bar.dart';
import 'package:noramusic/designsystem/animations/pressable_widget.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';
import 'package:noramusic/features/player/presentation/player_artwork.dart';
import 'package:noramusic/features/player/presentation/player_sheets.dart';

/// Mini player bar shown above the bottom navigation.
///
/// Features:
/// - Glass morphism design
/// - Draggable progress bar
/// - Circular rotating cover
/// - Full controls: previous, play/pause, next, favorite, queue
class GlobalPlayerBar extends ConsumerStatefulWidget {
  const GlobalPlayerBar({super.key});

  @override
  ConsumerState<GlobalPlayerBar> createState() => _GlobalPlayerBarState();
}

class _MiniControl extends StatelessWidget {
  const _MiniControl({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    return PressableWidget(
      onTap: onTap,
      child: SizedBox(
        width: 36,
        height: 36,
        child: Icon(
          icon,
          size: 19,
          color: onTap == null
              ? tokens.colors.textSecondary
              : tokens.colors.textPrimary,
        ),
      ),
    );
  }
}

class _GlobalPlayerBarState extends ConsumerState<GlobalPlayerBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _rotationController;

  @override
  void initState() {
    super.initState();
    _rotationController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 20),
    )..repeat();
  }

  @override
  void dispose() {
    _rotationController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(playerProvider);
    final track = state.currentTrack;
    final catalogTrack = state.catalogTrack;
    final artwork = playerArtwork(
      ref,
      original: catalogTrack,
      resource: state.resourceTrack,
    );
    final isPlaying = state.isPlaying;
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final favKey = catalogTrack?.key.toString() ?? track?.id;
    final isFav = favKey != null && state.favorites.contains(favKey);

    // 控制旋转动画
    if (isPlaying && !_rotationController.isAnimating) {
      _rotationController.repeat();
    } else if (!isPlaying && _rotationController.isAnimating) {
      _rotationController.stop();
    }

    return GestureDetector(
      onTap: track == null ? null : () => context.push('/player'),
      child: GlassBottomBar(
        showTopBorder: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 12),
          child: Row(
            children: [
              // 圆形旋转封面
              RotationTransition(
                turns: _rotationController,
                child: ClipOval(
                  child: CoverImage(
                    semanticLabel: track == null ? '暂无播放' : '${track.title} 封面',
                    size: 45,
                    image: artwork.image,
                    fallbackImage: artwork.fallback,
                    gradientColors:
                        track?.coverGradient ??
                        [tokens.colors.accent, tokens.colors.accentPress],
                    title: track?.title ?? '♪',
                  ),
                ),
              ),
              const SizedBox(width: 12),
              // 歌曲信息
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
                        color: tokens.colors.textPrimary,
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
                        color: tokens.colors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              // 控制按钮组
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _MiniControl(
                    icon: Icons.skip_previous,
                    onTap: track == null || state.isLoading
                        ? null
                        : () {
                            HapticFeedback.lightImpact();
                            ref.read(playerProvider.notifier).prev();
                          },
                  ),
                  const SizedBox(width: 4),
                  // 播放/暂停按钮
                  PressableWidget(
                    onTap: track == null || state.isLoading
                        ? null
                        : () {
                            HapticFeedback.lightImpact();
                            ref.read(playerProvider.notifier).togglePlay();
                          },
                    child: Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            tokens.colors.accent,
                            tokens.colors.accentPress,
                          ],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: tokens.colors.accent.withValues(alpha: 0.35),
                            blurRadius: 12,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Center(
                        child: state.isLoading
                            ? SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.5,
                                  valueColor: AlwaysStoppedAnimation<Color>(
                                    Colors.white,
                                  ),
                                ),
                              )
                            : Icon(
                                isPlaying ? Icons.pause : Icons.play_arrow,
                                color: Colors.white,
                                size: 24,
                              ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  _MiniControl(
                    icon: Icons.skip_next,
                    onTap: track == null || state.isLoading
                        ? null
                        : () {
                            HapticFeedback.lightImpact();
                            ref.read(playerProvider.notifier).next();
                          },
                  ),
                  const SizedBox(width: 4),
                  // 收藏按钮
                  PressableWidget(
                    onTap: track == null
                        ? null
                        : () {
                            HapticFeedback.lightImpact();
                            ref
                                .read(playerProvider.notifier)
                                .toggleFav(favKey!);
                          },
                    child: Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: tokens.colors.surfaceVariant.withValues(
                          alpha: 0.5,
                        ),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        isFav ? Icons.favorite : Icons.favorite_border,
                        color: track == null
                            ? tokens.colors.textSecondary
                            : isFav
                            ? tokens.colors.favorite
                            : tokens.colors.textPrimary,
                        size: 20,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  // 队列按钮
                  PressableWidget(
                    onTap: track == null
                        ? null
                        : () {
                            HapticFeedback.lightImpact();
                            showQueueSheet(context);
                          },
                    child: Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: tokens.colors.surfaceVariant.withValues(
                          alpha: 0.5,
                        ),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.queue_music,
                        color: track == null
                            ? tokens.colors.textSecondary
                            : tokens.colors.textPrimary,
                        size: 20,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
