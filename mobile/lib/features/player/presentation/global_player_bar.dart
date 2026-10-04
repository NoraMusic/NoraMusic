import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/designsystem/cover_image.dart';
import 'package:noramusic/features/player/presentation/player_artwork.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// 悬浮迷你播放器：右下角的圆形封面。
///
/// 仅在存在播放会话（播放中或暂停中的歌曲）时显示，随会话出现/消失
/// 做缩放渐显动画。单击打开全屏播放器，长按切换播放/暂停；外圈细环
/// 承载当前播放进度，暂停时封面压暗并叠加播放图标提示状态。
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
    );
  }

  @override
  void dispose() {
    _rotationController.dispose();
    super.dispose();
  }

  void _syncRotation(bool playing) {
    if (playing && !_rotationController.isAnimating) {
      _rotationController.repeat();
    } else if (!playing && _rotationController.isAnimating) {
      _rotationController.stop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(playerProvider);
    final track = state.currentTrack;
    final catalogTrack = state.catalogTrack;
    final visible = track != null || catalogTrack != null;

    _syncRotation(state.isPlaying);

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 300),
      switchInCurve: Curves.easeOutBack,
      switchOutCurve: Curves.easeInCubic,
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation,
        child: ScaleTransition(scale: animation, child: child),
      ),
      child: visible
          ? KeyedSubtree(
              key: const ValueKey('orb'),
              child: _buildOrb(context, state),
            )
          : const SizedBox.shrink(key: ValueKey('orb-empty')),
    );
  }

  Widget _buildOrb(BuildContext context, PlayerState state) {
    final track = state.currentTrack;
    final catalogTrack = state.catalogTrack;
    final displayTitle = track?.title ?? catalogTrack?.title;
    final artwork = playerArtwork(
      ref,
      original: catalogTrack,
      resource: state.resourceTrack,
    );
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final mini = tokens.components.miniPlayer;
    final size = mini.orbSize;
    final duration = state.duration;
    final progress = duration == null || duration.inSeconds <= 0
        ? 0.0
        : (state.progress / duration.inSeconds).clamp(0.0, 1.0).toDouble();

    return Semantics(
      container: true,
      button: true,
      label: '${displayTitle ?? '当前歌曲'}，打开播放器，长按暂停或继续',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => context.push('/player'),
        onLongPress: state.isLoading
            ? null
            : () {
                HapticFeedback.lightImpact();
                ref.read(playerProvider.notifier).togglePlay();
              },
        child: SizedBox.square(
          dimension: size + 10,
          child: Stack(
            alignment: Alignment.center,
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: tokens.colors.shadow.withValues(alpha: 0.22),
                      blurRadius: mini.orbShadowBlur,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: SizedBox.square(
                  dimension: size,
                  child: RotationTransition(
                    turns: _rotationController,
                    child: Container(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.65),
                          width: 1.5,
                        ),
                      ),
                      child: ClipOval(
                        child: CoverImage(
                          semanticLabel: displayTitle == null
                              ? '当前歌曲封面'
                              : '$displayTitle 封面',
                          size: size,
                          image: artwork.image,
                          fallbackImage: artwork.fallback,
                          gradientColors: [
                            tokens.colors.accent,
                            tokens.colors.accentPress,
                          ],
                          title: displayTitle ?? '♪',
                          borderRadius: BorderRadius.zero,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              IgnorePointer(
                child: SizedBox.square(
                  dimension: size + 5,
                  child: CircularProgressIndicator(
                    value: progress,
                    strokeWidth: mini.orbProgressThickness,
                    strokeCap: StrokeCap.round,
                    backgroundColor: tokens.colors.hairline.withValues(
                      alpha: 0.4,
                    ),
                    valueColor: AlwaysStoppedAnimation<Color>(
                      tokens.colors.accent,
                    ),
                  ),
                ),
              ),
              if (state.isLoading)
                IgnorePointer(
                  child: SizedBox.square(
                    dimension: size,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: tokens.colors.scrim.withValues(alpha: 0.28),
                        shape: BoxShape.circle,
                      ),
                      child: const Center(
                        child: SizedBox.square(
                          dimension: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      ),
                    ),
                  ),
                )
              else if (!state.isPlaying)
                IgnorePointer(
                  child: SizedBox.square(
                    dimension: size,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: tokens.colors.scrim.withValues(alpha: 0.32),
                        shape: BoxShape.circle,
                      ),
                      child: Center(
                        child: Icon(
                          Icons.play_arrow_rounded,
                          size: size * 0.42,
                          color: Colors.white.withValues(alpha: 0.95),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
