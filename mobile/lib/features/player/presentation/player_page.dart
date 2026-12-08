import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show FontFeature, lerpDouble;

import 'package:flutter/material.dart';
import 'package:noramusic/designsystem/animations/nora_hero.dart';
import 'package:noramusic/designsystem/animations/nora_motion.dart';
import 'package:noramusic/designsystem/animations/nora_page_routes.dart';
import 'package:noramusic/designsystem/nora_buttons.dart';
import 'package:noramusic/designsystem/nora_sheet.dart';
import 'package:noramusic/designsystem/skeleton/nora_skeleton.dart';
import 'package:noramusic/features/player/application/playback_options.dart';
import 'package:noramusic/features/player/presentation/player_cast_sheet.dart';
import 'package:noramusic/features/catalog/presentation/catalog_track_actions.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/core/platform/app_platform.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/designsystem/glass/glass_card.dart';
import 'package:noramusic/designsystem/glass/nora_liquid_glass.dart';
import 'package:noramusic/features/player/presentation/player_backdrop.dart';
import 'package:noramusic/features/player/presentation/player_bottom_controls.dart';
import 'package:noramusic/features/player/presentation/player_cover_stage.dart';
import 'package:noramusic/features/player/presentation/player_options_sheet.dart';
import 'package:noramusic/features/player/presentation/player_transport_controls.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';
import 'package:noramusic/domain/models/lyrics.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/features/player/domain/playback_queue_item.dart';
import 'package:noramusic/features/library/application/library_persistence.dart';
import 'package:noramusic/features/library/presentation/library_page.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';
import 'package:noramusic/features/player/presentation/player_artwork.dart';
import 'package:noramusic/features/player/presentation/player_lyrics_status.dart';
import 'package:noramusic/features/player/presentation/centered_lyrics.dart';
import 'package:noramusic/features/player/presentation/player_sheets.dart';
import 'package:noramusic/features/library/presentation/download_quality_dialog.dart';
import 'package:noramusic/features/library/application/track_download_service.dart';
import 'package:noramusic/routing/route_pages.dart';
import 'package:noramusic/theme/tokens/component_tokens.dart';
import 'package:noramusic/features/settings/application/appearance_controller.dart';
import 'package:noramusic/theme/theme_controller.dart';
import 'package:noramusic/features/player/presentation/vinyl_record.dart';

/// 可选播放倍速列表(顶栏倍速循环与播放选项表共用)。
const _rateOptions = [0.5, 0.75, 1.0, 1.25, 1.5, 2.0];

const _coverPage = 0;
const _lyricsPage = 1;

double _pageProgress(PageController controller) {
  final initialPage = controller.initialPage.toDouble();
  final page = controller.hasClients
      ? controller.page ?? initialPage
      : initialPage;
  return page.clamp(0.0, 1.0);
}

double _pageOpacity(double distanceFromCenter) =>
    (1.0 - distanceFromCenter.abs() * 1.45).clamp(0.0, 1.0);

Widget _fadePageContent(
  Widget child, {
  required double opacity,
  required bool active,
}) => IgnorePointer(
  ignoring: !active,
  child: ExcludeFocus(
    excluding: !active,
    child: ExcludeSemantics(
      excluding: !active,
      child: Opacity(
        opacity: opacity,
        child: TickerMode(enabled: opacity > 0.01, child: child),
      ),
    ),
  ),
);

/// 播放模式的中文展示名。
String _playbackModeLabel(PlaybackMode mode) => switch (mode) {
  PlaybackMode.sequence => '顺序播放',
  PlaybackMode.listLoop => '列表循环',
  PlaybackMode.shuffle => '随机播放',
  PlaybackMode.singleLoop => '单曲循环',
};

/// 播放主页面:展示当前曲目的封面/歌词、进度与播控,支持沉浸与标准两种布局。
class PlayerPage extends ConsumerStatefulWidget {
  /// 创建播放主页面。
  const PlayerPage({super.key, this.initiallyShowsLyrics = false});

  /// 从歌词深链接进入时，直接定位到同一播放器的歌词视图。
  final bool initiallyShowsLyrics;

  /// 创建 [_PlayerPageState]。
  @override
  ConsumerState<PlayerPage> createState() => _PlayerPageState();
}

/// 播放页状态。页面由背景、顶栏、封面或歌词舞台、底部控制区与播放模式浮层组成。
class _PlayerPageState extends ConsumerState<PlayerPage>
    with SingleTickerProviderStateMixin {
  late final PageController _contentController;
  final _optionsProgress = ValueNotifier((depth: 0.0, parallax: 0.0));
  final _optionsOpen = ValueNotifier(false);

  /// 歌词字号档位索引(小/中/大)。
  int _lyricFontIndex = 1;

  /// 播放模式浮层的自动隐藏定时器。
  Timer? _modeNoticeTimer;

  /// 浮层当前展示的播放模式;为 null 表示隐藏。
  PlaybackMode? _modeNotice;

  /// 播放器下滑关闭手势位移。
  double _dragOffsetY = 0.0;
  late final AnimationController _dismissSpringController;
  double _springStartOffset = 0.0;

  @override
  void initState() {
    super.initState();
    _dismissSpringController =
        AnimationController(vsync: this, duration: MotionDurations.playerExit)
          ..addListener(() {
            final t = MotionSpring.sheetCurve.transform(
              _dismissSpringController.value,
            );
            _setDismissOffset(_springStartOffset * (1.0 - t));
          });
    _contentController = PageController(
      initialPage: widget.initiallyShowsLyrics ? _lyricsPage : _coverPage,
      keepPage: false,
    )..addListener(_onContentScroll);
    ref.listenManual(
      playerProvider.select((state) => state.catalogTrack?.key),
      (_, key) {
        if (key != null &&
            _pageProgress(_contentController).round() == _lyricsPage) {
          _loadLyricsAfterFrame();
        }
      },
      fireImmediately: true,
    );
  }

  @override
  void dispose() {
    _modeNoticeTimer?.cancel();
    _contentController.dispose();
    _dismissSpringController.dispose();
    _optionsProgress.dispose();
    _optionsOpen.dispose();
    super.dispose();
  }

  void _showPage(int page) {
    if (!_contentController.hasClients) return;
    final duration = MotionDurations.resolve(
      context,
      MotionDurations.playerContentSwitch,
    );
    if (duration == Duration.zero) {
      _contentController.jumpToPage(page);
    } else {
      unawaited(
        _contentController.animateToPage(
          page,
          duration: duration,
          curve: Curves.easeOutCubic,
        ),
      );
    }
  }

  void _openLyrics() => _showPage(_lyricsPage);

  void _loadLyricsAfterFrame() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _pageProgress(_contentController).round() != _lyricsPage) {
        return;
      }
      unawaited(ref.read(playerProvider.notifier).loadLyricsOnOpen());
    });
  }

  void _onContentScroll() {
    if (_pageProgress(_contentController) > 0 &&
        _dragOffsetY > 0 &&
        !_dismissSpringController.isAnimating) {
      _restoreDismissOffset();
    }
  }

  void _setDismissOffset(double offset) {
    _dragOffsetY = offset;
    NoraModalSheetPage.updateDismissOffset(context, offset);
  }

  void _onVerticalDragUpdate(DragUpdateDetails details) {
    if (_pageProgress(_contentController) > 0) return;
    _dismissSpringController.stop();
    final next = (_dragOffsetY + details.delta.dy).clamp(0.0, 420.0);
    if (next != _dragOffsetY) {
      _setDismissOffset(next);
    }
  }

  void _onVerticalDragEnd(DragEndDetails details) {
    if (_pageProgress(_contentController) > 0) return;
    final velocity = details.primaryVelocity ?? 0.0;
    if (_dragOffsetY >= 100.0 || velocity >= 650.0) {
      routeBack(context, '/discover');
      return;
    }
    _restoreDismissOffset();
  }

  void _restoreDismissOffset() {
    if (_dragOffsetY <= 0.5 || MediaQuery.disableAnimationsOf(context)) {
      _dismissSpringController.stop();
      _setDismissOffset(0.0);
      return;
    }
    _springStartOffset = _dragOffsetY;
    _dismissSpringController.forward(from: 0.0);
  }

  Future<void> _showOptions() async {
    if (_optionsOpen.value) return;
    _optionsOpen.value = true;
    try {
      await showPlayerMoreSheet(
        context,
        onProgress: (depth, parallax) {
          if (mounted) {
            _optionsProgress.value = (depth: depth, parallax: parallax);
          }
        },
      );
    } finally {
      if (mounted) _optionsOpen.value = false;
    }
  }

  Widget _withOptionsDepth(Widget child) {
    final colors = NoraTokens.of(context).colors;
    final background = Color.alphaBlend(colors.scrim, colors.canvas);
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return ValueListenableBuilder(
      valueListenable: _optionsProgress,
      child: RepaintBoundary(child: child),
      builder: (context, progress, child) {
        final depth = reduceMotion ? 0.0 : progress.depth;
        return FractionalTranslation(
          translation: Offset(
            NoraPageEntry.playerMenuParallax * progress.parallax,
            0,
          ),
          child: ColoredBox(
            color: background.withValues(alpha: depth),
            child: Transform.scale(
              alignment: Alignment.topCenter,
              scale:
                  1.0 - (1.0 - MotionTokens.standard.modalScaleBegin) * depth,
              child: ClipRRect(
                borderRadius: BorderRadius.vertical(
                  top: Radius.circular(24.0 * depth),
                ),
                clipBehavior: depth == 0.0 ? Clip.none : Clip.antiAlias,
                child: NoraGlassBackdropScope(
                  enabled: progress.depth == 0.0,
                  child: TickerMode(
                    enabled: progress.depth == 0.0,
                    child: child!,
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  /// 构建播放页:读取播放状态与主题 token,按场景布局(沉浸/标准)渲染
  /// 背景、顶栏、封面/歌词、歌曲信息与播控区。
  @override
  Widget build(BuildContext context) {
    final state = ref.watch(
      playerProvider.select(
        (state) => (
          currentTrack: state.currentTrack,
          catalogTrack: state.catalogTrack,
          resourceTrack: state.resourceTrack,
          isPlaying: state.isPlaying,
          rate: state.rate,
        ),
      ),
    );

    // 从有效主题 provider 获取主题与用户播放器覆盖设置。
    final activeTheme = ref.watch(appearanceEffectiveThemeProvider);
    final themeScene = ref.watch(activeThemeProvider).tokens.player.scene;
    final tokens = activeTheme.tokens;
    final playerTokens = tokens.player;
    final animate = noraAllowsMotion(context, ref);

    // 队列为空时退化用目录曲目构造队列项;两者都为空才展示空态页。
    final track =
        state.currentTrack ??
        (state.catalogTrack == null
            ? null
            : PlaybackQueueItem(
                track: state.catalogTrack!,
                catalogTrack: state.catalogTrack,
              ));
    if (track == null) {
      if (_dragOffsetY != 0.0) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            _dismissSpringController.stop();
            _setDismissOffset(0.0);
          }
        });
      }
      return _withOptionsDepth(_emptyPlayer(context, tokens));
    }
    final catalogTrack = state.catalogTrack;
    final artwork = playerArtwork(
      ref,
      original: catalogTrack,
      resource: state.resourceTrack,
    );
    final cover = artwork.image;
    final originalCover = artwork.fallback;
    final scene = resolveAppearancePlayerScene(
      appearanceScene: playerTokens.scene,
      themeScene: themeScene,
      hasArtwork: cover != null || originalCover != null,
    );
    final useVinyl =
        playerTokens.vinylEnabled ||
        scene.cover.shape == PlayerCoverShape.vinyl;
    final personalizedBackground = appearancePersonalizedBackground(tokens);
    final backgroundSpec =
        playerTokens.scene.preset == PlayerPreset.coverOnly &&
            personalizedBackground != null
        ? personalizedBackground
        : scene.background;
    final playing = state.isPlaying;
    final palette = playerPalette(ref, cover, track.coverGradient);
    final lyricFontSizes = [
      playerTokens.lyricsFontSizeSmall,
      playerTokens.lyricsFontSizeMedium,
      playerTokens.lyricsFontSizeLarge,
    ];
    final immersive = scene.layout == PlayerPageLayout.immersive;
    // 前景(文字/图标)明暗:scene.foreground 可覆盖主题亮度,
    // 用于浅色主题下深色遮罩 + 白字的沉浸播放页。
    final darkBackdrop = switch (scene.foreground) {
      PlayerForeground.light => true,
      PlayerForeground.dark => false,
      PlayerForeground.auto => Theme.of(context).brightness == Brightness.dark,
    };
    final vibrantPalette = vibrantPlayerPalette(
      palette,
      tokens.colors.accent,
      isDark: darkBackdrop,
    );

    PlayerBackdrop backdrop(PlayerBackgroundSpec spec, double blur) {
      return PlayerBackdrop(
        spec: spec,
        colors: vibrantPalette,
        overlay: _overlayColors(
          playerTokens,
          vibrantPalette,
          mode: spec.mode,
          darkBackdrop: darkBackdrop,
        ),
        blur: blur,
        imageOpacity: tokens.backgroundImageOpacity,
        darkBackdrop: darkBackdrop,
        image: cover,
        fallbackImage: originalCover,
        animate: playing && animate,
      );
    }

    final stagePadding = EdgeInsets.symmetric(
      horizontal: playerTokens.topBarPaddingH,
    );
    final coverStage = immersive
        ? Semantics(
            button: true,
            label: '查看歌词',
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _openLyrics,
              child: const SizedBox.expand(),
            ),
          )
        : Padding(
            padding: stagePadding,
            child: LayoutBuilder(
              builder: (context, constraints) {
                Widget coverImage({bool embeddedInVinyl = false}) =>
                    PlayerCoverStage(
                      tokens: playerTokens,
                      colors: vibrantPalette,
                      playing: playing,
                      animate: animate && TickerMode.valuesOf(context).enabled,
                      title: track.title,
                      placeholderColors: track.coverGradient,
                      image: cover,
                      fallbackImage: originalCover,
                      onTap: embeddedInVinyl ? null : _openLyrics,
                      embeddedInVinyl: embeddedInVinyl,
                    );

                final screenWidth = MediaQuery.sizeOf(context).width;
                final targetVinylSize = math.max(
                  playerTokens.vinylSize,
                  (screenWidth * 0.80).clamp(220.0, 340.0),
                );
                final vinylSize = math.min(
                  targetVinylSize,
                  math.min(
                    constraints.maxHeight * 0.92,
                    constraints.maxWidth * 0.94,
                  ),
                );
                return Center(
                  child: Semantics(
                    button: true,
                    label: '查看歌词',
                    child: NoraHero(
                      tag: 'nora-active-player-artwork',
                      enabled: !useVinyl,
                      borderRadius: BorderRadius.circular(
                        playerTokens.coverRadius,
                      ),
                      child: useVinyl
                          ? Transform.translate(
                              offset: Offset(
                                playerTokens.tonearmEnabled
                                    ? -vinylSize * 0.018
                                    : 0,
                                0,
                              ),
                              child: Consumer(
                                child: ClipOval(
                                  child: coverImage(embeddedInVinyl: true),
                                ),
                                builder: (context, ref, child) {
                                  final visible = noraIsVisible(context, ref);
                                  final progress =
                                      playerTokens.tonearmEnabled && visible
                                      ? ref.watch(
                                          playerProvider.select((state) {
                                            final total =
                                                state.duration?.inSeconds ?? 0;
                                            return total > 0
                                                ? (state.progress / total)
                                                      .clamp(0.0, 1.0)
                                                : 0.0;
                                          }),
                                        )
                                      : 0.0;
                                  return VinylRecord(
                                    size: vinylSize,
                                    playing: playing && visible,
                                    rotationDuration:
                                        playerTokens.vinylRotationDuration,
                                    tonearmEnabled: playerTokens.tonearmEnabled,
                                    tonearmRotationAngle:
                                        playerTokens.tonearmRotationAngle,
                                    progress: progress,
                                    haloColors: vibrantPalette,
                                    trackKey:
                                        catalogTrack?.key.toString() ??
                                        track.id,
                                    onTap: _openLyrics,
                                    child: child!,
                                  );
                                },
                              ),
                            )
                          : coverImage(),
                    ),
                  ),
                );
              },
            ),
          );

    final lyricsBackground = scene.lyricsBackground;
    final lyricsStage = Stack(
      fit: StackFit.expand,
      children: [
        // 自定义歌词背景限定在歌词区域，边缘融入共享背景。
        if (lyricsBackground != null && lyricsBackground != scene.background)
          ShaderMask(
            blendMode: BlendMode.dstIn,
            shaderCallback: const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Colors.transparent,
                Colors.white,
                Colors.white,
                Colors.transparent,
              ],
              stops: [0, 0.08, 0.92, 1],
            ).createShader,
            child: backdrop(
              lyricsBackground,
              playerTokens.lyricsBackgroundBlur,
            ),
          ),
        Padding(
          padding: stagePadding,
          child: _buildLyrics(
            style: scene.lyrics,
            darkBackdrop: darkBackdrop,
            fontSize: lyricFontSizes[_lyricFontIndex],
          ),
        ),
      ],
    );

    final page = Scaffold(
      resizeToAvoidBottomInset: false,
      body: Stack(
        children: [
          Positioned.fill(
            child: backdrop(
              backgroundSpec,
              playerTokens.backgroundBlurIntensity,
            ),
          ),
          SafeArea(
            bottom: false,
            child: Column(
              children: [
                Padding(
                  padding: stagePadding.copyWith(
                    top: playerTokens.topBarPaddingTop,
                  ),
                  child: _PlayerTopBar(
                    controller: _contentController,
                    title: catalogTrack?.title ?? track.title,
                    darkBackdrop: darkBackdrop,
                    onDismiss: () => routeBack(context, '/discover'),
                    onShowCover: () => _showPage(_coverPage),
                    onOpenLyrics: _openLyrics,
                    onChangeFont: () => setState(
                      () => _lyricFontIndex =
                          (_lyricFontIndex + 1) % lyricFontSizes.length,
                    ),
                  ),
                ),
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, constraints) => _buildPager(
                      width: constraints.maxWidth,
                      cover: coverStage,
                      lyrics: lyricsStage,
                    ),
                  ),
                ),
                SafeArea(
                  top: false,
                  child: ValueListenableBuilder<bool>(
                    valueListenable: _optionsOpen,
                    builder: (context, covered, child) =>
                        NoraGlassBackdropScope(enabled: !covered, child: child!),
                    child: PlayerBottomControls(
                      track: track,
                      darkBackdrop: darkBackdrop,
                      onOpenLyrics: _openLyrics,
                      lyricPreviewTransition: (preview) => AnimatedBuilder(
                        animation: _contentController,
                        child: preview,
                        builder: (context, child) {
                          final page = _pageProgress(_contentController);
                          return _fadePageContent(
                            child!,
                            opacity: _pageOpacity(page - _coverPage),
                            active: page.round() == _coverPage,
                          );
                        },
                      ),
                      onModeChanged: _showModeNotice,
                      onShowMore: _showOptions,
                    ),
                  ),
                ),
              ],
            ),
          ),
          // 播放模式浮层层:不拦截手势,居中淡入缩放提示当前模式。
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
    return AnimatedBuilder(
      animation: _contentController,
      child: _withOptionsDepth(page),
      builder: (context, child) {
        final canDismiss = _pageProgress(_contentController) == 0;
        return GestureDetector(
          onVerticalDragUpdate: canDismiss ? _onVerticalDragUpdate : null,
          onVerticalDragEnd: canDismiss ? _onVerticalDragEnd : null,
          onVerticalDragCancel: canDismiss ? _restoreDismissOffset : null,
          child: child,
        );
      },
    );
  }

  Widget _buildPager({
    required double width,
    required Widget cover,
    required Widget lyrics,
  }) {
    final travel = Directionality.of(context) == TextDirection.ltr
        ? width
        : -width;

    // 两页按距各自中心的距离移动和淡出，拖动或点按都走同一轨迹。
    Widget stage(int index, Widget content) => AnimatedBuilder(
      animation: _contentController,
      child: content,
      builder: (context, child) {
        final page = _pageProgress(_contentController);
        final distance = page - index;
        final opacity = _pageOpacity(distance);
        return Visibility(
          visible: opacity > 0.01,
          maintainState: true,
          child: _fadePageContent(
            Transform.translate(
              offset: Offset(travel * distance * 0.28, 0),
              child: index == _coverPage
                  ? Transform.scale(
                      scale: 1.0 - distance.abs() * 0.12,
                      child: child,
                    )
                  : child,
            ),
            opacity: opacity,
            active: page.round() == index,
          ),
        );
      },
    );

    return PageView(
      controller: _contentController,
      onPageChanged: (page) {
        if (page == _lyricsPage) _loadLyricsAfterFrame();
      },
      // 唱片柔影可以超出分页区域，自然过渡到下方的共享背景。
      clipBehavior: Clip.none,
      // 保留相邻页布局，进入视口时再同步当前歌词行。
      allowImplicitScrolling: true,
      children: [
        stage(_coverPage, cover),
        stage(_lyricsPage, ClipRect(child: lyrics)),
      ],
    );
  }

  Widget _buildLyrics({
    required PlayerLyricsSpec style,
    required bool darkBackdrop,
    required double fontSize,
  }) => Consumer(
    builder: (context, ref, _) {
      final state = ref.watch(
        playerProvider.select(
          (state) => (
            trackId: state.currentTrack?.id,
            lyrics: state.lyrics,
            loading: state.lyricsLoading,
            error: state.lyricsError,
          ),
        ),
      );
      final tokens = NoraTokens.of(context);
      final lines = state.lyrics?.lines ?? const <LyricLine>[];
      final Widget content;
      if (state.error != null || lines.isEmpty) {
        content = Center(
          child: SingleChildScrollView(
            child: PlayerLyricsStatus(
              padding: EdgeInsets.symmetric(
                horizontal: tokens.space.xxl,
                vertical: tokens.space.sm,
              ),
              message: state.error ?? '暂无歌词',
              onRetry: () => ref.read(playerProvider.notifier).retryLyrics(),
            ),
          ),
        );
      } else {
        final visible = noraIsVisible(context, ref);
        final index = playerProvider.select(
          (state) => math.max(
            0,
            lyricIndexAt(
              lines,
              state.playbackPosition ?? Duration(seconds: state.progress),
            ),
          ),
        );
        content = CenteredLyrics(
          lines: lines,
          translations: state.lyrics?.translatedLines ?? const <LyricLine>[],
          activeIndex: visible ? ref.watch(index) : ref.read(index),
          followPlayback: visible,
          animate: noraAllowsMotion(context, ref),
          style: style,
          darkBackdrop: darkBackdrop,
          fontSize: fontSize,
          onSeek: (position) => _seekFromLyrics(position, state.trackId),
        );
      }
      return NoraSkeletonTransition(
        key: ValueKey(state.trackId),
        loading: state.loading && lines.isEmpty,
        skeleton: Center(
          child: SingleChildScrollView(
            padding: EdgeInsets.symmetric(horizontal: tokens.space.xxl),
            child: NoraSkeletonGroup(
              label: '加载歌词',
              child: NoraSkeletonLine(
                alignment: style.align == PlayerLyricsAlign.left
                    ? Alignment.centerLeft
                    : Alignment.center,
                style: tokens.typo.body.copyWith(
                  fontSize: fontSize,
                  height: style.lineHeight,
                ),
                widthFactors: const [0.49, 0.67, 0.79, 0.62, 0.42],
              ),
            ),
          ),
        ),
        child: content,
      );
    },
  );

  void _seekFromLyrics(Duration position, String? trackId) {
    final state = ref.read(playerProvider);
    final duration = state.duration;
    if (duration == null || state.currentTrack?.id != trackId) return;
    final player = ref.read(playerProvider.notifier);
    player.seekTo(position.inMicroseconds / duration.inMicroseconds);
    if (!state.isPlaying) unawaited(player.resume());
  }

  /// 无播放队列项时展示的空态播放页。
  Widget _emptyPlayer(BuildContext context, NoraThemeTokens tokens) {
    return Scaffold(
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
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () => context.go('/discover'),
              child: const Text('去发现音乐'),
            ),
          ],
        ),
      ),
    );
  }

  /// 展示播放模式浮层,1.2 秒后自动隐藏;连续切换时重置计时。
  void _showModeNotice(PlaybackMode mode) {
    _modeNoticeTimer?.cancel();
    setState(() => _modeNotice = mode);
    _modeNoticeTimer = Timer(const Duration(milliseconds: 1200), () {
      if (mounted) setState(() => _modeNotice = null);
    });
  }
}

/// 展示刚切换的播放模式的玻璃拟态浮层提示。
class _PlaybackModeNotice extends StatelessWidget {
  /// 以指定 [mode] 创建模式浮层。
  const _PlaybackModeNotice({super.key, required this.mode});

  /// 要展示的播放模式。
  final PlaybackMode mode;

  /// 构建浮层内容:圆形模式图标 + 模式名称。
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
            child: Icon(
              playbackModeIcon(mode),
              size: tokens.space.xxl,
              color: tokens.colors.accent,
            ),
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
            style: tokens.typo.label.copyWith(
              color: tokens.colors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

/// 极简去外框顶栏：左侧收起箭头、黑胶页居中极简胶囊指示点（右上角留空）、歌词页居中歌名 + 右侧无外框 TT 字号按钮。
class _PlayerTopBar extends StatelessWidget {
  const _PlayerTopBar({
    required this.controller,
    required this.title,
    required this.darkBackdrop,
    required this.onDismiss,
    required this.onShowCover,
    required this.onOpenLyrics,
    required this.onChangeFont,
  });

  final PageController controller;
  final String title;
  final bool darkBackdrop;
  final VoidCallback onDismiss;
  final VoidCallback onShowCover;
  final VoidCallback onOpenLyrics;
  final VoidCallback onChangeFont;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraTokens.of(context);
    final player = tokens.player;
    final navColor = darkBackdrop
        ? const Color(0xFFF7F6F3)
        : const Color(0xFF1E2530);
    final titleFontSize = math.max(16.5, player.lyricsTitleFontSize);
    final titleStyle = tokens.typo.body.copyWith(
      fontSize: titleFontSize,
      fontWeight: FontWeight.w600,
      letterSpacing: -0.2,
      color: navColor,
    );
    final titleHeight =
        MediaQuery.textScalerOf(context).scale(titleFontSize) *
        (titleStyle.height ?? 1.25);
    const buttonExtent = 44.0;
    final height = math.max(
      48.0,
      math.max(titleHeight, buttonExtent),
    );

    final lyricsTitle = Semantics(
      header: true,
      hint: '返回封面',
      child: TextButton(
        style: TextButton.styleFrom(
          foregroundColor: navColor,
          padding: EdgeInsets.symmetric(horizontal: tokens.space.xs),
          minimumSize: const Size(0, buttonExtent),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        onPressed: onShowCover,
        child: Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          softWrap: false,
          style: titleStyle,
        ),
      ),
    );

    final back = Center(
      widthFactor: 1,
      child: _MinimalNavIconButton(
        tooltip: '收起播放器',
        size: buttonExtent,
        onTap: onDismiss,
        child: Icon(
          Icons.keyboard_arrow_down_rounded,
          size: 26,
          color: navColor,
        ),
      ),
    );

    final fontButton = _MinimalNavIconButton(
      tooltip: '切换歌词字号',
      size: buttonExtent,
      onTap: onChangeFont,
      child: Text.rich(
        TextSpan(
          text: 'T',
          style: TextStyle(
            fontSize: 16.5,
            fontWeight: FontWeight.w600,
            letterSpacing: -0.4,
            height: 1.0,
            color: navColor,
          ),
          children: const [
            TextSpan(
              text: 'T',
              style: TextStyle(
                fontSize: 12.0,
                fontWeight: FontWeight.w600,
                height: 1.0,
              ),
            ),
          ],
        ),
        maxLines: 1,
        softWrap: false,
      ),
    );

    return SizedBox(
      height: height,
      child: AnimatedBuilder(
        animation: controller,
        builder: (context, child) {
          final page = _pageProgress(controller);
          final showingLyrics = page.round() == _lyricsPage;
          final coverOpacity = _pageOpacity(page - _coverPage);
          final lyricsOpacity = _pageOpacity(page - _lyricsPage);

          final pageIndicator = Semantics(
            button: true,
            label: '切换黑胶与歌词页',
            child: GestureDetector(
              key: const ValueKey('player-page-indicator'),
              behavior: HitTestBehavior.opaque,
              onTap: showingLyrics ? onShowCover : onOpenLyrics,
              child: SizedBox(
                height: buttonExtent,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _PageIndicatorDot(
                        width: lerpDouble(16.0, 5.0, page)!,
                        color: Color.lerp(
                          navColor,
                          navColor.withValues(alpha: 0.24),
                          page,
                        )!,
                      ),
                      const SizedBox(width: 6),
                      _PageIndicatorDot(
                        width: lerpDouble(5.0, 16.0, page)!,
                        color: Color.lerp(
                          navColor.withValues(alpha: 0.24),
                          navColor,
                          page,
                        )!,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );

          return NavigationToolbar(
            middleSpacing: tokens.space.sm,
            leading: back,
            middle: Stack(
              alignment: Alignment.center,
              children: [
                _fadePageContent(
                  pageIndicator,
                  opacity: coverOpacity,
                  active: !showingLyrics,
                ),
                _fadePageContent(
                  lyricsTitle,
                  opacity: lyricsOpacity,
                  active: showingLyrics,
                ),
              ],
            ),
            trailing: SizedBox.square(
              dimension: buttonExtent,
              child: _fadePageContent(
                Transform.scale(
                  scale: 0.88 + lyricsOpacity * 0.12,
                  transformHitTests: false,
                  child: fontButton,
                ),
                opacity: lyricsOpacity,
                active: showingLyrics,
              ),
            ),
          );
        },
      ),
    );
  }
}

/// 顶栏极简胶囊指示点。
class _PageIndicatorDot extends StatelessWidget {
  const _PageIndicatorDot({required this.width, required this.color});

  final double width;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: 5,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(999),
      ),
    );
  }
}

/// 去外框极简导航图标按钮：无白底、无描边、无投影，保留 44x44 透明点击热区与轻按反馈。
class _MinimalNavIconButton extends StatefulWidget {
  const _MinimalNavIconButton({
    required this.tooltip,
    required this.size,
    required this.onTap,
    required this.child,
  });

  final String tooltip;
  final double size;
  final VoidCallback onTap;
  final Widget child;

  @override
  State<_MinimalNavIconButton> createState() => _MinimalNavIconButtonState();
}

class _MinimalNavIconButtonState extends State<_MinimalNavIconButton> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (_pressed != value) {
      setState(() => _pressed = value);
    }
  }

  @override
  Widget build(BuildContext context) {
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 140);
    return Tooltip(
      message: widget.tooltip,
      child: Semantics(
        button: true,
        label: widget.tooltip,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (_) => _setPressed(true),
          onTapUp: (_) => _setPressed(false),
          onTapCancel: () => _setPressed(false),
          onTap: widget.onTap,
          child: SizedBox.square(
            dimension: widget.size,
            child: AnimatedOpacity(
              duration: duration,
              opacity: _pressed ? 0.42 : 1.0,
              child: AnimatedScale(
                duration: duration,
                scale: _pressed ? 0.92 : 1.0,
                child: Center(child: widget.child),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 背景上方的遮罩渐变,保证前景文字可读。
///
/// 内置主题的基础色是不透明的:线性遮罩中混入封面取色([palette] 主色/辅色),
/// 顶部着色更浓、底部回归基础色,背景随封面呈现明显的色彩渐变,同时保持
/// 文字与控制区可读。主题包若已把基础色写成半透明(如 0x5C140D08),说明
/// 它选择让模糊封面直接透出,此时尊重其设置,沿用原来的明暗遮罩。
Gradient _overlayColors(
  NoraPlayerTokens t,
  List<Color> palette, {
  required PlayerBackgroundMode mode,
  required bool darkBackdrop,
}) {
  if (mode == PlayerBackgroundMode.coverFocus ||
      mode == PlayerBackgroundMode.coverOnly) {
    final scrimBase = darkBackdrop
        ? const Color(0xFF0A0C12)
        : Color(t.lightBackgroundBase);
    return LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      stops: const [0.0, 0.16, 0.56, 1.0],
      colors: [
        scrimBase.withValues(alpha: 0.24),
        scrimBase.withValues(alpha: 0.06),
        scrimBase.withValues(alpha: darkBackdrop ? 0.82 : 0.78),
        scrimBase.withValues(alpha: darkBackdrop ? 0.92 : 0.88),
      ],
    );
  }

  final o = t.backgroundOverlayOpacity;
  final primary = palette.isNotEmpty ? palette.first : null;
  final secondary = palette.length > 1 ? palette[1] : primary;
  if (darkBackdrop) {
    final base = Color(t.darkBackgroundBase);
    final alpha = base.a;
    if (alpha < 0.99 || primary == null) {
      return LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          Color.lerp(base, Colors.black, o * 0.5)!.withValues(alpha: alpha),
          Color.lerp(
            base,
            Colors.black,
            o * 0.7,
          )!.withValues(alpha: (alpha * 1.4).clamp(0.0, 1.0)),
        ],
      );
    }
    return LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [
        Color.lerp(
          Color.lerp(base, primary, 0.45)!,
          Colors.black,
          o * 0.25,
        )!.withValues(alpha: 0.66),
        Color.lerp(
          Color.lerp(base, secondary!, 0.25)!,
          Colors.black,
          o * 0.45,
        )!.withValues(alpha: 0.82),
      ],
    );
  }
  final base = Color(t.lightBackgroundBase);
  final alpha = base.a;
  if (alpha < 0.99 || primary == null) {
    return LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [
        Color.lerp(base, Colors.white, o * 0.5)!.withValues(alpha: alpha),
        Color.lerp(
          base,
          Colors.white,
          o * 0.7,
        )!.withValues(alpha: (alpha * 1.4).clamp(0.0, 1.0)),
      ],
    );
  }
  // 浅色雾霾蓝柔和渐变，并与专辑封面取色自然融合
  final mistyTop = Color.lerp(const Color(0xFFAEB8CA), base, 0.25)!;
  final mistyMid = Color.lerp(const Color(0xFFC3CBD9), base, 0.35)!;
  final mistyBottom = Color.lerp(const Color(0xFFB9C1D1), base, 0.25)!;
  return LinearGradient(
    begin: const Alignment(-0.26, -1.0),
    end: const Alignment(0.26, 1.0),
    stops: const [0.0, 0.48, 1.0],
    colors: [
      Color.lerp(mistyTop, primary, 0.26)!.withValues(alpha: 0.76),
      Color.lerp(mistyMid, secondary!, 0.18)!.withValues(alpha: 0.72),
      Color.lerp(mistyBottom, secondary, 0.22)!.withValues(alpha: 0.80),
    ],
  );
}

/// 打开播放选项。选中操作时由菜单负责衔接下一页或弹层。
Future<void> showPlayerMoreSheet(
  BuildContext context, {
  void Function(double depth, double parallax)? onProgress,
}) async {
  if (ModalRoute.isCurrentOf(context) == false) return;

  final navigator = Navigator.of(context, rootNavigator: true);
  final tokens = NoraTokens.of(context);
  final route = PlayerOptionsSheetRoute(
    barrierColor: tokens.colors.scrim.withValues(
      alpha: MotionTokens.standard.playerScrimAlpha,
    ),
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    reduceMotion: MediaQuery.disableAnimationsOf(context),
    themes: InheritedTheme.capture(from: context, to: navigator.context),
    onStageProgress: onProgress,
    child: const _PlayerMoreSheet(),
  );
  final result = navigator.push(route);
  if (onProgress != null) {
    await route.completed;
    onProgress(0.0, 0.0);
  }
  await result;
}

/// 「更多」播放选项弹层:睡眠定时、倍速播放与各项歌曲操作。
class _PlayerMoreSheet extends ConsumerStatefulWidget {
  /// 创建播放选项弹层。
  const _PlayerMoreSheet();

  @override
  ConsumerState<_PlayerMoreSheet> createState() => _PlayerMoreSheetState();
}

class _PlayerMoreSheetState extends ConsumerState<_PlayerMoreSheet> {
  bool _openingAction = false;

  PlayerOptionsSheetRoute? get _activeMenu {
    final route = ModalRoute.of(context);
    if (_openingAction ||
        route is! PlayerOptionsSheetRoute ||
        !route.isCurrent) {
      return null;
    }
    return route;
  }

  /// 构建睡眠定时与倍速选项区,以及评论/音效/投屏/歌单/下载等操作列表。
  @override
  Widget build(BuildContext context) {
    final tokens = NoraTokens.of(context);
    final player = ref.watch(
      playerProvider.select(
        (state) => (
          currentTrack: state.currentTrack,
          catalogTrack: state.catalogTrack,
          rate: state.rate,
        ),
      ),
    );
    final rate = player.rate;
    final options = ref.watch(playbackOptionsProvider);
    final controller = ref.read(playbackOptionsProvider.notifier);
    final sheetTrack =
        player.currentTrack ??
        (player.catalogTrack == null
            ? null
            : PlaybackQueueItem(
                track: player.catalogTrack!,
                catalogTrack: player.catalogTrack,
              ));
    final trackTitle = sheetTrack?.track.title;
    final trackArtist = sheetTrack?.track.artists
        .map((artist) => artist.name)
        .join(' / ');
    final trackSummary = (trackTitle != null && trackTitle.isNotEmpty)
        ? (trackArtist != null && trackArtist.isNotEmpty
              ? '$trackTitle · $trackArtist'
              : trackTitle)
        : null;
    final downloadableTrack = switch (player.catalogTrack) {
      final track? when canDownloadTrack(track) => track,
      _ => null,
    };
    final sleepStatusText = options.minutes == null
        ? '已关闭'
        : '剩余 ${options.remaining.inMinutes}:${(options.remaining.inSeconds % 60).toString().padLeft(2, '0')}';
    final rateLabel = rate == 2.0 ? '2.0x' : '${rate}x';
    final cardPad = tokens.space.md + tokens.space.xxs;

    final settingRows = <Widget>[
      if (isIOS)
        _OptionsActionRow(
          icon: Icons.airplay_rounded,
          title: 'AirPlay',
          horizontalPadding: cardPad,
          trailing: SizedBox.square(
            dimension: kMinInteractiveDimension,
            // UIKit 视图单独合成，弹窗覆盖期间将其移出渲染树。
            child: _openingAction || ModalRoute.isCurrentOf(context) == false
                ? null
                : const UiKitView(viewType: 'noramusic/ios_airplay'),
          ),
        ),
      _OptionsActionRow(
        icon: Icons.tune_rounded,
        title: '音效',
        horizontalPadding: cardPad,
        showChevron: true,
        onTap: () => _openPage('/player/effects'),
      ),
      _OptionsActionRow(
        icon: Icons.directions_car_outlined,
        title: '驾驶模式',
        horizontalPadding: cardPad,
        showChevron: true,
        onTap: () => _openPage('/drive-mode'),
      ),
      if (!isIOS)
        _OptionsActionRow(
          icon: Icons.cast_rounded,
          title: '投屏播放',
          horizontalPadding: cardPad,
          showChevron: true,
          enabled: player.catalogTrack != null,
          onTap: player.catalogTrack == null
              ? null
              : () => _activeMenu?.showPane(
                  PlayerOptionsPane.cast,
                  const PlayerCastSheet(),
                ),
        ),
    ];

    final quickActions = <Widget>[
      Expanded(
        child: _QuickActionTile(
          icon: Icons.chat_bubble_outline_rounded,
          label: '评论',
          enabled: sheetTrack != null,
          onTap: sheetTrack == null ? null : () => _openComments(sheetTrack),
        ),
      ),
      SizedBox(width: tokens.space.sm),
      Expanded(
        child: _QuickActionTile(
          icon: Icons.playlist_add_rounded,
          label: '加入歌单',
          enabled: player.catalogTrack != null,
          onTap: player.catalogTrack == null
              ? null
              : () => _openPlaylist(player.catalogTrack!),
        ),
      ),
      if (downloadableTrack != null) ...[
        SizedBox(width: tokens.space.sm),
        Expanded(
          child: _QuickActionTile(
            icon: Icons.download_rounded,
            label: '下载',
            onTap: () => _openDownload(downloadableTrack),
          ),
        ),
      ],
      SizedBox(width: tokens.space.sm),
      Expanded(
        child: _QuickActionTile(
          icon: Icons.info_outline_rounded,
          label: '歌曲信息',
          onTap: () {
            final track = player.currentTrack;
            if (track == null) {
              _activeMenu?.dismiss();
              return;
            }
            _openPage('/song/${Uri.encodeComponent(track.id)}/info');
          },
        ),
      ),
    ];

    final content = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Semantics(
              header: true,
              namesRoute: true,
              child: Text(
                '播放选项',
                style: tokens.typo.heading.copyWith(
                  fontWeight: FontWeight.w700,
                  color: tokens.colors.textPrimary,
                ),
              ),
            ),
            if (trackSummary != null) ...[
              SizedBox(width: tokens.space.md),
              Expanded(
                child: Text(
                  trackSummary,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.end,
                  style: tokens.typo.caption.copyWith(
                    color: tokens.colors.textTertiary,
                  ),
                ),
              ),
            ],
          ],
        ),
        SizedBox(height: tokens.space.lg),
        Row(children: quickActions),
        SizedBox(height: tokens.space.md),
        _OptionsSectionCard(
          child: Padding(
            padding: EdgeInsets.symmetric(vertical: cardPad),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: cardPad),
                  child: Row(
                    children: [
                      Text(
                        '睡眠定时',
                        style: tokens.typo.caption.copyWith(
                          fontWeight: FontWeight.w700,
                          color: tokens.colors.textSecondary,
                        ),
                      ),
                      const Spacer(),
                      Text(
                        sleepStatusText,
                        style: tokens.typo.caption.copyWith(
                          fontWeight: FontWeight.w600,
                          color: options.minutes == null
                              ? tokens.colors.textTertiary
                              : tokens.colors.accent,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(height: tokens.space.sm),
                _FadingChipStrip(
                  horizontalPadding: cardPad,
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
                Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: cardPad,
                    vertical: tokens.space.sm + tokens.space.xxs,
                  ),
                  child: Divider(height: 1, color: tokens.colors.hairline),
                ),
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: cardPad),
                  child: Row(
                    children: [
                      Text(
                        '倍速播放',
                        style: tokens.typo.caption.copyWith(
                          fontWeight: FontWeight.w700,
                          color: tokens.colors.textSecondary,
                        ),
                      ),
                      const Spacer(),
                      Text(
                        rateLabel,
                        style: tokens.typo.caption.copyWith(
                          fontWeight: FontWeight.w600,
                          color: tokens.colors.accent,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(height: tokens.space.sm),
                _FadingChipStrip(
                  horizontalPadding: cardPad,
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
              ],
            ),
          ),
        ),
        if (options.error != null) ...[
          SizedBox(height: tokens.space.sm),
          Row(
            children: [
              Expanded(
                child: Text(
                  options.error!,
                  style: tokens.typo.caption.copyWith(
                    color: tokens.colors.danger,
                  ),
                ),
              ),
              if (options.error!.startsWith('定时'))
                TextButton(
                  onPressed: controller.retryPause,
                  child: const Text('重试暂停'),
                ),
            ],
          ),
        ],
        SizedBox(height: tokens.space.md),
        _OptionsSectionCard(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < settingRows.length; i++) ...[
                if (i > 0)
                  Divider(
                    height: 1,
                    indent: cardPad + tokens.heights.iconMd + tokens.space.md,
                    endIndent: cardPad,
                    color: tokens.colors.hairline,
                  ),
                settingRows[i],
              ],
            ],
          ),
        ),
      ],
    );
    return IgnorePointer(ignoring: _openingAction, child: content);
  }

  void _openComments(PlaybackQueueItem track) {
    final opened = _activeMenu?.showPane(
      PlayerOptionsPane.comments,
      PlayerCommentsContent(track: track),
    );
    if (opened == true) {
      unawaited(ref.read(playerProvider.notifier).loadCommentsOnOpen());
    }
  }

  Future<void> _openPage(String location) => _openOverlay(
    () => context.push<void>(location, extra: NoraPageEntry.playerMenu),
  );

  Future<void> _openOverlay(Future<void> Function() open) async {
    if (_activeMenu == null) return;
    setState(() => _openingAction = true);
    try {
      await open();
    } finally {
      if (mounted) setState(() => _openingAction = false);
    }
  }

  void _openPlaylist(Track track) {
    final menu = _activeMenu;
    if (menu == null) return;
    final rootContext = Navigator.of(context, rootNavigator: true).context;
    final container = ProviderScope.containerOf(context, listen: false);
    final notifier = container.read(libraryProvider.notifier);
    final persistence = container.read(libraryPersistenceProvider);
    final messenger = ScaffoldMessenger.maybeOf(rootContext);
    menu.showPane(
      PlayerOptionsPane.playlist,
      PlaylistPickerContent(
        track: track,
        onSelected: (playlist) {
          if (!menu.isCurrent || !rootContext.mounted) return;
          menu.dismiss();
          unawaited(
            CatalogTrackActions.persistTrackToPlaylist(
              notifier: notifier,
              persistence: persistence,
              playlist: playlist,
              track: track,
              messenger: messenger,
            ),
          );
        },
      ),
    );
  }

  /// 选择下载音质后创建下载任务并 toast 提示,成功后关闭弹层。
  void _openDownload(Track track) {
    final menu = _activeMenu;
    if (menu == null) return;
    final rootContext = Navigator.of(context, rootNavigator: true).context;
    final library = ProviderScope.containerOf(
      context,
      listen: false,
    ).read(libraryProvider.notifier);
    final messenger = ScaffoldMessenger.maybeOf(rootContext);
    final router = GoRouter.of(rootContext);
    menu.showPane(
      PlayerOptionsPane.download,
      DownloadQualityContent(
        tracks: [track],
        onSelected: (choice) {
          if (!menu.isCurrent || !rootContext.mounted) return;
          menu.dismiss();
          final created = library.createDownloadTask(
            track,
            quality: choice.quality,
          );
          messenger?.showSnackBar(
            SnackBar(
              content: Text(created ? '已加入下载任务' : '这首歌已在下载任务中'),
              action: SnackBarAction(
                label: '查看任务',
                onPressed: () => router.push('/library/downloads'),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// 播放选项表中的轻半透明分组卡片。
class _OptionsSectionCard extends StatelessWidget {
  const _OptionsSectionCard({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraTokens.of(context);
    final isDark = tokens.brightness == Brightness.dark;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: tokens.colors.surface.withValues(alpha: isDark ? 0.42 : 0.68),
        borderRadius: tokens.shape.rMd,
        border: Border.all(
          color: isDark
              ? tokens.colors.hairline
              : tokens.colors.surface.withValues(alpha: 0.72),
          width: 0.8,
        ),
      ),
      child: ClipRRect(borderRadius: tokens.shape.rMd, child: child),
    );
  }
}

/// 播放选项顶部的快捷操作宫格卡片（评论、加入歌单、下载、歌曲信息）。
class _QuickActionTile extends StatelessWidget {
  const _QuickActionTile({
    required this.icon,
    required this.label,
    required this.onTap,
    this.enabled = true,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraTokens.of(context);
    final isDark = tokens.brightness == Brightness.dark;
    final active = enabled && onTap != null;
    final fgColor = active
        ? tokens.colors.textPrimary
        : tokens.colors.textTertiary;
    final iconColor = active
        ? tokens.colors.textPrimary.withValues(alpha: 0.86)
        : tokens.colors.textTertiary;

    return Semantics(
      button: true,
      enabled: active,
      label: label,
      child: NoraButtonScale(
        enabled: active,
        pressScale: 0.96,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: tokens.colors.surface.withValues(
              alpha: isDark ? 0.42 : 0.68,
            ),
            borderRadius: tokens.shape.rMd,
            border: Border.all(
              color: isDark
                  ? tokens.colors.hairline
                  : tokens.colors.surface.withValues(alpha: 0.72),
              width: 0.8,
            ),
          ),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              borderRadius: tokens.shape.rMd,
              onTap: active ? onTap : null,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: tokens.heights.touchTarget + tokens.space.lg,
                ),
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: tokens.space.xs,
                    vertical: tokens.space.md,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(icon, size: tokens.heights.iconMd, color: iconColor),
                      SizedBox(height: tokens.space.xs + tokens.space.xxs),
                      Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: tokens.typo.caption.copyWith(
                          fontWeight: FontWeight.w500,
                          color: fgColor,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 播放选项分组卡片中的标准设置行。
class _OptionsActionRow extends StatelessWidget {
  const _OptionsActionRow({
    required this.icon,
    required this.title,
    required this.horizontalPadding,
    this.trailing,
    this.showChevron = false,
    this.enabled = true,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final double horizontalPadding;
  final Widget? trailing;
  final bool showChevron;
  final bool enabled;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraTokens.of(context);
    final active = enabled && (onTap != null || trailing != null);
    final fgColor = active
        ? tokens.colors.textPrimary
        : tokens.colors.textTertiary;
    final iconColor = active
        ? tokens.colors.textPrimary.withValues(alpha: 0.86)
        : tokens.colors.textTertiary;

    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: enabled ? onTap : null,
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: tokens.heights.rowCompact - 4),
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: horizontalPadding,
              vertical: tokens.space.sm,
            ),
            child: Row(
              children: [
                Icon(icon, size: tokens.heights.iconMd, color: iconColor),
                SizedBox(width: tokens.space.md),
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: tokens.typo.body.copyWith(
                      fontWeight: FontWeight.w500,
                      color: fgColor,
                    ),
                  ),
                ),
                if (trailing != null)
                  trailing!
                else if (showChevron)
                  Icon(
                    Icons.chevron_right_rounded,
                    size: tokens.heights.iconMd,
                    color: tokens.colors.textTertiary,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 带动态左右渐隐边缘的横向胶囊条，避免滚动边界与选中光晕被生硬裁切。
class _FadingChipStrip extends StatefulWidget {
  const _FadingChipStrip({
    required this.horizontalPadding,
    required this.children,
  });

  final double horizontalPadding;
  final List<Widget> children;

  @override
  State<_FadingChipStrip> createState() => _FadingChipStripState();
}

class _FadingChipStripState extends State<_FadingChipStrip> {
  static const _fadeDistance = 24.0;
  final _scrollController = ScrollController();
  double _leftFade = 0.0;
  double _rightFade = 0.0;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_updateFades);
    WidgetsBinding.instance.addPostFrameCallback((_) => _updateFades());
  }

  @override
  void dispose() {
    _scrollController.removeListener(_updateFades);
    _scrollController.dispose();
    super.dispose();
  }

  void _updateFades() {
    if (!mounted || !_scrollController.hasClients) return;
    final pos = _scrollController.position;
    final nextLeft = pos.maxScrollExtent <= 0.5
        ? 0.0
        : (pos.pixels / _fadeDistance).clamp(0.0, 1.0);
    final nextRight = pos.maxScrollExtent <= 0.5
        ? 0.0
        : ((pos.maxScrollExtent - pos.pixels) / _fadeDistance).clamp(0.0, 1.0);
    if ((nextLeft - _leftFade).abs() > 0.01 ||
        (nextRight - _rightFade).abs() > 0.01) {
      setState(() {
        _leftFade = nextLeft;
        _rightFade = nextRight;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = NoraTokens.of(context);
    final strip = NotificationListener<ScrollMetricsNotification>(
      onNotification: (_) {
        _updateFades();
        return false;
      },
      child: SingleChildScrollView(
        controller: _scrollController,
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        padding: EdgeInsets.symmetric(
          horizontal: widget.horizontalPadding,
          vertical: tokens.space.xs,
        ),
        child: Row(
          children: [
            for (var i = 0; i < widget.children.length; i++) ...[
              if (i > 0) SizedBox(width: tokens.space.sm),
              widget.children[i],
            ],
          ],
        ),
      ),
    );

    if (_leftFade <= 0.0 && _rightFade <= 0.0) {
      return strip;
    }

    return ShaderMask(
      blendMode: BlendMode.dstIn,
      shaderCallback: (bounds) {
        final width = bounds.width;
        if (width <= 0) {
          return const LinearGradient(
            colors: [Colors.black, Colors.black],
          ).createShader(bounds);
        }
        final stop = (_fadeDistance / width).clamp(0.02, 0.25);
        return LinearGradient(
          colors: [
            Colors.black.withValues(alpha: 1.0 - _leftFade),
            Colors.black,
            Colors.black,
            Colors.black.withValues(alpha: 1.0 - _rightFade),
          ],
          stops: [0.0, stop, 1.0 - stop, 1.0],
        ).createShader(bounds);
      },
      child: strip,
    );
  }
}

/// 播放选项表中的胶囊选项按钮(睡眠定时/倍速共用)。
class _RateChip extends StatelessWidget {
  /// 创建胶囊选项按钮;[onTap] 为 null 表示禁用。
  const _RateChip({
    required this.label,
    required this.active,
    required this.onTap,
  });

  /// 按钮文案。
  final String label;
  /// 是否为选中项(高亮填充)。
  final bool active;
  /// 点击回调。
  final VoidCallback? onTap;

  /// 构建胶囊底色与文本;选中态用主题色填充并发光。
  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final chip = NoraGlassPillButton(
      label: label,
      selected: active,
      lite: true,
      enableBlur: false,
      height: 36,
      padding: EdgeInsets.symmetric(
        horizontal: tokens.space.md + tokens.space.xxs,
      ),
      textStyle: tokens.typo.caption.copyWith(fontWeight: FontWeight.w600),
      onTap: onTap,
    );
    return Semantics(
      button: true,
      selected: active,
      enabled: onTap != null,
      child: onTap == null ? Opacity(opacity: 0.45, child: chip) : chip,
    );
  }
}

/// 自定义睡眠定时对话框:输入 1–1440 分钟。
class _CustomSleepDialog extends StatefulWidget {
  /// 创建自定义睡眠定时对话框。
  const _CustomSleepDialog();
  /// 创建 [_CustomSleepDialogState]。
  @override
  State<_CustomSleepDialog> createState() => _CustomSleepDialogState();
}

/// 睡眠定时对话框状态:持有分钟输入与校验错误。
class _CustomSleepDialogState extends State<_CustomSleepDialog> {
  /// 分钟输入控制器。
  final _text = TextEditingController();
  final _focus = FocusNode();
  Animation<double>? _routeAnimation;
  bool _focusRequested = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final animation = ModalRoute.of(context)?.animation;
    if (_routeAnimation != animation) {
      _routeAnimation?.removeStatusListener(_onRouteStatus);
      _routeAnimation = animation;
      _routeAnimation?.addStatusListener(_onRouteStatus);
    }
    if (animation?.isCompleted ?? true) {
      _onRouteStatus(AnimationStatus.completed);
    }
  }

  void _onRouteStatus(AnimationStatus status) {
    if (_focusRequested || status != AnimationStatus.completed) return;
    _focusRequested = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && ModalRoute.isCurrentOf(context) != false) {
        _focus.requestFocus();
      }
    });
  }

  /// 校验错误提示;为 null 表示无错误。
  String? _error;
  /// 对话框销毁时释放输入控制器。
  @override
  void dispose() {
    _routeAnimation?.removeStatusListener(_onRouteStatus);
    _focus.dispose();
    _text.dispose();
    super.dispose();
  }

  /// 构建输入框与操作按钮;确定时校验 1–1440 整数,通过后带结果 pop。
  @override
  Widget build(BuildContext context) => NoraGlassDialog(
    title: const Text('自定义睡眠定时'),
    content: TextField(
      controller: _text,
      focusNode: _focus,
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
