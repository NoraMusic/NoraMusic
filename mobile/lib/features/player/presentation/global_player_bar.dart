import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/designsystem/animations/nora_hero.dart';
import 'package:noramusic/designsystem/animations/nora_motion.dart';
import 'package:noramusic/designsystem/cover_image.dart';
import 'package:noramusic/designsystem/glass/glass_bottom_bar.dart';
import 'package:noramusic/designsystem/glass/nora_floating_chrome.dart';
import 'package:noramusic/designsystem/glass/nora_liquid_glass.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/features/player/domain/playback_queue_item.dart';
import 'package:noramusic/features/player/presentation/player_artwork.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

typedef _MiniPlayerState = ({
  PlaybackQueueItem? currentTrack,
  Track? catalogTrack,
  Track? resourceTrack,
  double rate,
  bool isPlaying,
  bool isLoading,
  bool hasError,
});

/// Apple iOS 26 风格悬浮液态玻璃迷你播放胶囊，叠放于同宽液态玻璃导航胶囊上方。
///
/// 开启真 Shader 边缘折射与软体触控形变：左侧圆形封面 + 环形进度，
/// 中间歌名与歌手，右侧播放/暂停与下一首；支持左右滑动切歌，无曲目时平滑收起。
class GlobalPlayerBar extends ConsumerWidget {
  /// 创建悬浮液态玻璃迷你播放胶囊；[dimension] 控制圆形封面直径（默认 38dp）。
  const GlobalPlayerBar({
    super.key,
    this.dimension = 38,
    this.fillWidth = false,
    this.shellChrome = false,
    this.compact = false,
    this.compactProgress,
    this.glassHeight,
  });

  /// 圆形专辑封面直径。
  final double dimension;

  /// 使用父级给定的宽度，以便播放器与页面内容对齐。
  final bool fillWidth;

  /// Use the main tabs' shared floating material and control sizing.
  final bool shellChrome;

  /// Keep the primary transport and a single title when the dock is collapsed.
  final bool compact;

  /// 连续收缩进度（0 = 展开态，1 = 收缩态），用于逐帧平滑插值避免跳变。
  final double? compactProgress;

  /// 传给液态玻璃表面的精确高度，保证圆角与折射倒角在过渡中一致。
  final double? glassHeight;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(
      playerProvider.select(
        (state) => (
          currentTrack: state.currentTrack,
          catalogTrack: state.catalogTrack,
          resourceTrack: state.resourceTrack,
          rate: state.rate,
          isPlaying: state.isPlaying,
          isLoading: state.isLoading,
          hasError: state.playbackError != null,
        ),
      ),
    );
    final hasTrack = state.currentTrack != null || state.catalogTrack != null;
    final animate = noraAllowsMotion(context, ref);
    final child = hasTrack
        ? _buildMiniPlayerCapsule(context, ref, state, animate)
        : const SizedBox.shrink();
    if (shellChrome || MediaQuery.disableAnimationsOf(context)) return child;

    return AnimatedSize(
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
      alignment: Alignment.bottomCenter,
      child: child,
    );
  }

  Widget _buildMiniPlayerCapsule(
    BuildContext context,
    WidgetRef ref,
    _MiniPlayerState state,
    bool animate,
  ) {
    final tokens = NoraTokens.of(context);
    final track = state.currentTrack;
    final catalogTrack = state.catalogTrack;
    final displayTitle = track?.title ?? catalogTrack?.title ?? '未知歌曲';
    final displayArtist =
        catalogTrack != null && catalogTrack.artists.isNotEmpty
        ? catalogTrack.artists.map((a) => a.name).join(' / ')
        : (track?.artist ?? '');
    final artwork = playerArtwork(
      ref,
      original: catalogTrack,
      resource: state.resourceTrack,
    );
    final barWidth = fillWidth
        ? double.infinity
        : noraFloatingCapsuleWidth(context);
    final space = tokens.space;
    final t = (compactProgress ?? (compact ? 1.0 : 0.0)).clamp(0.0, 1.0);
    final isCompact = t >= 0.5;
    final coverSize = shellChrome ? lerpDouble(38.0, 34.0, t)! : dimension;
    final transportWidth = shellChrome ? lerpDouble(36.0, 30.0, t)! : 40.0;
    final transportHeight = shellChrome ? lerpDouble(38.0, 36.0, t)! : 40.0;
    final artistHeightFactor = (1.0 - t * 1.8).clamp(0.0, 1.0);
    final artistOpacity = (1.0 - t * 2.2).clamp(0.0, 1.0);
    final playIconSize = shellChrome
        ? lerpDouble(tokens.heights.iconLg + 2, tokens.heights.iconLg, t)!
        : 26.0;
    final nextIconSize = shellChrome
        ? lerpDouble(tokens.heights.iconLg, tokens.heights.iconMd + 2, t)!
        : 23.0;

    final content = GestureDetector(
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
      child: Stack(
        fit: StackFit.passthrough,
        children: [
          Padding(
            padding: shellChrome
                ? EdgeInsetsDirectional.fromSTEB(
                    lerpDouble(7.0, 4.0, t)!,
                    0,
                    lerpDouble(space.sm + 2, 4.0, t)!,
                    0,
                  )
                : const EdgeInsets.fromLTRB(7, 6, 10, 6),
            child: Row(
              children: [
                Consumer(
                  key: ValueKey(track?.id ?? catalogTrack?.key.toString()),
                  child: CoverImage(
                    semanticLabel: '$displayTitle 封面',
                    size: coverSize,
                    image: artwork.image,
                    fallbackImage: artwork.fallback,
                    gradientColors: [
                      tokens.colors.accent,
                      tokens.colors.accentPress,
                    ],
                    title: displayTitle,
                    borderRadius: BorderRadius.zero,
                  ),
                  builder: (context, ref, cover) {
                    final progress = playerProvider.select(
                      (state) => (
                        state.playbackPosition ??
                            Duration(seconds: state.progress),
                        state.duration,
                      ),
                    );
                    final (position, duration) = noraIsVisible(context, ref)
                        ? ref.watch(progress)
                        : ref.read(progress);
                    return _MiniPlayerArtwork(
                      dimension: coverSize,
                      position: position,
                      duration: duration,
                      rate: catalogTrack == null ? 1.0 : state.rate,
                      animate:
                          animate &&
                          state.isPlaying &&
                          !state.isLoading &&
                          !state.hasError,
                      spinPeriod: Duration(
                        milliseconds: tokens.player.scene.cover.spinDuration,
                      ),
                      cover: cover!,
                    );
                  },
                ),
                SizedBox(
                  width: shellChrome
                      ? lerpDouble(space.sm + 2, 5.0, t)!
                      : 11,
                ),
                Expanded(
                  child: AnimatedSwitcher(
                    duration: !animate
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
                          textScaler: isCompact
                              ? MediaQuery.textScalerOf(
                                  context,
                                ).clamp(maxScaleFactor: 2.0)
                              : null,
                          style: (shellChrome
                                  ? tokens.typo.body
                                  : tokens.typo.caption)
                              .copyWith(
                                fontSize: shellChrome ? 13.5 : null,
                                height: 1.25,
                                fontWeight: FontWeight.w600,
                                color: tokens.colors.textPrimary,
                              ),
                        ),
                        if (displayArtist.isNotEmpty && artistHeightFactor > 0)
                          ClipRect(
                            child: Align(
                              alignment: AlignmentDirectional.topStart,
                              heightFactor: artistHeightFactor,
                              child: Opacity(
                                opacity: artistOpacity,
                                child: Padding(
                                  padding: const EdgeInsets.only(top: 1),
                                  child: Text(
                                    displayArtist,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: tokens.typo.label.copyWith(
                                      fontSize: 10.5,
                                      height: 1.2,
                                      fontWeight: FontWeight.w500,
                                      color: tokens.colors.textSecondary,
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
                SizedBox(
                  width: shellChrome ? lerpDouble(space.xs, 1.0, t)! : 6,
                ),
                _MiniTransportButton(
                  width: transportWidth,
                  height: transportHeight,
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
                          duration: !animate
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
                          child: shellChrome && !state.isPlaying
                              ? NoraFloatingPlayIcon(
                                  key: const ValueKey(false),
                                  size: playIconSize,
                                  color: tokens.colors.textPrimary,
                                )
                              : Icon(
                                  state.isPlaying
                                      ? Icons.pause_rounded
                                      : Icons.play_arrow_rounded,
                                  key: ValueKey(state.isPlaying),
                                  size: playIconSize,
                                  color: tokens.colors.textPrimary,
                                  applyTextScaling: shellChrome ? false : null,
                                ),
                        ),
                ),
                SizedBox(width: shellChrome ? lerpDouble(2.0, 0.0, t)! : 0),
                _MiniTransportButton(
                  width: shellChrome ? transportWidth : 36,
                  height: transportHeight,
                  semanticLabel: '下一首',
                  onTap: () {
                    HapticFeedback.lightImpact();
                    ref.read(playerProvider.notifier).next();
                  },
                  child: Icon(
                    Icons.skip_next_rounded,
                    size: nextIconSize,
                    color: tokens.colors.textPrimary.withValues(alpha: 0.90),
                    applyTextScaling: shellChrome ? false : null,
                  ),
                ),
              ],
            ),
          ),
          // 播放条底部内侧 2px 细播放进度条
          const Positioned(
            left: 18,
            right: 18,
            bottom: 0,
            height: 2,
            child: IgnorePointer(child: _MiniLinearProgressBar()),
          ),
        ],
      ),
    );
    if (shellChrome) {
      return NoraFloatingGlass(
        enableBlur: NoraFloatingGlass.blurEnabledOf(context),
        interactiveTouch: animate,
        height: glassHeight,
        child: content,
      );
    }
    return Align(
      alignment: Alignment.bottomCenter,
      heightFactor: 1.0,
      child: NoraLiquidGlassSurface(
        intensity: GlassIntensity.medium,
        isPill: true,
        interactiveTouch: animate,
        floatingShadow: true,
        width: barWidth,
        constraints: const BoxConstraints(minHeight: 54),
        padding: EdgeInsets.zero,
        tint: noraFloatingCapsuleTint(tokens),
        child: content,
      ),
    );
  }
}

class _MiniPlayerArtwork extends StatefulWidget {
  const _MiniPlayerArtwork({
    required this.dimension,
    required this.position,
    required this.duration,
    required this.rate,
    required this.animate,
    required this.spinPeriod,
    required this.cover,
  });

  final double dimension;
  final Duration position;
  final Duration? duration;
  final double rate;
  final bool animate;
  final Duration spinPeriod;
  final Widget cover;

  double get progress {
    final total = duration;
    if (total == null || total <= Duration.zero) return 0;
    return (position.inMicroseconds / total.inMicroseconds).clamp(0.0, 1.0);
  }

  @override
  State<_MiniPlayerArtwork> createState() => _MiniPlayerArtworkState();
}

class _MiniPlayerArtworkState extends State<_MiniPlayerArtwork>
    with TickerProviderStateMixin {
  late final AnimationController _spin = AnimationController(vsync: this);
  late final AnimationController _progress = AnimationController(
    vsync: this,
    value: widget.progress,
  );

  @override
  void initState() {
    super.initState();
    if (widget.animate) _spin.repeat(period: widget.spinPeriod);
  }

  @override
  void didUpdateWidget(_MiniPlayerArtwork oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.animate) {
      if (_spin.isAnimating) _spin.stop();
    } else if (!_spin.isAnimating ||
        widget.spinPeriod != oldWidget.spinPeriod) {
      _spin.repeat(period: widget.spinPeriod);
    }

    if (widget.position == oldWidget.position &&
        widget.duration == oldWidget.duration &&
        widget.animate == oldWidget.animate) {
      return;
    }

    final target = widget.progress;
    final delta = widget.position - oldWidget.position;
    final sampleInterval = Duration(
      microseconds: (delta.inMicroseconds / widget.rate).round(),
    );
    // 正常播放在相邻位置之间逐帧插值，兼容本地直放每秒一次的更新。
    // 切歌、暂停、缓冲和明显的进度跳转直接使用最新位置。
    if (widget.animate &&
        oldWidget.animate &&
        widget.duration == oldWidget.duration &&
        target > _progress.value &&
        sampleInterval > Duration.zero &&
        sampleInterval <= const Duration(milliseconds: 1100)) {
      _progress.animateTo(target, duration: sampleInterval);
    } else {
      _progress.value = target;
    }
  }

  @override
  void dispose() {
    _spin.dispose();
    _progress.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = NoraTokens.of(context);
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final outerDimension = widget.dimension + 4;
    final ringDimension = widget.dimension + 3;
    return SizedBox.square(
      dimension: outerDimension,
      child: Stack(
        alignment: Alignment.center,
        children: [
          NoraHero(
            tag: 'nora-active-player-artwork',
            borderRadius: BorderRadius.circular(999),
            child: ClipOval(
              child: RepaintBoundary(
                child: reduceMotion
                    ? widget.cover
                    : RotationTransition(turns: _spin, child: widget.cover),
              ),
            ),
          ),
          IgnorePointer(
            child: SizedBox.square(
              dimension: ringDimension,
              child: RepaintBoundary(
                child: AnimatedBuilder(
                  animation: _progress,
                  builder: (context, child) => CircularProgressIndicator(
                    value: _progress.value,
                    strokeWidth:
                        tokens.components.miniPlayer.orbProgressThickness,
                    strokeCap: StrokeCap.round,
                    backgroundColor: tokens.brightness == Brightness.dark
                        ? Colors.white.withValues(alpha: 0.12)
                        : Colors.black.withValues(alpha: 0.07),
                    color: tokens.colors.accent,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 迷你播放胶囊右侧的轻量播控按钮。
class _MiniTransportButton extends StatelessWidget {
  const _MiniTransportButton({
    required this.width,
    required this.height,
    required this.semanticLabel,
    required this.onTap,
    required this.child,
  });

  final double width;
  final double height;
  final String semanticLabel;
  final VoidCallback? onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final isDark = NoraTokens.of(context).brightness == Brightness.dark;
    return Semantics(
      button: true,
      label: semanticLabel,
      child: Material(
        type: MaterialType.transparency,
        child: InkResponse(
          splashFactory: NoSplash.splashFactory,
          splashColor: Colors.transparent,
          hoverColor: Colors.transparent,
          highlightColor: isDark
              ? Colors.white.withValues(alpha: 0.14)
              : Colors.black.withValues(alpha: 0.06),
          onTap: onTap,
          radius: 20,
          child: SizedBox(
            width: width,
            height: height,
            child: Center(child: child),
          ),
        ),
      ),
    );
  }
}

/// 迷你播放条底部内侧的 2px 细播放进度条。
class _MiniLinearProgressBar extends ConsumerWidget {
  const _MiniLinearProgressBar();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = NoraTokens.of(context);
    final progressSelector = playerProvider.select(
      (state) => (
        state.playbackPosition ?? Duration(seconds: state.progress),
        state.duration,
      ),
    );
    final (position, duration) = noraIsVisible(context, ref)
        ? ref.watch(progressSelector)
        : ref.read(progressSelector);
    final ratio = duration == null || duration <= Duration.zero
        ? 0.0
        : (position.inMicroseconds / duration.inMicroseconds).clamp(0.0, 1.0);

    return ClipRRect(
      borderRadius: BorderRadius.circular(2),
      child: ColoredBox(
        color: tokens.colors.textTertiary.withValues(alpha: 0.18),
        child: Align(
          alignment: AlignmentDirectional.centerStart,
          child: FractionallySizedBox(
            widthFactor: ratio,
            heightFactor: 1,
            child: ColoredBox(color: tokens.colors.accent),
          ),
        ),
      ),
    );
  }
}
