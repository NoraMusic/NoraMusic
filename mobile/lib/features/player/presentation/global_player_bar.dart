import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/designsystem/cover_image.dart';
import 'package:noramusic/designsystem/glass/nora_liquid_glass.dart';
import 'package:noramusic/features/player/presentation/player_artwork.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// 悬浮液态玻璃迷你播放条（Apple Music iOS 26 风格），叠放于紧凑底部导航胶囊上方。
///
/// 展示圆角专辑封面、歌曲标题与歌手、播放/暂停与下一首直达按钮及底部细进度条；
/// 支持左/右轻扫切歌，点击条身进入全屏播放器；无当前曲目时平滑收起为 0 高度。
class GlobalPlayerBar extends ConsumerWidget {
  /// 创建悬浮迷你播放条；[dimension] 控制封面边长（默认 40dp）。
  const GlobalPlayerBar({super.key, this.dimension = 40});

  /// 专辑封面边长。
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
          ? _buildMiniPlayerBar(context, ref, state, disableMotion)
          : const SizedBox.shrink(),
    );
  }

  Widget _buildMiniPlayerBar(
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

    final barTint = isDark
        ? const Color(0xDC171B26)
        : const Color(0xECFFFFFF);

    return NoraLiquidGlassSurface(
      intensity: GlassIntensity.heavy,
      borderRadius: BorderRadius.circular(14),
      floatingShadow: true,
      lite: true,
      margin: EdgeInsets.fromLTRB(
        tokens.space.md,
        0,
        tokens.space.md,
        6,
      ),
      padding: EdgeInsets.zero,
      tint: barTint,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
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
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 54),
            child: Stack(
              alignment: Alignment.center,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(6, 6, 6, 6),
                  child: Row(
                    children: [
                      Container(
                        width: dimension,
                        height: dimension,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: Colors.white.withValues(
                              alpha: isDark ? 0.10 : 0.45,
                            ),
                            width: 0.5,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(
                                alpha: isDark ? 0.28 : 0.10,
                              ),
                              blurRadius: 6,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(8),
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
                      const SizedBox(width: 11),
                      Expanded(
                        child: AnimatedSwitcher(
                          duration: disableMotion
                              ? Duration.zero
                              : const Duration(milliseconds: 200),
                          layoutBuilder: (currentChild, previousChildren) =>
                              Stack(
                                alignment: Alignment.centerLeft,
                                children: [...previousChildren, ?currentChild],
                              ),
                          child: Column(
                            key: ValueKey(track?.id ?? displayTitle),
                            mainAxisAlignment: MainAxisAlignment.center,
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
                                    : const Duration(milliseconds: 160),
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
                          color: tokens.colors.textPrimary.withValues(
                            alpha: 0.85,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Positioned(
                  left: 10,
                  right: 10,
                  bottom: 0,
                  height: 2.0,
                  child: IgnorePointer(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: ColoredBox(
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.08)
                            : tokens.colors.hairline,
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: FractionallySizedBox(
                            widthFactor: progress,
                            child: ColoredBox(color: tokens.colors.accent),
                          ),
                        ),
                      ),
                    ),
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

/// 迷你播放条右侧的轻量播控按钮。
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
