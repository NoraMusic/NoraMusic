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
/// 单击打开全屏播放器，长按切换播放/暂停。圆环同时承载当前播放进度，
/// 避免在小尺寸下再放置文字或一组控制按钮。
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
    final displayTitle = track?.title ?? catalogTrack?.title;
    final hasTrack = track != null || catalogTrack != null;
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

    _syncRotation(state.isPlaying);

    final label = hasTrack ? '${displayTitle ?? '当前歌曲'}，打开播放器，长按暂停或继续' : '暂无播放';
    return Semantics(
      container: true,
      button: hasTrack,
      label: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: hasTrack ? () => context.push('/player') : null,
        onLongPress: hasTrack && !state.isLoading
            ? () {
                HapticFeedback.lightImpact();
                ref.read(playerProvider.notifier).togglePlay();
              }
            : null,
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
                      color: tokens.colors.shadow.withValues(alpha: 0.34),
                      blurRadius: mini.orbShadowBlur,
                      offset: const Offset(0, 7),
                    ),
                  ],
                ),
                child: SizedBox.square(
                  dimension: size,
                  child: RotationTransition(
                    turns: _rotationController,
                    child: ClipOval(
                      child: CoverImage(
                        semanticLabel: displayTitle == null
                            ? '暂无播放封面'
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
              IgnorePointer(
                child: SizedBox.square(
                  dimension: size + 4,
                  child: CircularProgressIndicator(
                    value: progress,
                    strokeWidth: mini.orbProgressThickness,
                    backgroundColor: tokens.colors.hairline.withValues(
                      alpha: 0.75,
                    ),
                    valueColor: AlwaysStoppedAnimation<Color>(
                      tokens.colors.accent,
                    ),
                  ),
                ),
              ),
              if (state.isLoading)
                SizedBox.square(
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
            ],
          ),
        ),
      ),
    );
  }
}
