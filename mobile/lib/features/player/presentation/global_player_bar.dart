import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/designsystem/cover_image.dart';
import 'package:noramusic/designsystem/nora_theme.dart';
import 'package:noramusic/designsystem/glass/glass_bottom_bar.dart';
import 'package:noramusic/designsystem/animations/pressable_widget.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/features/library/application/local_music.dart';
import 'package:noramusic/features/catalog/application/catalog_feed.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';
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
    final localFile = catalogTrack?.key.sourceCode == SourceCode.local
        ? ref
              .watch(localMusicProvider)
              .files
              .where((file) => file.track.key == catalogTrack!.key)
              .firstOrNull
        : null;
    final localTags = localFile == null
        ? null
        : ref.watch(localAudioTagsProvider(localFile)).asData?.value ??
              localFile.tags;
    final coverTrack = state.resourceTrack ?? catalogTrack;
    final coverUri = coverTrack == null
        ? null
        : coverTrack.key.sourceCode == SourceCode.local
        ? coverTrack.coverUrl
        : ref.watch(catalogTrackCoverProvider(coverTrack)).asData?.value?.uri ??
              coverTrack.coverUrl ??
              catalogTrack?.coverUrl;
    final ImageProvider? cover = localTags?.artwork != null
        ? MemoryImage(localTags!.artwork!)
        : coverUri == null
        ? null
        : NetworkImage(coverUri.toString());
    final isPlaying = state.isPlaying;
    final ext = NoraThemeExtension.of(context);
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
                    image: cover,
                    gradientColors:
                        track?.coverGradient ??
                        [ext.accent, ext.accentSecondary],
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
                      style: TextStyle(fontSize: 12, color: ext.textSecondary),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              // 控制按钮组
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // 上一首 / 下一首也放在迷你播放器中，和全屏、锁屏控制共用
                  // PlayerNotifier 的队列逻辑。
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
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [ext.accent, ext.accentSecondary],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: ext.accent.withValues(alpha: 0.35),
                            blurRadius: 12,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Center(
                        child: state.isLoading
                            ? SizedBox(
                                width: 18,
                                height: 18,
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
                                size: 21,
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
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: ext.surfaceVariant.withValues(alpha: 0.5),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        isFav ? Icons.favorite : Icons.favorite_border,
                        color: track == null
                            ? ext.textSecondary
                            : isFav
                            ? NoraColors.favPink
                            : ext.textPrimary,
                        size: 19,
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
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: ext.surfaceVariant.withValues(alpha: 0.5),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.queue_music,
                        color: track == null
                            ? ext.textSecondary
                            : ext.textPrimary,
                        size: 19,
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

class _MiniControl extends StatelessWidget {
  const _MiniControl({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => PressableWidget(
    onTap: onTap,
    child: SizedBox(
      width: 36,
      height: 36,
      child: Icon(
        icon,
        size: 19,
        color: onTap == null
            ? NoraThemeExtension.of(context).textSecondary
            : NoraThemeExtension.of(context).textPrimary,
      ),
    ),
  );
}
