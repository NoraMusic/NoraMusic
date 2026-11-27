import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/designsystem/nora_buttons.dart';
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

/// 全屏歌词页：播放界面的独立路由页面，展示居中滚动歌词与底部播放控制。
class PlayerLyricsPage extends ConsumerStatefulWidget {
  /// 创建全屏歌词页。
  const PlayerLyricsPage({super.key});

  /// 创建全屏歌词页状态。
  @override
  ConsumerState<PlayerLyricsPage> createState() => _PlayerLyricsPageState();
}

/// 歌词页状态：维护字号档位并组装背景、遮罩与歌词滚动区。
class _PlayerLyricsPageState extends ConsumerState<PlayerLyricsPage> {
  /// 歌词字号档位索引，在 小/中/大 三档间循环切换。
  int _fontIndex = 1;

  /// 组装背景层、歌词遮罩、顶栏、居中歌词与底部播放控制。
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
    final palette = playerPalette(ref, artwork.image, track.coverGradient);
    final personalizedBackground = appearancePersonalizedBackground(tokens);
    final darkBackdrop = switch (backgroundScene.foreground) {
      PlayerForeground.light => true,
      PlayerForeground.dark => false,
      PlayerForeground.auto => isDark,
    };
    final vibrantPalette = vibrantPlayerPalette(
      palette,
      tokens.colors.accent,
      isDark: darkBackdrop,
    );
    // 歌词页遮罩:主题包自带背景图(mode == image)时强制足够模糊 + 磨砂遮罩,
    // 防止背景人物/纹饰抢夺歌词视线;其余模式使用高通透度的封面取色径向光晕。
    final backgroundSpec =
        ((playerTokens.scene.preset == PlayerPreset.coverFocus ||
                    playerTokens.scene.preset == PlayerPreset.coverOnly) &&
                personalizedBackground != null)
            ? personalizedBackground
            : backgroundScene.lyricsBackground ?? backgroundScene.background;
    final hasThemeImage = backgroundSpec.mode == PlayerBackgroundMode.image &&
        backgroundSpec.backgroundImage != null;
    final effectiveSpec = hasThemeImage
        ? PlayerBackgroundSpec(
            mode: backgroundSpec.mode,
            flow: backgroundSpec.flow,
            flowDuration: backgroundSpec.flowDuration,
            colors: backgroundSpec.colors,
            backgroundImage: backgroundSpec.backgroundImage,
            imageBlur: math.max(backgroundSpec.imageBlur, 26.0),
          )
        : backgroundSpec;
    final Gradient overlay = hasThemeImage
        ? LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: darkBackdrop
                ? const [Color(0xBD090B10), Color(0xDB090B10)]
                : [
                    tokens.colors.canvas.withValues(alpha: 0.72),
                    tokens.colors.canvas.withValues(alpha: 0.86),
                  ],
          )
        : RadialGradient(
            center: const Alignment(0, -0.2),
            radius: 1.3,
            stops: const [0.0, 0.55, 1.0],
            colors: darkBackdrop
                ? [
                    Color.lerp(
                      Color(playerTokens.darkBackgroundBase),
                      vibrantPalette.first,
                      0.45,
                    )!.withValues(alpha: 0.66),
                    Color(playerTokens.darkBackgroundBase).withValues(
                      alpha: 0.76,
                    ),
                    Color(playerTokens.darkBackgroundBase).withValues(
                      alpha: 0.84,
                    ),
                  ]
                : [
                    Color.lerp(
                      Color(playerTokens.lightBackgroundBase),
                      vibrantPalette.first,
                      0.42,
                    )!.withValues(alpha: 0.56),
                    Color(playerTokens.lightBackgroundBase).withValues(
                      alpha: 0.68,
                    ),
                    Color(playerTokens.lightBackgroundBase).withValues(
                      alpha: 0.76,
                    ),
                  ],
          );

    return Scaffold(
      body: Stack(
        children: [
          Positioned.fill(
            child: PlayerBackdrop(
              spec: effectiveSpec,
              colors: vibrantPalette,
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
                        darkBackdrop: darkBackdrop,
                        onTap: () => routeBack(context, '/player'),
                      ),
                      Text(
                        catalogTrack?.title ?? track.title,
                        style: tokens.typo.body.copyWith(
                          fontSize: playerTokens.lyricsTitleFontSize,
                          fontWeight: FontWeight.w700,
                          color: darkBackdrop
                              ? const Color(0xFFF7F6F3)
                              : tokens.colors.textPrimary,
                        ),
                      ),
                      _TopButton(
                        icon: Icons.text_fields,
                        darkBackdrop: darkBackdrop,
                        onTap: () =>
                            setState(() => _fontIndex = (_fontIndex + 1) % 3),
                      ),
                    ],
                  ),
                ),
                Expanded(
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
                          darkBackdrop: darkBackdrop,
                          position: playbackPosition,
                          fontSize: _fontIndex == 0
                              ? playerTokens.lyricsFontSizeSmall
                              : _fontIndex == 1
                              ? playerTokens.lyricsFontSizeMedium
                              : playerTokens.lyricsFontSizeLarge,
                          onSeek: (position) {
                            final duration = state.duration;
                            if (duration == null || duration <= Duration.zero) {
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
                _LyricsPlaybackControls(
                  state: state,
                  progress: progress,
                  duration: duration,
                  darkBackdrop: darkBackdrop,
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

  /// 无歌曲时歌词页的空态占位。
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

/// 歌词页底部的播放控制区：进度条加上一组传输按钮，回调由上层注入。
class _LyricsPlaybackControls extends StatelessWidget {
  const _LyricsPlaybackControls({
    required this.state,
    required this.progress,
    required this.duration,
    required this.darkBackdrop,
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
  final bool darkBackdrop;
  final ValueChanged<double> onSeek;
  final VoidCallback onPrevious;
  final VoidCallback onNext;
  final VoidCallback onTogglePlay;
  final VoidCallback onCycleMode;
  final VoidCallback onShowQueue;

  /// 复用播放页的控制分区布局，配色按背景明暗适配。
  @override
  Widget build(BuildContext context) {
    final hasTrack = state.currentTrack != null || state.catalogTrack != null;
    final iconColor = darkBackdrop
        ? const Color(0xFFDDE0E6)
        : const Color(0xFF25282D);
    final secondaryColor = darkBackdrop
        ? const Color(0xFFB5BAC2)
        : const Color(0xFF555A61);

    return PlayerControlsSection(
      progress: PlayerProgressBar(
        current: progress,
        duration: duration,
        enabled: hasTrack && !state.isLoading,
        darkBackdrop: darkBackdrop,
        onSeek: onSeek,
      ),
      controls: PlayerTransportControls(
        mode: state.mode,
        isPlaying: state.isPlaying,
        isLoading: state.isLoading,
        enabled: hasTrack,
        darkBackdrop: darkBackdrop,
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

/// 歌词页顶部的圆形图标按钮。
class _TopButton extends StatelessWidget {
  const _TopButton({
    required this.icon,
    required this.onTap,
    this.darkBackdrop = false,
  });

  final IconData icon;
  final VoidCallback onTap;
  final bool darkBackdrop;

  /// 用液态玻璃按钮渲染顶部圆形返回/操作按钮。
  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final playerTokens = tokens.player;
    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: playerTokens.lyricsTopButtonMargin,
      ),
      child: NoraGlassIconButton(
        icon: icon,
        size: playerTokens.lyricsTopButtonSize,
        minTapSize: playerTokens.lyricsTopButtonSize,
        iconSize: playerTokens.lyricsTopButtonIconSize,
        excludeFromBatch: true,
        tint: darkBackdrop
            ? Colors.black.withValues(alpha: 0.28)
            : Colors.white.withValues(alpha: 0.58),
        color: darkBackdrop ? const Color(0xFFF7F6F3) : tokens.colors.textPrimary,
        onTap: onTap,
      ),
    );
  }
}
