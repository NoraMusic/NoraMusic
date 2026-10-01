import 'dart:async';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:noramusic/designsystem/nora_sheet.dart';
import 'package:noramusic/designsystem/animations/pressable_widget.dart';
import 'package:noramusic/features/player/application/playback_options.dart';
import 'package:noramusic/features/player/presentation/player_cast_sheet.dart';
import 'package:noramusic/features/catalog/presentation/catalog_track_actions.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/designsystem/cover_image.dart';
import 'package:noramusic/designsystem/fallback_image.dart';
import 'package:noramusic/designsystem/glass/glass_card.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';
import 'package:noramusic/domain/models/lyrics.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/features/discover/presentation/mock_discover_data.dart';
import 'package:noramusic/features/library/presentation/library_page.dart';
import 'package:noramusic/theme/theme_controller.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';
import 'package:noramusic/features/player/presentation/player_artwork.dart';
import 'package:noramusic/features/player/presentation/player_lyrics_status.dart';
import 'package:noramusic/features/player/presentation/centered_lyrics.dart';
import 'package:noramusic/features/player/presentation/player_sheets.dart';
import 'package:noramusic/features/settings/application/audio_effects_controller.dart';
import 'package:noramusic/routing/route_pages.dart';
import 'package:noramusic/theme/tokens/component_tokens.dart';

const _modeIcons = {
  PlaybackMode.sequence: Icons.repeat_one,
  PlaybackMode.listLoop: Icons.repeat,
  PlaybackMode.shuffle: Icons.shuffle,
  PlaybackMode.singleLoop: Icons.repeat_one,
};

const _rateOptions = [0.5, 0.75, 1.0, 1.25, 1.5, 2.0];

String _playbackModeLabel(PlaybackMode mode) => switch (mode) {
  PlaybackMode.sequence => '顺序播放',
  PlaybackMode.listLoop => '列表循环',
  PlaybackMode.shuffle => '随机播放',
  PlaybackMode.singleLoop => '单曲循环',
};

class PlayerPage extends ConsumerStatefulWidget {
  const PlayerPage({super.key});

  @override
  ConsumerState<PlayerPage> createState() => _PlayerPageState();
}

class _PlayerPageState extends ConsumerState<PlayerPage>
    with TickerProviderStateMixin {
  bool _showLyric = false;
  int _lyricFontIndex = 1;
  bool _calibrating = false;
  double _lyricOffsetSeconds = 0;
  late final AnimationController _haloController;
  late final AnimationController _breathController;
  Timer? _modeNoticeTimer;
  PlaybackMode? _modeNotice;

  static const _lyricFontSizes = [12.0, 15.0, 19.0];

  @override
  void initState() {
    super.initState();
    // 初始使用默认配置，实际值在 build 中根据主题动态更新
    _haloController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 16),
    )..repeat();
    _breathController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 4500),
    )..repeat(reverse: true);
  }

  void _updateAnimationDurations(NoraPlayerTokens tokens) {
    // 更新光晕旋转周期
    if (_haloController.duration?.inMilliseconds != tokens.haloDuration) {
      _haloController.duration = Duration(milliseconds: tokens.haloDuration);
      if (_haloController.isAnimating) {
        _haloController.repeat();
      }
    }
    // 更新呼吸周期
    if (_breathController.duration?.inMilliseconds != tokens.breathDuration) {
      _breathController.duration = Duration(milliseconds: tokens.breathDuration);
      if (_breathController.isAnimating) {
        _breathController.repeat(reverse: true);
      }
    }
  }

  @override
  void dispose() {
    _haloController.dispose();
    _breathController.dispose();
    _modeNoticeTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(playerProvider);

    // 从 activeThemeProvider 获取当前主题
    final activeTheme = ref.watch(activeThemeProvider);
    final tokens = activeTheme.tokens;
    final playerTokens = tokens.player;

    // 动态更新动画周期
    _updateAnimationDurations(playerTokens);

    final track = state.currentTrack ?? MockDiscoverData.tracks.first;
    final catalogTrack = state.catalogTrack;
    final artwork = playerArtwork(
      ref,
      original: catalogTrack,
      resource: state.resourceTrack,
    );
    final cover = artwork.image;
    final originalCover = artwork.fallback;
    final title = catalogTrack?.title ?? track.title;
    final artist = catalogTrack == null
        ? track.artist
        : catalogTrack.artists.map((item) => item.name).join(' / ');
    final playing = state.isPlaying;
    final dur = state.duration?.inSeconds ?? 0;
    final cur = state.progress;
    final rate = state.rate;

    if (playing && !_haloController.isAnimating) {
      _haloController.repeat();
      _breathController.repeat(reverse: true);
    } else if (!playing) {
      _haloController.stop();
      _breathController.stop();
    }

    return Scaffold(
      body: Stack(
        children: [
          Positioned.fill(
            child: _PlayerBackground(
              track: track,
              image: cover,
              fallbackImage: originalCover,
              blurIntensity: playerTokens.backgroundBlurIntensity,
              overlayOpacity: playerTokens.backgroundOverlayOpacity,
              playerTokens: playerTokens,
            ),
          ),
          SafeArea(
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                playerTokens.topBarPaddingH,
                playerTokens.topBarPaddingTop,
                playerTokens.topBarPaddingH,
                playerTokens.topBarPaddingBottom,
              ),
              child: Column(
                children: [
                  SizedBox(
                    height: playerTokens.topBarHeight,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        _TopButton(
                          icon: Icons.expand_more,
                          onTap: () => routeBack(context, '/discover'),
                        ),
                        GestureDetector(
                          onTap: _cycleRate,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                '正在播放',
                                style: tokens.typo.body.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: tokens.colors.textPrimary,
                                  letterSpacing: 1,
                                ),
                              ),
                              if (rate != 1.0) ...[
                                SizedBox(width: tokens.space.sm),
                                Container(
                                  padding: EdgeInsets.symmetric(
                                    horizontal: tokens.space.sm,
                                    vertical: tokens.space.xs / 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: tokens.colors.warning.withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(tokens.shape.pill),
                                    border: Border.all(
                                      color: tokens.colors.warning.withValues(alpha: 0.3),
                                    ),
                                  ),
                                  child: Text(
                                    '${rate}x',
                                    style: tokens.typo.label.copyWith(
                                      fontWeight: FontWeight.w600,
                                      color: tokens.colors.warning,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        _TopButton(
                          icon: Icons.more_vert,
                          onTap: () => _showMoreSheet(context),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(height: tokens.space.sm),
                  Expanded(
                    child: _showLyric
                        ? _LyricView(
                            track: track,
                            lyrics: state.lyrics,
                            lyricsLoading: state.lyricsLoading,
                            lyricsError: state.lyricsError,
                            useMockLyrics: catalogTrack == null,
                            onRetry: () =>
                                ref.read(playerProvider.notifier).retryLyrics(),
                            progress: cur,
                            fontSize: _lyricFontSizes[_lyricFontIndex],
                            offset: Duration(
                              milliseconds: (_lyricOffsetSeconds * 1000).round(),
                            ),
                            calibrating: _calibrating,
                            onToggleCalibrate: () =>
                                setState(() => _calibrating = !_calibrating),
                            onOffsetChanged: (seconds) =>
                                setState(() => _lyricOffsetSeconds = seconds),
                            onTapCover: () =>
                                setState(() => _showLyric = false),
                            onFontSize: () => setState(
                              () => _lyricFontIndex =
                                  (_lyricFontIndex + 1) %
                                  _lyricFontSizes.length,
                            ),
                            onSeek: (f) => ref.read(playerProvider.notifier).seekTo(f),
                          )
                        : _CoverView(
                            track: track,
                            playing: playing,
                            haloController: _haloController,
                            breathController: _breathController,
                            image: cover,
                            fallbackImage: originalCover,
                            playerTokens: playerTokens,
                            onTapLyric: () {
                              setState(() => _showLyric = true);
                            },
                          ),
                  ),
                  Padding(
                    padding: EdgeInsets.only(top: tokens.space.sm),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: tokens.typo.title.copyWith(
                                  fontWeight: FontWeight.w800,
                                  color: tokens.colors.textPrimary,
                                ),
                              ),
                              SizedBox(height: tokens.space.xs),
                              GestureDetector(
                                onTap: () => _goArtist(context, track),
                                child: Text(
                                  artist,
                                  style: tokens.typo.caption.copyWith(
                                    color: tokens.colors.textSecondary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        SizedBox(width: tokens.space.md),
                        Container(
                          padding: EdgeInsets.symmetric(
                            horizontal: tokens.space.sm,
                            vertical: tokens.space.xs / 2,
                          ),
                          decoration: BoxDecoration(
                            color: tokens.colors.success.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(tokens.shape.pill),
                            border: Border.all(
                              color: tokens.colors.success.withValues(alpha: 0.3),
                            ),
                          ),
                          child: Text(
                            catalogTrack == null
                                ? '无损'
                                : catalogTrack.sourceLabel,
                            style: tokens.typo.label.copyWith(
                              fontWeight: FontWeight.w600,
                              color: tokens.colors.success,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(height: tokens.space.md),
                  IgnorePointer(
                    ignoring: dur <= 0,
                    child: _ProgressBar(
                      key: ValueKey(track.id),
                      current: cur,
                      duration: dur,
                      onSeek: (f) => ref.read(playerProvider.notifier).seekTo(f),
                    ),
                  ),
                  if (state.playbackError != null)
                    Padding(
                      padding: EdgeInsets.only(top: tokens.space.sm),
                      child: Text(
                        state.playbackError!,
                        maxLines: 2,
                        textAlign: TextAlign.center,
                        style: tokens.typo.caption.copyWith(
                          color: tokens.colors.warning,
                        ),
                      ),
                    ),
                  SizedBox(height: tokens.space.lg),
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: tokens.space.xs),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        // 播放模式按钮
                        PressableWidget(
                          onTap: () {
                            HapticFeedback.lightImpact();
                            ref.read(playerProvider.notifier).cycleMode();
                            final mode = ref.read(playerProvider).mode;
                            _showModeNotice(mode);
                          },
                          child: SizedBox(
                            width: playerTokens.sideButtonSize,
                            height: playerTokens.sideButtonSize,
                            child: Center(
                              child: Icon(
                                _modeIcons[state.mode],
                                size: playerTokens.sideIconSize,
                                color: tokens.colors.textPrimary,
                              ),
                            ),
                          ),
                        ),
                        // 上一首按钮（抖动动画）
                        ShakeButton(
                          onPressed: () {
                            ref.read(playerProvider.notifier).prev();
                          },
                          child: SizedBox(
                            width: playerTokens.sideButtonSize,
                            height: playerTokens.sideButtonSize,
                            child: Center(
                              child: Icon(
                                Icons.skip_previous,
                                size: playerTokens.sideIconSize,
                                color: tokens.colors.textPrimary,
                              ),
                            ),
                          ),
                        ),
                        // 播放/暂停按钮（旋转动画）
                        PressableWidget(
                          onTap: state.isLoading
                              ? null
                              : () {
                                  HapticFeedback.mediumImpact();
                                  ref
                                      .read(playerProvider.notifier)
                                      .togglePlay();
                                },
                          child: AnimatedRotation(
                            turns: playing ? 0.5 : 0.0,
                            duration: const Duration(milliseconds: 250),
                            curve: Curves.easeInOutCubic,
                            child: Container(
                              width: playerTokens.playButtonSize,
                              height: playerTokens.playButtonSize,
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  colors: [tokens.colors.accent, tokens.colors.accent],
                                ),
                                shape: BoxShape.circle,
                                boxShadow: [
                                  BoxShadow(
                                    color: tokens.colors.accent.withValues(alpha: playerTokens.playButtonShadowOpacity),
                                    blurRadius: playerTokens.playButtonShadowBlur,
                                    offset: Offset(0, playerTokens.playButtonShadowOffsetY),
                                  ),
                                ],
                              ),
                              alignment: Alignment.center,
                              child: AnimatedSwitcher(
                                duration: const Duration(milliseconds: 200),
                                transitionBuilder: (child, animation) {
                                  return ScaleTransition(
                                    scale: animation,
                                    child: child,
                                  );
                                },
                                child: Icon(
                                  playing ? Icons.pause : Icons.play_arrow,
                                  key: ValueKey(playing),
                                  size: playerTokens.playIconSize,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ),
                        ),
                        // 下一首按钮（抖动动画）
                        ShakeButton(
                          onPressed: () {
                            ref.read(playerProvider.notifier).next();
                          },
                          child: SizedBox(
                            width: playerTokens.sideButtonSize,
                            height: playerTokens.sideButtonSize,
                            child: Center(
                              child: Icon(
                                Icons.skip_next,
                                size: playerTokens.sideIconSize,
                                color: tokens.colors.textPrimary,
                              ),
                            ),
                          ),
                        ),
                        // 播放队列按钮
                        PressableWidget(
                          onTap: () => showQueueSheet(context),
                          child: SizedBox(
                            width: playerTokens.sideButtonSize,
                            height: playerTokens.sideButtonSize,
                            child: Center(
                              child: Icon(
                                Icons.queue_music,
                                size: playerTokens.sideIconSize,
                                color: tokens.colors.textPrimary,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(height: tokens.space.lg + 2),
                  Container(
                    padding: EdgeInsets.only(top: tokens.space.md + 2),
                    decoration: BoxDecoration(
                      border: Border(top: BorderSide(color: tokens.colors.hairline)),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: [
                        _BottomAction(
                          icon:
                              state.favorites.contains(
                                catalogTrack?.key.toString() ?? track.id,
                              )
                              ? Icons.favorite
                              : Icons.favorite_border,
                          label: '收藏',
                          color:
                              state.favorites.contains(
                                catalogTrack?.key.toString() ?? track.id,
                              )
                              ? tokens.colors.favorite
                              : tokens.colors.textSecondary,
                          onTap: () => ref
                              .read(playerProvider.notifier)
                              .toggleFav(
                                catalogTrack?.key.toString() ?? track.id,
                              ),
                        ),
                        _BottomAction(
                          icon: Icons.chat_bubble_outline,
                          label: '评论',
                          count: catalogTrack == null
                              ? '${MockDiscoverData.comments.length}'
                              : state.comments == null
                              ? null
                              : '${state.comments!.total}',
                          onTap: () => showCommentsSheet(context, track),
                        ),
                        _BottomAction(
                          icon: Icons.equalizer,
                          label: '音效',
                          onTap: () => context.push('/player/effects'),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          Positioned.fill(
            child: IgnorePointer(
              child: Center(
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 220),
                  transitionBuilder: (child, animation) => FadeTransition(
                    opacity: animation,
                    child: ScaleTransition(
                      scale: Tween<double>(begin: 0.88, end: 1).animate(
                        CurvedAnimation(
                          parent: animation,
                          curve: Curves.easeOutCubic,
                        ),
                      ),
                      child: child,
                    ),
                  ),
                  child: _modeNotice == null
                      ? const SizedBox.shrink(key: ValueKey('mode-hidden'))
                      : _PlaybackModeNotice(
                          key: ValueKey(_modeNotice),
                          mode: _modeNotice!,
                        ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _cycleRate() {
    final currentRate = ref.read(playerProvider).rate;
    final i = _rateOptions.indexOf(currentRate);
    final next = _rateOptions[(i + 1) % _rateOptions.length];
    ref.read(playbackOptionsProvider.notifier).setSpeed(next);
  }

  void _showModeNotice(PlaybackMode mode) {
    _modeNoticeTimer?.cancel();
    setState(() => _modeNotice = mode);
    _modeNoticeTimer = Timer(const Duration(milliseconds: 1200), () {
      if (mounted) setState(() => _modeNotice = null);
    });
  }

  void _goArtist(BuildContext context, MockTrack track) {
    final artist = MockDiscoverData.artists.firstWhere(
      (a) => a.name == track.artist,
      orElse: () => MockArtist(
        id: 'kw:artist-${track.artist}',
        name: track.artist,
        fans: '—',
        trackIds: const [],
        albumIds: const [],
      ),
    );
    context.push('/artist/${Uri.encodeComponent(artist.id)}');
  }

  void _showMoreSheet(BuildContext context) {
    showNoraSheet(context, child: const PlayerMoreSheet());
  }
}

class _PlaybackModeNotice extends StatelessWidget {
  const _PlaybackModeNotice({super.key, required this.mode});

  final PlaybackMode mode;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    return GlassCard(
      intensity: GlassIntensity.heavy,
      borderRadius: BorderRadius.circular(tokens.shape.lg),
      padding: EdgeInsets.symmetric(
        horizontal: tokens.space.xxl,
        vertical: tokens.space.xl,
      ),
      border: Border.all(color: tokens.colors.accent.withValues(alpha: 0.28)),
      shadows: [
        BoxShadow(
          color: tokens.colors.accent.withValues(alpha: 0.16),
          blurRadius: tokens.space.xxl + tokens.space.md,
          spreadRadius: 2,
        ),
      ],
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: tokens.space.huge + tokens.space.lg,
            height: tokens.space.huge + tokens.space.lg,
            decoration: BoxDecoration(
              color: tokens.colors.accent.withValues(alpha: 0.16),
              shape: BoxShape.circle,
              border: Border.all(
                color: tokens.colors.accent.withValues(alpha: 0.34),
              ),
            ),
            alignment: Alignment.center,
            child: Icon(_modeIcons[mode], size: tokens.space.xxl, color: tokens.colors.accent),
          ),
          SizedBox(height: tokens.space.md),
          Text(
            _playbackModeLabel(mode),
            style: tokens.typo.heading.copyWith(
              color: tokens.colors.textPrimary,
              fontWeight: FontWeight.w800,
              letterSpacing: 1,
            ),
          ),
          SizedBox(height: tokens.space.xs),
          Text(
            '播放模式',
            style: tokens.typo.label.copyWith(color: tokens.colors.textSecondary),
          ),
        ],
      ),
    );
  }
}

class _TopButton extends StatelessWidget {
  const _TopButton({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: tokens.space.huge + tokens.space.xs + 2,
        height: tokens.space.huge + tokens.space.xs + 2,
        decoration: BoxDecoration(
          color: tokens.colors.surface,
          shape: BoxShape.circle,
          border: Border.all(color: tokens.colors.hairline),
        ),
        alignment: Alignment.center,
        child: Icon(icon, size: tokens.space.xl, color: tokens.colors.textPrimary),
      ),
    );
  }
}

class _PlayerBackground extends StatelessWidget {
  const _PlayerBackground({
    required this.track,
    this.image,
    this.fallbackImage,
    this.blurIntensity = 70.0,
    this.overlayOpacity = 0.4,
    required this.playerTokens,
  });

  final MockTrack track;
  final ImageProvider? image;
  final ImageProvider? fallbackImage;
  final double blurIntensity;
  final double overlayOpacity;
  final NoraPlayerTokens playerTokens;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Stack(
      fit: StackFit.expand,
      children: [
        ImageFiltered(
          imageFilter: ImageFilter.blur(sigmaX: blurIntensity, sigmaY: blurIntensity),
          child: FallbackImage(
            image: image,
            fallbackImage: fallbackImage,
            placeholder: Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: track.coverGradient,
                ),
              ),
            ),
          ),
        ),
        Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: isDark
                  ? [
                      Color.lerp(Color(playerTokens.darkBackgroundBase), Colors.black, overlayOpacity)!,
                      Color.lerp(Color(playerTokens.darkBackgroundBase), Colors.black, overlayOpacity * 0.8)!,
                    ]
                  : [
                      Color.lerp(Color(playerTokens.lightBackgroundBase), Colors.white, overlayOpacity * 0.5)!,
                      Color.lerp(Color(playerTokens.lightBackgroundBase), Colors.white, overlayOpacity * 0.7)!,
                    ],
            ),
          ),
        ),
      ],
    );
  }
}

class _CoverView extends StatelessWidget {
  const _CoverView({
    required this.track,
    required this.playing,
    required this.haloController,
    required this.breathController,
    required this.onTapLyric,
    required this.playerTokens,
    this.image,
    this.fallbackImage,
  });

  final MockTrack track;
  final bool playing;
  final AnimationController haloController;
  final AnimationController breathController;
  final VoidCallback onTapLyric;
  final NoraPlayerTokens playerTokens;
  final ImageProvider? image;
  final ImageProvider? fallbackImage;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final baseHaloAlpha = isDark ? (playing ? 0.55 : 0.2) : (playing ? 0.32 : 0.12);
    final haloAlpha = baseHaloAlpha * playerTokens.haloOpacity / 0.3;

    return Center(
      child: GestureDetector(
        onTap: onTapLyric,
        child: SizedBox(
          width: playerTokens.coverSize,
          height: playerTokens.coverSize,
          child: Stack(
            alignment: Alignment.center,
            children: [
              // 光晕效果
              if (playerTokens.haloEnabled)
                AnimatedBuilder(
                  animation: haloController,
                  builder: (context, _) {
                    return Transform.rotate(
                      angle: haloController.value * 2 * 3.1415926,
                      child: ImageFiltered(
                        imageFilter: ImageFilter.blur(
                          sigmaX: playerTokens.haloBlur,
                          sigmaY: playerTokens.haloBlur,
                        ),
                        child: Container(
                          width: playerTokens.coverSize * playerTokens.haloSize,
                          height: playerTokens.coverSize * playerTokens.haloSize,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(playerTokens.coverBorderRadius),
                            gradient: SweepGradient(
                              colors: [
                                track.coverGradient[0].withValues(alpha: haloAlpha),
                                track.coverGradient[1].withValues(alpha: haloAlpha),
                                track.coverGradient[0].withValues(alpha: haloAlpha),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              // 呼吸动画封面
              if (playerTokens.breathEnabled)
                AnimatedBuilder(
                  animation: breathController,
                  builder: (context, _) {
                    final t = Curves.easeInOut.transform(breathController.value);
                    final scale = 1 + (playerTokens.breathScale - 1) * t;
                    return Transform.scale(
                      scale: scale,
                      child: _buildCover(context, isDark, tokens),
                    );
                  },
                )
              else
                _buildCover(context, isDark, tokens),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCover(BuildContext context, bool isDark, NoraThemeTokens tokens) {
    return Container(
      width: playerTokens.coverSize,
      height: playerTokens.coverSize,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(playerTokens.coverBorderRadius),
        boxShadow: [
          BoxShadow(
            color: (isDark ? Colors.black : tokens.colors.surfaceSunken)
                .withValues(alpha: playerTokens.coverShadowOpacity),
            blurRadius: playerTokens.coverShadowBlur,
            offset: Offset(0, playerTokens.coverShadowBlur * 0.3),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: CoverImage(
        semanticLabel: '${track.title} 封面',
        size: playerTokens.coverSize,
        image: image,
        fallbackImage: fallbackImage,
        gradientColors: track.coverGradient,
        title: track.title,
        borderRadius: BorderRadius.zero,
      ),
    );
  }
}

class _LyricView extends StatelessWidget {
  const _LyricView({
    required this.track,
    required this.progress,
    required this.fontSize,
    required this.offset,
    required this.calibrating,
    required this.onTapCover,
    required this.onFontSize,
    required this.onToggleCalibrate,
    required this.onOffsetChanged,
    required this.onRetry,
    required this.onSeek,
    this.useMockLyrics = true,
    this.lyrics,
    this.lyricsLoading = false,
    this.lyricsError,
  });

  final MockTrack track;
  final int progress;
  final double fontSize;
  final Duration offset;
  final bool calibrating;
  final VoidCallback onTapCover;
  final VoidCallback onFontSize;
  final VoidCallback onToggleCalibrate;
  final ValueChanged<double> onOffsetChanged;
  final VoidCallback onRetry;
  final ValueChanged<double> onSeek;
  final bool useMockLyrics;
  final LyricsDocument? lyrics;
  final bool lyricsLoading;
  final String? lyricsError;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final lines = useMockLyrics
        ? MockDiscoverData.lyrics
              .map(
                (line) => LyricLine(
                  start: Duration(seconds: line.seconds),
                  text: line.text,
                ),
              )
              .toList()
        : lyrics?.lines ?? const <LyricLine>[];
    return Column(
      children: [
        Expanded(
          child: ShaderMask(
            shaderCallback: (rect) => const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Colors.transparent,
                Colors.white,
                Colors.white,
                Colors.transparent,
              ],
              stops: [0, 0.16, 0.84, 1],
            ).createShader(rect),
            child: lyricsLoading
                ? const Center(child: CircularProgressIndicator())
                : lyricsError != null || lines.isEmpty
                ? Center(
                    child: PlayerLyricsStatus(
                      message: lyricsError ?? '暂无歌词',
                      onRetry: onRetry,
                    ),
                  )
                : CenteredLyrics(
                    lines: lines,
                    position: Duration(seconds: progress),
                    fontSize: fontSize,
                    offset: offset,
                    onTap: onTapCover,
                    onSeek: (duration) {
                      final durationSeconds = track.duration.inSeconds;
                      if (durationSeconds > 0) {
                        final fraction = duration.inSeconds / durationSeconds;
                        onSeek(fraction);
                      }
                    },
                  ),
          ),
        ),
        if (calibrating)
          Padding(
            padding: EdgeInsets.only(top: tokens.space.xs + 2),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _LyrTool(
                  label: '-0.5s',
                  onTap: () => onOffsetChanged(
                    _round1(offset.inMilliseconds / 1000 - 0.5),
                  ),
                ),
                Text(
                  _offsetLabel(offset),
                  style: tokens.typo.label.copyWith(color: tokens.colors.textPrimary),
                ),
                _LyrTool(
                  label: '+0.5s',
                  onTap: () => onOffsetChanged(
                    _round1(offset.inMilliseconds / 1000 + 0.5),
                  ),
                ),
                _LyrTool(
                  label: '重置',
                  onTap: () => onOffsetChanged(0),
                ),
              ],
            ),
          ),
        Padding(
          padding: EdgeInsets.only(top: tokens.space.sm + 2, bottom: 2),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _LyrTool(label: '字号', onTap: onFontSize),
              _LyrTool(label: '校正', onTap: onToggleCalibrate),
            ],
          ),
        ),
      ],
    );
  }

  static double _round1(double value) => (value * 10).round() / 10;

  static String _offsetLabel(Duration offset) {
    final seconds = offset.inMilliseconds / 1000;
    final sign = seconds > 0 ? '+' : (seconds < 0 ? '-' : '');
    return '歌词 $sign${_round1(seconds.abs()).toStringAsFixed(1)}s';
  }
}

class _LyrTool extends StatelessWidget {
  const _LyrTool({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    return GestureDetector(
      onTap: onTap,
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: tokens.space.md),
        child: Text(
          label,
          style: tokens.typo.label.copyWith(color: tokens.colors.textSecondary),
        ),
      ),
    );
  }
}

class _ProgressBar extends StatefulWidget {
  const _ProgressBar({
    super.key,
    required this.current,
    required this.duration,
    required this.onSeek,
  });

  final int current;
  final int duration;
  final ValueChanged<double> onSeek;

  @override
  State<_ProgressBar> createState() => _ProgressBarState();
}

class _ProgressBarState extends State<_ProgressBar> {
  bool _isDragging = false;
  double? _dragProgress;

  String _fmt(int sec) {
    final m = sec ~/ 60;
    final s = sec % 60;
    return '$m:${s.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final currentProgress = _dragProgress ?? (widget.duration == 0 ? 0.0 : (widget.current / widget.duration).clamp(0.0, 1.0));
    final displayTime = _isDragging
        ? (widget.duration * currentProgress).toInt()
        : widget.current;

    return Column(
      children: [
        // 拖动时显示时间气泡
        AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          curve: Curves.easeOutCubic,
          height: _isDragging ? 32 : 0,
          child: _isDragging
              ? Center(
                  child: Container(
                    padding: EdgeInsets.symmetric(horizontal: tokens.space.md, vertical: tokens.space.xs + 2),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [tokens.colors.accent, tokens.colors.accent],
                      ),
                      borderRadius: BorderRadius.circular(tokens.shape.md),
                      boxShadow: [
                        BoxShadow(
                          color: tokens.colors.accent.withValues(alpha: 0.35),
                          blurRadius: 16,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Text(
                      _fmt(displayTime),
                      style: tokens.typo.caption.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                )
              : const SizedBox.shrink(),
        ),
        Row(
          children: [
            Text(
              _fmt(widget.current),
              style: tokens.typo.label.copyWith(
                color: tokens.colors.textSecondary,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            SizedBox(width: tokens.space.sm + 2),
            Expanded(
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                height: _isDragging ? 24 : 18,
                child: LayoutBuilder(
                  builder: (context, cons) {
                    return GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTapDown: (d) {
                        final progress = (d.localPosition.dx / cons.maxWidth).clamp(0.0, 1.0);
                        setState(() {
                          _isDragging = true;
                          _dragProgress = progress;
                        });
                        HapticFeedback.lightImpact();
                      },
                      onTapUp: (d) {
                        final progress = _dragProgress ?? 0.0;
                        widget.onSeek(progress);
                        setState(() {
                          _isDragging = false;
                          _dragProgress = null;
                        });
                        HapticFeedback.mediumImpact();
                      },
                      onHorizontalDragStart: (d) {
                        setState(() => _isDragging = true);
                        HapticFeedback.lightImpact();
                      },
                      onHorizontalDragUpdate: (d) {
                        final progress = (d.localPosition.dx / cons.maxWidth).clamp(0.0, 1.0);
                        setState(() => _dragProgress = progress);
                      },
                      onHorizontalDragEnd: (d) {
                        final progress = _dragProgress ?? 0.0;
                        widget.onSeek(progress);
                        setState(() {
                          _isDragging = false;
                          _dragProgress = null;
                        });
                        HapticFeedback.mediumImpact();
                      },
                      child: Center(
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 150),
                          height: _isDragging ? 6 : 4,
                          child: Stack(
                            clipBehavior: Clip.none,
                            children: [
                              Container(
                                decoration: BoxDecoration(
                                  color: Theme.of(context).brightness == Brightness.dark
                                      ? tokens.colors.surfaceVariant
                                      : tokens.colors.hairline.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(tokens.shape.xs),
                                ),
                              ),
                              FractionallySizedBox(
                                widthFactor: currentProgress,
                                child: Container(
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      colors: [tokens.colors.accent, tokens.colors.accent],
                                    ),
                                    borderRadius: BorderRadius.circular(tokens.shape.xs),
                                  ),
                                ),
                              ),
                              Positioned(
                                left: (cons.maxWidth * currentProgress -
                                        (_isDragging ? 6 : 4))
                                    .clamp(
                                      0.0,
                                      cons.maxWidth - (_isDragging ? 12 : 8),
                                    ),
                                top: _isDragging ? -3 : -2,
                                child: Container(
                                  key: const ValueKey('progress-thumb'),
                                  width: _isDragging ? 12 : 8,
                                  height: _isDragging ? 12 : 8,
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: tokens.colors.accent,
                                      width: 1.5,
                                    ),
                                    boxShadow: [
                                      BoxShadow(
                                        color: tokens.colors.accent.withValues(
                                          alpha: 0.28,
                                        ),
                                        blurRadius: 5,
                                        spreadRadius: 1,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
            SizedBox(width: tokens.space.sm + 2),
            Text(
              widget.duration > 0 ? _fmt(widget.duration) : '--:--',
              style: tokens.typo.label.copyWith(
                color: tokens.colors.textSecondary,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _BottomAction extends StatelessWidget {
  const _BottomAction({
    required this.icon,
    required this.label,
    this.color,
    this.count,
    this.onTap,
  });

  final IconData icon;
  final String label;
  final Color? color;
  final String? count;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final actionColor = color ?? tokens.colors.textSecondary;
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Column(
          children: [
            Badge(
              isLabelVisible: count != null,
              label: Text(count ?? ''),
              backgroundColor: tokens.colors.surfaceVariant,
              textColor: tokens.colors.textSecondary,
              textStyle: tokens.typo.label,
              child: Icon(icon, color: actionColor, size: tokens.space.xl),
            ),
            SizedBox(height: tokens.space.xs),
            Text(
              label,
              style: tokens.typo.label.copyWith(fontSize: tokens.typo.label.fontSize! - 1, color: tokens.colors.textSecondary),
            ),
          ],
        ),
      ),
    );
  }
}

class PlayerMoreSheet extends ConsumerWidget {
  const PlayerMoreSheet({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final player = ref.watch(playerProvider);
    final rate = player.rate;
    final options = ref.watch(playbackOptionsProvider);
    final controller = ref.read(playbackOptionsProvider.notifier);
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(tokens.space.xs, tokens.space.xs, tokens.space.xs, 0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '播放选项',
              style: tokens.typo.heading.copyWith(
                fontWeight: FontWeight.w700,
                color: tokens.colors.textPrimary,
              ),
            ),
            SizedBox(height: tokens.space.lg),
            Text(
              '睡眠定时',
              style: tokens.typo.caption.copyWith(
                fontWeight: FontWeight.w700,
                color: tokens.colors.textSecondary,
              ),
            ),
            SizedBox(height: tokens.space.sm + 2),
            Wrap(
              spacing: tokens.space.sm,
              runSpacing: tokens.space.sm,
              children: [
                for (final minutes in <int?>[null, 15, 30, 45, 60])
                  _RateChip(
                    label: minutes == null ? '关闭' : '$minutes 分钟',
                    active: options.minutes == minutes,
                    onTap: () => controller.setSleep(minutes),
                  ),
                _RateChip(
                  label: '自定义',
                  active:
                      options.minutes != null &&
                      ![15, 30, 45, 60].contains(options.minutes),
                  onTap: () async {
                    final minutes = await showDialog<int>(
                      context: context,
                      builder: (_) => const _CustomSleepDialog(),
                    );
                    if (context.mounted && minutes != null) {
                      controller.setSleep(minutes);
                    }
                  },
                ),
              ],
            ),
            if (options.minutes != null)
              Padding(
                padding: EdgeInsets.only(top: tokens.space.sm),
                child: Text(
                  '剩余 ${options.remaining.inMinutes}:${(options.remaining.inSeconds % 60).toString().padLeft(2, '0')}',
                  style: tokens.typo.caption.copyWith(color: tokens.colors.textSecondary),
                ),
              ),
            SizedBox(height: tokens.space.lg + 2),
            Text(
              '倍速播放',
              style: tokens.typo.caption.copyWith(
                fontWeight: FontWeight.w700,
                color: tokens.colors.textSecondary,
              ),
            ),
            SizedBox(height: tokens.space.sm + 2),
            Wrap(
              spacing: tokens.space.sm,
              runSpacing: tokens.space.sm,
              children: [
                for (final r in _rateOptions)
                  _RateChip(
                    label: r == 2.0 ? '2.0x' : '${r}x',
                    active: rate == r,
                    onTap: options.changingSpeed
                        ? null
                        : () => controller.setSpeed(r),
                  ),
              ],
            ),
            SizedBox(height: tokens.space.lg),
            if (options.error != null) ...[
              Text(options.error!, style: TextStyle(color: tokens.colors.danger)),
              if (options.error!.startsWith('定时'))
                TextButton(
                  onPressed: controller.retryPause,
                  child: const Text('重试暂停'),
                ),
            ],
            Divider(color: tokens.colors.hairline),
            ListTile(
              leading: const Icon(Icons.time_to_leave),
              title: const Text('驾驶模式'),
              onTap: () {
                final router = GoRouter.of(context);
                Navigator.of(context).pop();
                router.push('/drive-mode');
              },
            ),
            ListTile(
              leading: const Icon(Icons.cast),
              title: const Text('投屏播放'),
              enabled: player.catalogTrack != null,
              onTap: () =>
                  showNoraSheet(context, child: const PlayerCastSheet()),
            ),
            ListTile(
              leading: const Icon(Icons.favorite_border),
              title: const Text('加入歌单'),
              enabled: player.catalogTrack != null,
              onTap: player.catalogTrack == null
                  ? null
                  : () => CatalogTrackActions.choosePlaylist(
                      context,
                      ref,
                      player.catalogTrack!,
                    ),
            ),
            ListTile(
              leading: const Icon(Icons.download_outlined),
              title: const Text('下载'),
              enabled: player.catalogTrack != null,
              onTap: player.catalogTrack == null
                  ? null
                  : () => _chooseDownloadQuality(context, ref, player.catalogTrack!),
            ),
            ListTile(
              leading: const Icon(Icons.info_outline),
              title: const Text('歌曲信息'),
              onTap: () {
                final router = GoRouter.of(context);
                final track = player.currentTrack;
                Navigator.of(context).pop();
                if (track != null) {
                  router.push('/song/${Uri.encodeComponent(track.id)}/info');
                }
              },
            ),
          ],
        ),
      ),
    );
  }

  static Future<void> _chooseDownloadQuality(
    BuildContext context,
    WidgetRef ref,
    Track track,
  ) async {
    final maximum = ref.read(audioEffectsProvider).settings.quality;
    final choice = await showDialog<_DownloadChoice>(
      context: context,
      builder: (_) => _DownloadQualityDialog(track: track, maximum: maximum),
    );
    if (!context.mounted || choice == null) return;
    final created = ref
        .read(libraryProvider.notifier)
        .createDownloadTask(track, quality: choice.quality);
    if (!context.mounted) return;
    Navigator.of(context).pop();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(created ? '已加入下载任务' : '这首歌已在下载任务中'),
      ),
    );
  }
}

class _DownloadChoice {
  const _DownloadChoice(this.quality);
  final AudioQuality? quality;
}

const _qualityLabels = {
  AudioQuality.standard: '标准 128k',
  AudioQuality.high: '高品 320k',
  AudioQuality.lossless: '无损 FLAC',
  AudioQuality.hires: 'Hi-Res 24bit',
};

class _DownloadQualityDialog extends StatelessWidget {
  const _DownloadQualityDialog({required this.track, required this.maximum});

  final Track track;
  final AudioQuality maximum;

  @override
  Widget build(BuildContext context) {
    final hints = [
      for (final quality in AudioQuality.values)
        if (track.qualityHints.contains(quality) &&
            quality.index <= maximum.index)
          quality,
    ];
    return AlertDialog(
      title: const Text('选择音质'),
      content: SizedBox(
        width: double.maxFinite,
        child: ListView(
          shrinkWrap: true,
          children: [
            ListTile(
              title: const Text('自动（不超过设置的最高音质）'),
              onTap: () => Navigator.pop(context, const _DownloadChoice(null)),
            ),
            for (final quality in hints)
              ListTile(
                title: Text(_qualityLabels[quality]!),
                onTap: () => Navigator.pop(context, _DownloadChoice(quality)),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('取消'),
        ),
      ],
    );
  }
}

class _RateChip extends StatelessWidget {
  const _RateChip({
    required this.label,
    required this.active,
    required this.onTap,
  });

  final String label;
  final bool active;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    return Semantics(
      button: true,
      selected: active,
      enabled: onTap != null,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(tokens.shape.pill),
        child: Container(
          padding: EdgeInsets.symmetric(horizontal: tokens.space.md + 2, vertical: tokens.space.sm),
          decoration: BoxDecoration(
            gradient: active
                ? LinearGradient(colors: [tokens.colors.accent, tokens.colors.accent])
                : null,
            color: active ? null : tokens.colors.surfaceVariant,
            borderRadius: BorderRadius.circular(tokens.shape.pill),
            boxShadow: active
                ? [
                    BoxShadow(
                      color: tokens.colors.accent.withValues(alpha: 0.3),
                      blurRadius: 10,
                      offset: const Offset(0, 3),
                    ),
                  ]
                : null,
          ),
          child: Text(
            label,
            style: tokens.typo.caption.copyWith(
              fontWeight: FontWeight.w600,
              color: active ? Colors.white : tokens.colors.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}

class _CustomSleepDialog extends StatefulWidget {
  const _CustomSleepDialog();
  @override
  State<_CustomSleepDialog> createState() => _CustomSleepDialogState();
}

class _CustomSleepDialogState extends State<_CustomSleepDialog> {
  final _text = TextEditingController();
  String? _error;
  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('自定义睡眠定时'),
    content: TextField(
      controller: _text,
      autofocus: true,
      keyboardType: TextInputType.number,
      decoration: InputDecoration(labelText: '分钟（1–1440）', errorText: _error),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('取消'),
      ),
      FilledButton(
        onPressed: () {
          final value = int.tryParse(_text.text.trim());
          if (value == null || value < 1 || value > 1440) {
            setState(() => _error = '请输入 1 到 1440 的整数');
          } else {
            Navigator.pop(context, value);
          }
        },
        child: const Text('确定'),
      ),
    ],
  );
}
