import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/designsystem/animations/nora_motion.dart';
import 'package:noramusic/designsystem/nora_buttons.dart';
import 'package:noramusic/designsystem/skeleton/nora_skeleton.dart';
import 'package:noramusic/domain/models/lyrics.dart';
import 'package:noramusic/features/player/domain/playback_queue_item.dart';
import 'package:noramusic/features/player/presentation/centered_lyrics.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';
import 'package:noramusic/features/player/presentation/player_sheets.dart';
import 'package:noramusic/features/player/presentation/player_transport_controls.dart';
import 'package:noramusic/features/settings/application/appearance_controller.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// 播放器内封面与歌词切换时固定的底部控制区。
class PlayerBottomControls extends ConsumerWidget {
  const PlayerBottomControls({
    super.key,
    required this.track,
    required this.darkBackdrop,
    required this.onShowMore,
    this.onOpenLyrics,
    this.lyricPreviewTransition,
    this.onModeChanged,
    this.seekEnabled = true,
  });

  final PlaybackQueueItem track;
  final bool darkBackdrop;
  final VoidCallback onShowMore;
  final VoidCallback? onOpenLyrics;
  final Widget Function(Widget preview)? lyricPreviewTransition;
  final ValueChanged<PlaybackMode>? onModeChanged;
  final bool seekEnabled;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final style = ref.watch(
      appearanceControllerProvider.select(
        (settings) => settings.playbackControlsStyle,
      ),
    );
    final classic = style == PlaybackControlsStyle.classic;
    final state = ref.watch(
      playerProvider.select(
        (state) => (
          catalogTrack: state.catalogTrack,
          playbackError: state.playbackError,
          mode: state.mode,
          isPlaying: state.isPlaying,
          isLoading: state.isLoading,
        ),
      ),
    );
    final catalogTrack = state.catalogTrack;
    final title = catalogTrack?.title ?? track.title;
    final artist = catalogTrack == null
        ? track.artist
        : catalogTrack.artists.map((item) => item.name).join(' / ');
    final favoriteKey = catalogTrack?.key.toString() ?? track.id;
    final favorite = ref.watch(
      playerProvider.select((state) => state.favorites.contains(favoriteKey)),
    );
    final playbackError = state.playbackError;

    return LayoutBuilder(
      builder: (layoutContext, constraints) {
        final tokens = NoraTokens.of(layoutContext);
        final layout = classic
            ? PlayerControlLayout.classic(constraints.maxWidth, tokens)
            : PlayerControlLayout.forWidth(constraints.maxWidth, tokens);
        final contentPadding = EdgeInsets.symmetric(
          horizontal: layout.contentOutset,
        );
        final compactHeight = MediaQuery.sizeOf(layoutContext).height < 480;
        final foreground = playerControlForeground(tokens, darkBackdrop);
        final primaryText = classic
            ? playerTextColor(darkBackdrop, isPrimary: true)
            : foreground;
        final secondaryText = classic
            ? playerTextColor(darkBackdrop, isPrimary: false)
            : foreground.withValues(alpha: 0.65);
        final titleStyle = compactHeight
            ? tokens.typo.heading
            : tokens.typo.title;
        final artistStyle = compactHeight
            ? tokens.typo.caption
            : tokens.typo.body;
        final preview = Consumer(
          builder: (context, ref, _) {
            final visible = noraIsVisible(context, ref);
            final currentLine = playerProvider.select((state) {
              final lines = state.lyrics?.lines;
              return lines == null
                  ? null
                  : _activeLyricText(
                      lines,
                      state.playbackPosition ??
                          Duration(seconds: state.progress),
                    );
            });
            final lyric = visible
                ? ref.watch(currentLine)
                : ref.read(currentLine);
            var status = ' ';
            var loadingLyrics = false;
            if (!classic && lyric == null) {
              final (loading, error, lines) = ref.watch(
                playerProvider.select(
                  (state) => (
                    state.lyricsLoading,
                    state.lyricsError,
                    state.lyrics?.lines,
                  ),
                ),
              );
              loadingLyrics = loading && (lines?.isEmpty ?? true);
              status = error != null
                  ? '歌词暂不可用'
                  : lines?.any((line) => line.text.trim().isNotEmpty) == true
                  ? ' '
                  : '暂无歌词';
            }
            final style = tokens.typo.caption.copyWith(
              fontSize: 13.5,
              color: classic
                  ? secondaryText
                  : (darkBackdrop
                        ? foreground.withValues(alpha: 0.68)
                        : const Color(0xFF465368)),
              fontWeight: FontWeight.w500,
            );
            return NoraSkeletonTransition(
              loading: loadingLyrics,
              skeleton: SizedBox(
                width: tokens.space.huge * 3,
                child: NoraSkeletonGroup(
                  label: '加载歌词',
                  child: NoraSkeletonLine(
                    style: style,
                    widthFactors: const [1],
                  ),
                ),
              ),
              child: _PlayerLyricPreview(
                key: const ValueKey('player-lyric-preview'),
                text: lyric ?? status,
                style: style,
                accentColor: tokens.colors.accent,
                showIndicator: lyric != null,
                playing: state.isPlaying && visible,
                onTap: lyric == null ? null : onOpenLyrics,
              ),
            );
          },
        );
        final bottomPadding = classic
            ? tokens.player.topBarPaddingBottom +
                  tokens.space.xxl +
                  tokens.space.xs
            : tokens.space.xl;
        final lyricGap = classic ? tokens.space.md : tokens.space.lg;

        return Padding(
          padding: EdgeInsets.fromLTRB(
            layout.buttonRowInset,
            compactHeight ? tokens.space.xxs : tokens.space.lg,
            layout.buttonRowInset,
            compactHeight ? tokens.space.xs : bottomPadding,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: contentPadding,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: lyricPreviewTransition?.call(preview) ?? preview,
                ),
              ),
              SizedBox(height: compactHeight ? tokens.space.xs : lyricGap),
              Row(
                children: [
                  Expanded(
                    child: Padding(
                      padding: EdgeInsets.only(
                        left: layout.contentOutset,
                        right: classic
                            ? math.max(
                                0.0,
                                tokens.space.lg - layout.contentOutset,
                              )
                            : tokens.space.sm,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _FadingTrackTitle(
                            title,
                            style: titleStyle.copyWith(color: primaryText),
                          ),
                          SizedBox(
                            height: compactHeight
                                ? tokens.space.xxs
                                : tokens.player.titleGap,
                          ),
                          GestureDetector(
                            onTap: () => _goArtist(context, track),
                            child: Text(
                              artist,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: artistStyle.copyWith(color: secondaryText),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  _buildTrackActionButtons(
                    layoutContext,
                    ref,
                    tokens: tokens,
                    layout: layout,
                    foreground: foreground,
                    favorite: favorite,
                    favoriteKey: favoriteKey,
                  ),
                ],
              ),
              if (playbackError != null)
                Padding(
                  padding: contentPadding.copyWith(top: tokens.space.sm),
                  child: Text(
                    playbackError,
                    maxLines: 2,
                    textAlign: TextAlign.center,
                    style: tokens.typo.caption.copyWith(
                      color: tokens.colors.warning,
                    ),
                  ),
                ),
              Padding(
                padding: contentPadding,
                child: Consumer(
                  builder: (context, ref, _) {
                    final progress = playerProvider.select(
                      (state) =>
                          (state.progress, state.duration?.inSeconds ?? 0),
                    );
                    final (current, duration) = noraIsVisible(context, ref)
                        ? ref.watch(progress)
                        : ref.read(progress);
                    return PlayerProgressBar(
                      key: ValueKey(track.id),
                      current: current,
                      duration: duration,
                      enabled: seekEnabled && duration > 0,
                      darkBackdrop: darkBackdrop,
                      classic: classic,
                      onSeek: (f) =>
                          ref.read(playerProvider.notifier).seekTo(f),
                    );
                  },
                ),
              ),
              SizedBox(
                height: compactHeight ? tokens.space.xs : tokens.space.lg,
              ),
              PlayerTransportControls(
                layout: layout,
                mode: state.mode,
                isPlaying: state.isPlaying,
                isLoading: state.isLoading,
                darkBackdrop: darkBackdrop,
                onCycleMode: () {
                  ref.read(playerProvider.notifier).cycleMode();
                  onModeChanged?.call(ref.read(playerProvider).mode);
                },
                onPrevious: () => ref.read(playerProvider.notifier).prev(),
                onTogglePlay: () =>
                    ref.read(playerProvider.notifier).togglePlay(),
                onNext: () => ref.read(playerProvider.notifier).next(),
                onShowQueue: () => showQueueSheet(context),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildTrackActionButtons(
    BuildContext context,
    WidgetRef ref, {
    required NoraTokens tokens,
    required PlayerControlLayout layout,
    required Color foreground,
    required bool favorite,
    required String favoriteKey,
  }) {
    final glassButtonSize = layout.glassButtonSize;
    final iconColor = glassButtonSize == null
        ? foreground.withValues(alpha: 0.85)
        : classicPlayerControlColor(darkBackdrop);
    final iconSize = tokens.player.sideIconSize;

    Widget actionButton(
      IconData icon,
      String tooltip,
      Color color,
      VoidCallback onPressed, {
      bool? selected,
    }) {
      if (glassButtonSize != null) {
        return NoraGlassIconButton(
          icon: icon,
          size: glassButtonSize,
          minTapSize: layout.sideTapSize,
          iconSize: iconSize,
          excludeFromBatch: true,
          tooltip: tooltip,
          color: color,
          tint: darkBackdrop
              ? Colors.black.withValues(alpha: 0.26)
              : Colors.white.withValues(alpha: 0.52),
          onTap: onPressed,
        );
      }
      final glyph = Icon(
        icon,
        key: selected == null ? null : ValueKey(selected),
        size: iconSize,
        color: color,
      );
      return PlayerControlButton(
        tooltip: tooltip,
        isSelected: selected,
        foreground: foreground,
        size: layout.sideTapSize,
        onPressed: onPressed,
        icon: selected == null
            ? glyph
            : AnimatedSwitcher(
                duration: MotionDurations.resolve(
                  context,
                  MotionDurations.micro,
                ),
                transitionBuilder: (child, animation) => FadeTransition(
                  opacity: animation,
                  child: ScaleTransition(
                    scale: animation.drive(
                      Tween<double>(
                        begin: 0.86,
                        end: 1.0,
                      ).chain(CurveTween(curve: MotionSpring.interactiveCurve)),
                    ),
                    child: child,
                  ),
                ),
                child: glyph,
              ),
      );
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: layout.trackActionGap,
      children: [
        actionButton(
          favorite ? Icons.favorite_rounded : Icons.favorite_border_rounded,
          favorite ? '取消收藏' : '收藏歌曲',
          favorite ? tokens.colors.favorite : iconColor,
          () => ref.read(playerProvider.notifier).toggleFav(favoriteKey),
          selected: favorite,
        ),
        actionButton(Icons.more_horiz_rounded, '更多选项', iconColor, onShowMore),
      ],
    );
  }
}

/// 跳转首个歌手艺人页;无远端歌手 ID 时不做导航。
void _goArtist(BuildContext context, PlaybackQueueItem track) {
  final artist = track.track.artists.firstOrNull;
  final source = artist?.sourceCode ?? track.track.key.sourceCode;
  final remoteId = artist?.remoteId;
  if (remoteId == null || remoteId.isEmpty) return;
  context.push('/artist/${Uri.encodeComponent('$source:$remoteId')}');
}

/// 根据背景明暗返回播放页文字颜色。[darkBackdrop] 由 scene.foreground 或
/// 主题亮度决定:背景遮罩偏暗时用浅色文字,保证任何封面下都清晰可读。
Color playerTextColor(bool darkBackdrop, {required bool isPrimary}) {
  if (darkBackdrop) {
    return isPrimary
        ? const Color(0xFFF7F6F3) // 深色背景浅色主文字
        : const Color(0xFFD4D6DB); // 深色背景浅色副文字
  }
  return isPrimary
      ? const Color(0xFF1A222E) // 浅色雾霾蓝背景深色主文字
      : const Color(0xFF525E70); // 浅色雾霾蓝背景深色副文字
}

/// 播放页当前应显示的歌词行:最后一个已开始的非空行。
String? _activeLyricText(List<LyricLine> lines, Duration position) {
  for (var index = lyricIndexAt(lines, position); index >= 0; index--) {
    final text = lines[index].text;
    if (text.trim().isNotEmpty) return text;
  }
  return null;
}

/// 播放页单行歌词预览，点击切换到歌词视图。
class _PlayerLyricPreview extends StatelessWidget {
  const _PlayerLyricPreview({
    super.key,
    required this.text,
    required this.style,
    required this.accentColor,
    required this.showIndicator,
    required this.playing,
    required this.onTap,
  });

  final String text;
  final TextStyle style;
  final Color accentColor;
  final bool showIndicator;
  final bool playing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final textWidget = AnimatedSwitcher(
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 220),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      layoutBuilder: (currentChild, previousChildren) => Stack(
        alignment: Alignment.centerLeft,
        children: [...previousChildren, ?currentChild],
      ),
      child: Text(
        text,
        key: ValueKey(text),
        maxLines: 1,
        softWrap: false,
        overflow: TextOverflow.ellipsis,
        style: style,
      ),
    );

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showIndicator) ...[
            _LyricPlaybackIndicator(color: accentColor, playing: playing),
            const SizedBox(width: 7),
          ],
          Flexible(child: textWidget),
          if (showIndicator && onTap != null) ...[
            const SizedBox(width: 3),
            Icon(
              Icons.chevron_right_rounded,
              size: 15,
              color: (style.color ?? accentColor).withValues(alpha: 0.55),
            ),
          ],
        ],
      ),
    );
  }
}

/// 保留三根竖条的剪影，随播放状态切换透明度。
class _LyricPlaybackIndicator extends StatelessWidget {
  const _LyricPlaybackIndicator({required this.color, required this.playing});

  final Color color;
  final bool playing;

  @override
  Widget build(BuildContext context) {
    final barDecoration = BoxDecoration(
      color: color.withValues(alpha: playing ? 0.92 : 0.45),
      borderRadius: BorderRadius.circular(2),
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      spacing: 2,
      children: [
        for (final height in const [7.0, 11.0, 4.0])
          Container(width: 2, height: height, decoration: barDecoration),
      ],
    );
  }
}

class _FadingTrackTitle extends StatelessWidget {
  const _FadingTrackTitle(this.title, {required this.style});

  final String title;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final text = Text(
      title,
      maxLines: 1,
      softWrap: false,
      overflow: TextOverflow.clip,
      style: style,
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        var effectiveStyle = DefaultTextStyle.of(context).style.merge(style);
        if (MediaQuery.boldTextOf(context)) {
          effectiveStyle = effectiveStyle.copyWith(fontWeight: FontWeight.bold);
        }
        final painter = TextPainter(
          text: TextSpan(text: title, style: effectiveStyle),
          maxLines: 1,
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
          locale: Localizations.maybeLocaleOf(context),
        )..layout();
        final overflows = painter.width > constraints.maxWidth;
        painter.dispose();
        if (!overflows) return text;
        return ShaderMask(
          blendMode: BlendMode.dstIn,
          shaderCallback: const LinearGradient(
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
            colors: [Colors.white, Colors.transparent],
            stops: [0.85, 1.0],
          ).createShader,
          child: text,
        );
      },
    );
  }
}
