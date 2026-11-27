import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/designsystem/animations/nora_hero.dart';
import 'package:noramusic/designsystem/cover_image.dart';
import 'package:noramusic/designsystem/glass/glass_bottom_bar.dart';
import 'package:noramusic/designsystem/glass/nora_liquid_glass.dart';
import 'package:noramusic/features/player/presentation/player_artwork.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// Apple iOS 26 风格悬浮液态玻璃迷你播放胶囊，叠放于同宽液态玻璃导航胶囊上方。
///
/// 开启真 Shader 边缘折射与软体触控形变：左侧圆形封面 + 环形进度，
/// 中间歌名与歌手，右侧播放/暂停与下一首；支持左右滑动切歌，无曲目时平滑收起。
class GlobalPlayerBar extends ConsumerWidget {
  /// 创建悬浮液态玻璃迷你播放胶囊；[dimension] 控制圆形封面直径（默认 38dp）。
  const GlobalPlayerBar({super.key, this.dimension = 38});

  /// 圆形专辑封面直径。
  final double dimension;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(playerProvider);
    final hasTrack = state.currentTrack != null || state.catalogTrack != null;
    final disableMotion = MediaQuery.disableAnimationsOf(context);

    return AnimatedSize(
      duration: disableMotion
          ? Duration.zero
          : const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
      alignment: Alignment.bottomCenter,
      child: hasTrack
          ? _buildMiniPlayerCapsule(context, ref, state, disableMotion)
          : const SizedBox.shrink(),
    );
  }

  Widget _buildMiniPlayerCapsule(
    BuildContext context,
    WidgetRef ref,
    PlayerState state,
    bool disableMotion,
  ) {
    final tokens = NoraThemeTokens.of(context);
    final isDark = tokens.brightness == Brightness.dark;
    final track = state.currentTrack;
    final catalogTrack = state.catalogTrack;
    final displayTitle = track?.title ?? catalogTrack?.title ?? '未知歌曲';
    final displayArtist = catalogTrack != null && catalogTrack.artists.isNotEmpty
        ? catalogTrack.artists.map((a) => a.name).join(' / ')
        : (track?.artist ?? '');
    final artwork = playerArtwork(
      ref,
      original: catalogTrack,
      resource: state.resourceTrack,
    );
    final duration = state.duration;
    final progress = duration == null || duration.inSeconds <= 0
        ? 0.0
        : (state.progress / duration.inSeconds).clamp(0.0, 1.0).toDouble();

    final barWidth = noraFloatingCapsuleWidth(context);
    final barTint = isDark ? const Color(0x94161922) : const Color(0x8FFFFFFF);

    return Align(
      alignment: Alignment.bottomCenter,
      heightFactor: 1.0,
      child: NoraLiquidGlassSurface(
        intensity: GlassIntensity.medium,
        isPill: true,
        lite: false,
        interactiveTouch: true,
        floatingShadow: true,
        width: barWidth,
        constraints: const BoxConstraints(minHeight: 54),
        padding: EdgeInsets.zero,
        tint: barTint,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            HapticFeedback.selectionClick();
            context.push('/player');
          },
          onHorizontalDragEnd: (details) {
            final velocity = details.primaryVelocity ?? 0;
            if (velocity < -260) {
              HapticFeedback.lightImpact();
              ref.read(playerProvider.notifier).next();
            } else if (velocity > 260) {
              HapticFeedback.lightImpact();
              ref.read(playerProvider.notifier).prev();
            }
          },
          child: Padding(
            padding: const EdgeInsets.fromLTRB(7, 6, 10, 6),
            child: Row(
              children: [
                SizedBox.square(
                  dimension: 42,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      NoraHero(
                        tag: 'nora-active-player-artwork',
                        borderRadius: BorderRadius.circular(999),
                        child: ClipOval(
                          child: CoverImage(
                            semanticLabel: '$displayTitle 封面',
                            size: dimension,
                            image: artwork.image,
                            fallbackImage: artwork.fallback,
                            gradientColors: [
                              tokens.colors.accent,
                              tokens.colors.accentPress,
                            ],
                            title: displayTitle,
                            borderRadius: BorderRadius.zero,
                          ),
                        ),
                      ),
                      IgnorePointer(
                        child: SizedBox.square(
                          dimension: 41,
                          child: CircularProgressIndicator(
                            value: progress,
                            strokeWidth: 2.0,
                            strokeCap: StrokeCap.round,
                            backgroundColor: isDark
                                ? Colors.white.withValues(alpha: 0.12)
                                : Colors.black.withValues(alpha: 0.07),
                            valueColor: AlwaysStoppedAnimation<Color>(
                              tokens.colors.accent,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: AnimatedSwitcher(
                    duration: disableMotion
                        ? Duration.zero
                        : const Duration(milliseconds: 200),
                    switchInCurve: Curves.easeOutCubic,
                    switchOutCurve: Curves.easeInCubic,
                    layoutBuilder: (currentChild, previousChildren) => Stack(
                      alignment: Alignment.centerLeft,
                      children: [...previousChildren, ?currentChild],
                    ),
                    child: Column(
                      key: ValueKey(track?.id ?? displayTitle),
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          displayTitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: tokens.typo.caption.copyWith(
                            fontWeight: FontWeight.w700,
                            color: tokens.colors.textPrimary,
                          ),
                        ),
                        if (displayArtist.isNotEmpty) ...[
                          const SizedBox(height: 1),
                          Text(
                            displayArtist,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: tokens.typo.label.copyWith(
                              fontWeight: FontWeight.w500,
                              color: tokens.colors.textSecondary,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                _MiniTransportButton(
                  width: 40,
                  semanticLabel: state.isPlaying ? '暂停' : '播放',
                  onTap: state.isLoading
                      ? null
                      : () {
                          HapticFeedback.lightImpact();
                          ref.read(playerProvider.notifier).togglePlay();
                        },
                  child: state.isLoading
                      ? SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: tokens.colors.accent,
                          ),
                        )
                      : AnimatedSwitcher(
                          duration: disableMotion
                              ? Duration.zero
                              : const Duration(milliseconds: 150),
                          transitionBuilder: (child, animation) =>
                              FadeTransition(
                                opacity: animation,
                                child: ScaleTransition(
                                  scale: Tween<double>(begin: 0.82, end: 1.0)
                                      .animate(
                                        CurvedAnimation(
                                          parent: animation,
                                          curve: Curves.easeOutCubic,
                                        ),
                                      ),
                                  child: child,
                                ),
                              ),
                          child: Icon(
                            state.isPlaying
                                ? Icons.pause_rounded
                                : Icons.play_arrow_rounded,
                            key: ValueKey(state.isPlaying),
                            size: 26,
                            color: tokens.colors.textPrimary,
                          ),
                        ),
                ),
                _MiniTransportButton(
                  width: 36,
                  semanticLabel: '下一首',
                  onTap: () {
                    HapticFeedback.lightImpact();
                    ref.read(playerProvider.notifier).next();
                  },
                  child: Icon(
                    Icons.skip_next_rounded,
                    size: 23,
                    color: tokens.colors.textPrimary.withValues(alpha: 0.85),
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

/// 迷你播放胶囊右侧的轻量播控按钮。
class _MiniTransportButton extends StatelessWidget {
  const _MiniTransportButton({
    required this.width,
    required this.semanticLabel,
    required this.onTap,
    required this.child,
  });

  final double width;
  final String semanticLabel;
  final VoidCallback? onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: semanticLabel,
      child: Material(
        type: MaterialType.transparency,
        child: InkResponse(
          onTap: onTap,
          radius: 20,
          child: SizedBox(
            width: width,
            height: 40,
            child: Center(child: child),
          ),
        ),
      ),
    );
  }
}
