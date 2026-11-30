import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/designsystem/nora_buttons.dart';
import 'package:noramusic/domain/models/lyrics.dart';
import 'package:noramusic/features/player/domain/playback_queue_item.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';
import 'package:noramusic/features/player/presentation/player_sheets.dart';
import 'package:noramusic/features/player/presentation/player_transport_controls.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// 播放器内封面与歌词切换时固定的底部控制区。
class PlayerBottomControls extends ConsumerWidget {
  const PlayerBottomControls({
    super.key,
    required this.state,
    required this.track,
    required this.darkBackdrop,
    required this.onShowMore,
    this.onOpenLyrics,
    this.lyricPreviewTransition,
    this.onModeChanged,
    this.seekEnabled = true,
  });

  final PlayerState state;
  final PlaybackQueueItem track;
  final bool darkBackdrop;
  final VoidCallback onShowMore;
  final VoidCallback? onOpenLyrics;
  final Widget Function(Widget preview)? lyricPreviewTransition;
  final ValueChanged<PlaybackMode>? onModeChanged;
  final bool seekEnabled;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final catalogTrack = state.catalogTrack;
    final title = catalogTrack?.title ?? track.title;
    final artist = catalogTrack == null
        ? track.artist
        : catalogTrack.artists.map((item) => item.name).join(' / ');
    final favoriteKey = catalogTrack?.key.toString() ?? track.id;
    final duration = state.duration?.inSeconds ?? 0;
    final lyric = _activeLyricText(
      state.lyrics?.lines ?? const <LyricLine>[],
      state.playbackPosition ?? Duration(seconds: state.progress),
    );
    final playbackError = state.playbackError;

    return LayoutBuilder(
      builder: (layoutContext, constraints) {
        final tokens = NoraTokens.of(layoutContext);
        final layout = PlayerControlLayout.forWidth(
          constraints.maxWidth,
          tokens,
        );
        final contentPadding = EdgeInsets.symmetric(
          horizontal: layout.tapOutset,
        );
        final compactHeight = MediaQuery.sizeOf(layoutContext).height < 480;
        final primaryText = playerTextColor(darkBackdrop, isPrimary: true);
        final secondaryText = playerTextColor(darkBackdrop, isPrimary: false);
        final titleStyle = compactHeight
            ? tokens.typo.heading
            : tokens.typo.title;
        final artistStyle = compactHeight
            ? tokens.typo.caption
            : tokens.typo.body;
        final preview = _PlayerLyricPreview(
          text: lyric,
          style: tokens.typo.caption.copyWith(
            color: secondaryText,
            fontWeight: FontWeight.w500,
          ),
          onTap: onOpenLyrics,
        );

        return Padding(
          padding: EdgeInsets.fromLTRB(
            layout.buttonRowInset,
            compactHeight ? tokens.space.xxs : tokens.space.lg,
            layout.buttonRowInset,
            compactHeight
                ? tokens.space.xs
                : tokens.player.topBarPaddingBottom +
                      tokens.space.xxl +
                      tokens.space.xs,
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
              SizedBox(
                height: compactHeight ? tokens.space.xs : tokens.space.sm,
              ),
              Row(
                children: [
                  Expanded(
                    child: Padding(
                      padding: EdgeInsets.only(
                        left: layout.tapOutset,
                        right: math.max(
                          0.0,
                          tokens.space.lg - layout.tapOutset,
                        ),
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
                    ref,
                    tokens: tokens,
                    layout: layout,
                    favorite: state.favorites.contains(favoriteKey),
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
                child: PlayerProgressBar(
                  key: ValueKey(track.id),
                  current: state.progress,
                  duration: duration,
                  enabled: seekEnabled && duration > 0,
                  darkBackdrop: darkBackdrop,
                  onSeek: (f) => ref.read(playerProvider.notifier).seekTo(f),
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
                primaryColor: _primaryControlColor(darkBackdrop),
                secondaryColor: _secondaryControlColor(darkBackdrop),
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

  /// 构建对称的液态玻璃收藏与更多操作按钮。
  Widget _buildTrackActionButtons(
    WidgetRef ref, {
    required NoraThemeTokens tokens,
    required PlayerControlLayout layout,
    required bool favorite,
    required String favoriteKey,
  }) {
    final tint = darkBackdrop
        ? Colors.black.withValues(alpha: 0.26)
        : Colors.white.withValues(alpha: 0.52);
    final iconColor = _primaryControlColor(darkBackdrop);
    return layout.buttonPair(
      NoraGlassIconButton(
        icon: favorite ? Icons.favorite_rounded : Icons.favorite_border_rounded,
        size: layout.sideButtonSize,
        minTapSize: layout.sideTapSize,
        iconSize: tokens.player.sideIconSize,
        excludeFromBatch: true,
        semanticLabel: favorite ? '取消收藏' : '收藏歌曲',
        color: favorite ? tokens.colors.favorite : iconColor,
        tint: tint,
        onTap: () => ref.read(playerProvider.notifier).toggleFav(favoriteKey),
      ),
      NoraGlassIconButton(
        icon: Icons.more_horiz_rounded,
        size: layout.sideButtonSize,
        minTapSize: layout.sideTapSize,
        iconSize: tokens.player.sideIconSize,
        excludeFromBatch: true,
        tooltip: '更多选项',
        semanticLabel: '更多选项',
        color: iconColor,
        tint: tint,
        onTap: onShowMore,
      ),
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
      ? const Color(0xFF171717) // 浅色背景深色主文字
      : const Color(0xFF666666); // 浅色背景深色副文字
}

/// 播放控制区主按钮颜色（上一首/下一首）
Color _primaryControlColor(bool darkBackdrop) {
  return darkBackdrop ? const Color(0xFFE2E4E8) : const Color(0xFF202328);
}

/// 播放控制区次要按钮颜色（循环/队列）
Color _secondaryControlColor(bool darkBackdrop) {
  return darkBackdrop ? const Color(0xFFAEB3BB) : const Color(0xFF555A61);
}

/// 播放页当前应显示的歌词行:最后一个已开始的非空行。
String? _activeLyricText(List<LyricLine> lines, Duration position) {
  String? text;
  for (final line in lines) {
    if (line.start > position) break;
    if (line.text.trim().isNotEmpty) text = line.text;
  }
  return text;
}

/// 播放页单行歌词预览，点击切换到歌词视图。
class _PlayerLyricPreview extends StatelessWidget {
  const _PlayerLyricPreview({
    required this.text,
    required this.style,
    required this.onTap,
  });

  final String? text;
  final TextStyle style;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final value = text;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: value == null ? null : onTap,
      child: AnimatedSwitcher(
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
          value ?? ' ',
          key: ValueKey(value),
          maxLines: 1,
          softWrap: false,
          overflow: TextOverflow.ellipsis,
          style: style,
        ),
      ),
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
