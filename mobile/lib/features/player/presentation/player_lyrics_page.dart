import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/domain/models/lyrics.dart';
import 'package:noramusic/features/player/domain/playback_queue_item.dart';
import 'package:noramusic/features/player/presentation/player_artwork.dart';
import 'package:noramusic/features/player/presentation/player_backdrop.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';
import 'package:noramusic/features/player/presentation/player_lyrics_status.dart';
import 'package:noramusic/features/player/presentation/player_sheets.dart';
import 'package:noramusic/features/player/presentation/player_transport_controls.dart';
import 'package:noramusic/features/settings/application/appearance_controller.dart';
import 'package:noramusic/theme/theme_controller.dart';
import 'package:noramusic/features/player/presentation/centered_lyrics.dart';
import 'package:noramusic/routing/route_pages.dart';
import 'package:noramusic/theme/tokens/player_scene_tokens.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

class PlayerLyricsPage extends ConsumerStatefulWidget {
  const PlayerLyricsPage({super.key});

  @override
  ConsumerState<PlayerLyricsPage> createState() => _PlayerLyricsPageState();
}

class _PlayerLyricsPageState extends ConsumerState<PlayerLyricsPage> {
  int _fontIndex = 1;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final playerTokens = tokens.player;
    final isDark = tokens.brightness == Brightness.dark;
    final state = ref.watch(playerProvider);
    final track =
        state.currentTrack ??
        (state.catalogTrack == null
            ? null
            : PlaybackQueueItem(
                track: state.catalogTrack!,
                catalogTrack: state.catalogTrack,
              ));
    if (track == null) return _empty(context, tokens);
    final catalogTrack = state.catalogTrack;
    final lyrics = state.lyrics;
    final progress = state.progress;
    final playbackPosition =
        state.playbackPosition ?? Duration(seconds: progress);
    final duration = state.duration?.inSeconds ?? track.duration.inSeconds;
    final lines = lyrics?.lines ?? const <LyricLine>[];
    final translations = lyrics?.translatedLines ?? const <LyricLine>[];
    final artwork = playerArtwork(
      ref,
      original: catalogTrack,
      resource: state.resourceTrack,
    );
    final backgroundScene = resolveAppearancePlayerScene(
      appearanceScene: playerTokens.scene,
      themeScene: ref.watch(activeThemeProvider).tokens.player.scene,
      hasArtwork: artwork.image != null || artwork.fallback != null,
    );
    final lyricsStyle = backgroundScene.lyrics;
    final fade = lyricsStyle.fadeEdge;
    final palette = playerPalette(ref, artwork.image, track.coverGradient);
    final personalizedBackground = appearancePersonalizedBackground(tokens);
    // 歌词页遮罩:径向渐变,圆心较深地混入封面主色、向外压深,
    // 衬托歌词文字;无取色时回退为主题 token 的线性明暗遮罩。
    // 主题包自带背景图(mode == image)时不混封面色——背景已由主题
    // 决定,再叠加歌曲取色会污染主题画面。
    final backgroundSpec =
        ((playerTokens.scene.preset == PlayerPreset.coverFocus ||
                    playerTokens.scene.preset == PlayerPreset.coverOnly) &&
                personalizedBackground != null)
            ? personalizedBackground
            : backgroundScene.lyricsBackground ?? backgroundScene.background;
    final hasThemeImage = backgroundSpec.mode == PlayerBackgroundMode.image &&
        backgroundSpec.backgroundImage != null;
    final overlayStart = Color(
      isDark
          ? playerTokens.lyricsDarkOverlayStart
          : playerTokens.lyricsLightOverlayStart,
    );
    final overlayEnd = Color(
      isDark
          ? playerTokens.lyricsDarkOverlayEnd
          : playerTokens.lyricsLightOverlayEnd,
    );
    final Gradient overlay = palette.isEmpty || hasThemeImage
        ? LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [overlayStart, overlayEnd],
          )
        : RadialGradient(
            center: const Alignment(0, -0.2),
            radius: 1.3,
            stops: const [0.0, 0.6, 1.0],
            colors: [
              Color.lerp(overlayStart, palette.first, 0.5)!,
              Color.lerp(overlayEnd, palette.first, 0.28)!,
              Color.lerp(overlayEnd, palette.first, 0.15)!,
            ],
          );

    return Scaffold(
      body: Stack(
        children: [
          Positioned.fill(
            child: PlayerBackdrop(
              spec: backgroundSpec,
              colors: palette,
              overlay: overlay,
              blur: playerTokens.lyricsBackgroundBlur,
              imageOpacity: tokens.backgroundImageOpacity,
              image: artwork.image,
              fallbackImage: artwork.fallback,
              animate:
                  state.isPlaying && !MediaQuery.disableAnimationsOf(context),
            ),
          ),
          SafeArea(
            child: Column(
              children: [
                SizedBox(
                  height: playerTokens.lyricsTopBarHeight,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      _TopButton(
                        icon: Icons.expand_more,
                        onTap: () => routeBack(context, '/player'),
                      ),
                      Text(
                        catalogTrack?.title ?? track.title,
                        style: tokens.typo.body.copyWith(
                          fontSize: playerTokens.lyricsTitleFontSize,
                          fontWeight: FontWeight.w700,
                          color: tokens.colors.textPrimary,
                        ),
                      ),
                      _TopButton(
                        icon: Icons.text_fields,
                        onTap: () =>
                            setState(() => _fontIndex = (_fontIndex + 1) % 3),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: ShaderMask(
                    shaderCallback: (rect) => LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: const [
                        Colors.transparent,
                        Colors.white,
                        Colors.white,
                        Colors.transparent,
                      ],
                      stops: [0, fade, 1 - fade, 1],
                    ).createShader(rect),
                    child: state.lyricsLoading
                        ? const Center(child: CircularProgressIndicator())
                        : state.lyricsError != null || lines.isEmpty
                        ? Center(
                            child: PlayerLyricsStatus(
                              message: state.lyricsError ?? '暂无歌词',
                              onRetry: () => ref
                                  .read(playerProvider.notifier)
                                  .retryLyrics(),
                            ),
                          )
                        : CenteredLyrics(
                            lines: lines,
                            translations: translations,
                            style: lyricsStyle,
                            position: playbackPosition,
                            fontSize: _fontIndex == 0
                                ? playerTokens.lyricsFontSizeSmall
                                : _fontIndex == 1
                                ? playerTokens.lyricsFontSizeMedium
                                : playerTokens.lyricsFontSizeLarge,
                            onSeek: (position) {
                              final duration = state.duration;
                              if (duration == null ||
                                  duration <= Duration.zero) {
                                return;
                              }
                              ref
                                  .read(playerProvider.notifier)
                                  .seekTo(
                                    position.inMicroseconds /
                                        duration.inMicroseconds,
                                  );
                            },
                            onSwipeBack: () => context.go('/player'),
                          ),
                  ),
                ),
                _LyricsPlaybackControls(
                  state: state,
                  progress: progress,
                  duration: duration,
                  onSeek: (fraction) =>
                      ref.read(playerProvider.notifier).seekTo(fraction),
                  onPrevious: () => ref.read(playerProvider.notifier).prev(),
                  onNext: () => ref.read(playerProvider.notifier).next(),
                  onTogglePlay: () =>
                      ref.read(playerProvider.notifier).togglePlay(),
                  onCycleMode: () =>
                      ref.read(playerProvider.notifier).cycleMode(),
                  onShowQueue: () => showQueueSheet(context),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _empty(BuildContext context, NoraThemeTokens tokens) => Scaffold(
    body: Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.music_off_outlined,
            size: 56,
            color: tokens.colors.textSecondary,
          ),
          const SizedBox(height: 12),
          Text(
            '暂无正在播放的歌曲',
            style: TextStyle(color: tokens.colors.textSecondary),
          ),
        ],
      ),
    ),
  );
}

class _LyricsPlaybackControls extends StatelessWidget {
  const _LyricsPlaybackControls({
    required this.state,
    required this.progress,
    required this.duration,
    required this.onSeek,
    required this.onPrevious,
    required this.onNext,
    required this.onTogglePlay,
    required this.onCycleMode,
    required this.onShowQueue,
  });

  final PlayerState state;
  final int progress;
  final int duration;
  final ValueChanged<double> onSeek;
  final VoidCallback onPrevious;
  final VoidCallback onNext;
  final VoidCallback onTogglePlay;
  final VoidCallback onCycleMode;
  final VoidCallback onShowQueue;

  @override
  Widget build(BuildContext context) {
    final hasTrack = state.currentTrack != null || state.catalogTrack != null;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final iconColor = isDark
        ? const Color(0xFFDDE0E6)
        : const Color(0xFF25282D);
    final secondaryColor = isDark
        ? const Color(0xFFB5BAC2)
        : const Color(0xFF555A61);

    return PlayerControlsSection(
      progress: _LyricsProgressBar(
        current: progress,
        duration: duration,
        enabled: hasTrack && !state.isLoading,
        onSeek: onSeek,
      ),
      controls: PlayerTransportControls(
        mode: state.mode,
        isPlaying: state.isPlaying,
        isLoading: state.isLoading,
        enabled: hasTrack,
        primaryColor: iconColor,
        secondaryColor: secondaryColor,
        onCycleMode: onCycleMode,
        onPrevious: onPrevious,
        onTogglePlay: onTogglePlay,
        onNext: onNext,
        onShowQueue: onShowQueue,
      ),
    );
  }
}

class _LyricsProgressBar extends StatefulWidget {
  const _LyricsProgressBar({
    required this.current,
    required this.duration,
    required this.enabled,
    required this.onSeek,
  });

  final int current;
  final int duration;
  final bool enabled;
  final ValueChanged<double> onSeek;

  @override
  State<_LyricsProgressBar> createState() => _LyricsProgressBarState();
}

class _LyricsProgressBarState extends State<_LyricsProgressBar> {
  double? _dragValue;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final value =
        _dragValue ??
        (widget.duration <= 0
            ? 0.0
            : (widget.current / widget.duration).clamp(0.0, 1.0));
    final current = ((widget.duration * value).round()).clamp(
      0,
      widget.duration,
    );

    return Row(
      children: [
        Text(
          _formatTime(current),
          style: tokens.typo.label.copyWith(
            fontSize: 12,
            color: tokens.colors.textSecondary,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        SizedBox(width: tokens.space.xs),
        Expanded(
          child: SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 3,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 5),
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
              activeTrackColor: tokens.colors.accent,
              inactiveTrackColor: tokens.colors.hairlineStrong.withValues(
                alpha: 0.28,
              ),
              thumbColor: tokens.colors.accent,
              overlayColor: tokens.colors.accent.withValues(alpha: 0.14),
            ),
            child: Slider(
              value: value,
              min: 0,
              max: 1,
              onChanged: widget.enabled
                  ? (next) => setState(() => _dragValue = next)
                  : null,
              onChangeEnd: widget.enabled
                  ? (next) {
                      widget.onSeek(next);
                      setState(() => _dragValue = null);
                    }
                  : null,
            ),
          ),
        ),
        SizedBox(width: tokens.space.xs),
        Text(
          widget.duration > 0 ? _formatTime(widget.duration) : '--:--',
          style: tokens.typo.label.copyWith(
            fontSize: 12,
            color: tokens.colors.textSecondary,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}

String _formatTime(int seconds) {
  final minutes = seconds ~/ 60;
  final remainder = seconds % 60;
  return '$minutes:${remainder.toString().padLeft(2, '0')}';
}

class _TopButton extends StatelessWidget {
  const _TopButton({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final playerTokens = tokens.player;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: playerTokens.lyricsTopButtonSize,
        height: playerTokens.lyricsTopButtonSize,
        margin: EdgeInsets.symmetric(
          horizontal: playerTokens.lyricsTopButtonMargin,
        ),
        decoration: BoxDecoration(
          color: tokens.colors.surface,
          shape: BoxShape.circle,
          border: Border.all(color: tokens.colors.hairline),
        ),
        alignment: Alignment.center,
        child: Icon(
          icon,
          size: playerTokens.lyricsTopButtonIconSize,
          color: tokens.colors.textPrimary,
        ),
      ),
    );
  }
}
