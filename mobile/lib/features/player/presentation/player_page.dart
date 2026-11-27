import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:noramusic/designsystem/animations/nora_hero.dart';
import 'package:noramusic/designsystem/animations/nora_page_routes.dart';
import 'package:noramusic/designsystem/nora_buttons.dart';
import 'package:noramusic/designsystem/nora_sheet.dart';
import 'package:noramusic/features/player/application/playback_options.dart';
import 'package:noramusic/features/player/presentation/player_cast_sheet.dart';
import 'package:noramusic/features/catalog/presentation/catalog_track_actions.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/designsystem/glass/glass_card.dart';
import 'package:noramusic/features/player/presentation/player_backdrop.dart';
import 'package:noramusic/features/player/presentation/player_cover_stage.dart';
import 'package:noramusic/features/player/presentation/player_transport_controls.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';
import 'package:noramusic/domain/models/lyrics.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/features/player/domain/playback_queue_item.dart';
import 'package:noramusic/features/library/presentation/library_page.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';
import 'package:noramusic/features/player/presentation/player_artwork.dart';
import 'package:noramusic/features/player/presentation/player_lyrics_status.dart';
import 'package:noramusic/features/player/presentation/centered_lyrics.dart';
import 'package:noramusic/features/player/presentation/player_sheets.dart';
import 'package:noramusic/features/library/presentation/download_quality_dialog.dart';
import 'package:noramusic/routing/route_pages.dart';
import 'package:noramusic/theme/tokens/component_tokens.dart';
import 'package:noramusic/features/settings/application/appearance_controller.dart';
import 'package:noramusic/theme/theme_controller.dart';
import 'package:noramusic/features/player/presentation/vinyl_record.dart';

/// 可选播放倍速列表(顶栏倍速循环与播放选项表共用)。
const _rateOptions = [0.5, 0.75, 1.0, 1.25, 1.5, 2.0];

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
  const PlayerPage({super.key});

  /// 创建 [_PlayerPageState]。
  @override
  ConsumerState<PlayerPage> createState() => _PlayerPageState();
}

/// 播放页状态。页面结构由后至内分层:背景氛围层(PlayerBackdrop)→ 顶栏 →
/// 内容区(封面舞台/歌词视图 + 歌曲信息)→ 播控区(进度条 + 传输按钮)→ 播放模式浮层。
class _PlayerPageState extends ConsumerState<PlayerPage>
    with SingleTickerProviderStateMixin {
  /// 内容区是否显示歌词(点击封面/唱片切换)。
  bool _showLyric = false;
  /// 歌词字号档位索引(小/中/大)。
  int _lyricFontIndex = 1;
  /// 是否展开歌词时间校正工具条。
  bool _calibrating = false;
  /// 歌词全局校正偏移(秒)。
  double _lyricOffsetSeconds = 0;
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
    _dismissSpringController = AnimationController(
      vsync: this,
      duration: MotionDurations.playerExit,
    )..addListener(() {
        final t = MotionSpring.sheetCurve.transform(
          _dismissSpringController.value,
        );
        _setDismissOffset(_springStartOffset * (1.0 - t));
      });
  }

  /// 页面销毁时取消模式浮层定时器并释放回弹控制器。
  @override
  void dispose() {
    _modeNoticeTimer?.cancel();
    _dismissSpringController.dispose();
    super.dispose();
  }

  void _setDismissOffset(double offset) {
    _dragOffsetY = offset;
    NoraModalSheetPage.updateDismissOffset(context, offset);
  }

  void _onVerticalDragUpdate(DragUpdateDetails details) {
    if (_showLyric) return;
    _dismissSpringController.stop();
    final next = (_dragOffsetY + details.delta.dy).clamp(0.0, 420.0);
    if (next != _dragOffsetY) {
      _setDismissOffset(next);
    }
  }

  void _onVerticalDragEnd(DragEndDetails details) {
    if (_showLyric) return;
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

  /// 构建播放页:读取播放状态与主题 token,按场景布局(沉浸/标准)渲染
  /// 背景、顶栏、封面/歌词、歌曲信息与播控区。
  @override
  Widget build(BuildContext context) {
    final state = ref.watch(playerProvider);

    // 从有效主题 provider 获取主题与用户播放器覆盖设置。
    final activeTheme = ref.watch(appearanceEffectiveThemeProvider);
    final themeScene = ref.watch(activeThemeProvider).tokens.player.scene;
    final tokens = activeTheme.tokens;
    final playerTokens = tokens.player;
    final animate = !MediaQuery.disableAnimationsOf(context);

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
      return _emptyPlayer(context, tokens);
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
    final useVinyl = playerTokens.vinylEnabled ||
        scene.cover.shape == PlayerCoverShape.vinyl;
    final personalizedBackground = appearancePersonalizedBackground(tokens);
    final backgroundSpec =
        playerTokens.scene.preset == PlayerPreset.coverOnly &&
            personalizedBackground != null
        ? personalizedBackground
        : scene.background;
    final title = catalogTrack?.title ?? track.title;
    final artist = catalogTrack == null
        ? track.artist
        : catalogTrack.artists.map((item) => item.name).join(' / ');
    final playing = state.isPlaying;
    final dur = state.duration?.inSeconds ?? 0;
    final cur = state.progress;
    final rate = state.rate;
    final palette = playerPalette(ref, cover, track.coverGradient);
    final lyricFontSizes = [
      playerTokens.lyricsFontSizeSmall,
      playerTokens.lyricsFontSizeMedium,
      playerTokens.lyricsFontSizeLarge,
    ];
    final immersive = scene.layout == PlayerPageLayout.immersive;
    final alignTrackActions = immersive || useVinyl;
    final contentRightPadding = alignTrackActions
        ? playerTokens.topBarPaddingH
        : 0.0;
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
    final favorite = state.favorites.contains(
      catalogTrack?.key.toString() ?? track.id,
    );

    final page = Scaffold(
      body: Stack(
        children: [
          // 背景层:封面模糊 + 遮罩渐变。
          Positioned.fill(
            child: PlayerBackdrop(
              spec: backgroundSpec,
              colors: vibrantPalette,
              overlay: _overlayColors(
                context,
                playerTokens,
                vibrantPalette,
                mode: backgroundSpec.mode,
                darkBackdrop: darkBackdrop,
              ),
              blur: playerTokens.backgroundBlurIntensity,
              imageOpacity: tokens.backgroundImageOpacity,
              image: cover,
              fallbackImage: originalCover,
              animate: playing && animate,
            ),
          ),
          // 前景内容列:顶栏、封面/歌词区与播控区。
          SafeArea(
            child: Column(
              children: [
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      playerTokens.topBarPaddingH,
                      playerTokens.topBarPaddingTop,
                      alignTrackActions ? 0 : playerTokens.topBarPaddingH,
                      0,
                    ),
                    child: Column(
                      children: [
                        if (immersive)
                          // 沉浸布局:顶栏只保留收起按钮,标题/更多放到歌曲信息行。
                          SizedBox(
                            height: playerTokens.topBarHeight,
                            child: Row(
                              children: [
                                _TopButton(
                                  icon: Icons.expand_more,
                                  darkBackdrop: darkBackdrop,
                                  onTap: () => routeBack(context, '/discover'),
                                ),
                              ],
                            ),
                          )
                        else
                          Container(
                            height: playerTokens.topBarHeight,
                            padding: EdgeInsets.only(right: contentRightPadding),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                _TopButton(
                                  icon: Icons.expand_more,
                                  darkBackdrop: darkBackdrop,
                                  onTap: () => routeBack(context, '/discover'),
                                ),
                                Semantics(
                                  label: '播放速度 ${rate}x，点击切换',
                                  button: true,
                                  child: GestureDetector(
                                    onTap: _cycleRate,
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          '正在播放',
                                          style: tokens.typo.body.copyWith(
                                            fontWeight: FontWeight.w700,
                                            color: _playerTextColor(
                                              darkBackdrop,
                                              isPrimary: true,
                                            ),
                                            letterSpacing: 1,
                                          ),
                                        ),
                                        if (rate != 1.0) ...[
                                          SizedBox(width: tokens.space.sm),
                                          NoraGlassPillButton(
                                            label: '${rate}x',
                                            lite: true,
                                            accentTinted: true,
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 8,
                                              vertical: 2,
                                            ),
                                            textStyle: tokens.typo.label.copyWith(
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                ),
                                // 「更多」已移到歌名行(与收藏并排),
                                // 此处按 _TopButton 尺寸占位,保持标题居中。
                                SizedBox(
                                  width: tokens.space.huge + tokens.space.xs + 2,
                                ),
                              ],
                            ),
                          ),
                        if (immersive) ...[
                          // 沉浸布局:封面铺满背景,点击中部任意位置(含浮动歌词)进入歌词页。
                          Expanded(
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: () => context.push('/player/lyrics'),
                              child: Padding(
                                padding: EdgeInsets.only(
                                  left: tokens.space.xl,
                                  right:
                                      playerTokens.topBarPaddingH +
                                      tokens.space.xl,
                                ),
                                child: Align(
                                  alignment: Alignment.bottomLeft,
                                  child: _ImmersiveLyricLine(
                                    text: _activeLyricText(
                                      state.lyrics?.lines ??
                                          const <LyricLine>[],
                                      Duration(seconds: cur),
                                    ),
                                    color: _playerTextColor(
                                      darkBackdrop,
                                      isPrimary: true,
                                    ),
                                    style: tokens.typo.heading,
                                    onTap: () => context.push('/player/lyrics'),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          SizedBox(height: tokens.space.lg),
                          Padding(
                            // 操作按钮与底部播控区共用右边距。
                            padding: EdgeInsets.only(
                              left: tokens.space.xl,
                              right: tokens.space.lg,
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        title,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: tokens.typo.display.copyWith(
                                          fontSize: 23,
                                          fontWeight: FontWeight.w700,
                                          letterSpacing: -0.3,
                                          height: 1.2,
                                          color: _playerTextColor(
                                            darkBackdrop,
                                            isPrimary: true,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(height: 6),
                                      GestureDetector(
                                        onTap: () => _goArtist(context, track),
                                        child: Text(
                                          artist,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: tokens.typo.body.copyWith(
                                            fontSize: 14,
                                            fontWeight: FontWeight.w400,
                                            height: 1.3,
                                            color: _playerTextColor(
                                              darkBackdrop,
                                              isPrimary: false,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                SizedBox(width: tokens.space.md),
                                _buildTrackActionButtons(
                                  context,
                                  tokens: tokens,
                                  darkBackdrop: darkBackdrop,
                                  favorite: favorite,
                                  favoriteKey:
                                      catalogTrack?.key.toString() ?? track.id,
                                ),
                              ],
                            ),
                          ),
                        ] else ...[
                          // 封面区用 Expanded 吸收剩余空间并垂直居中,
                          // 避免进度条上方留出大段空白;唱片尺寸随可用空间收紧。
                          Expanded(
                            child: LayoutBuilder(
                              builder: (context, cons) {
                                final coverWidth = math.max(
                                  0.0,
                                  cons.maxWidth - contentRightPadding,
                                );
                                final vinylSize = math.min(
                                  playerTokens.vinylSize,
                                  math.min(
                                    cons.maxHeight * 0.92,
                                    coverWidth * 0.85,
                                  ),
                                );
                                final coverStage = AnimatedSwitcher(
                                  duration: const Duration(milliseconds: 220),
                                  switchInCurve: Curves.easeOutCubic,
                                  switchOutCurve: Curves.easeInCubic,
                                  transitionBuilder: (child, animation) {
                                    final scale = Tween<double>(
                                      begin: 0.97,
                                      end: 1.0,
                                    ).animate(animation);
                                    return FadeTransition(
                                      opacity: animation,
                                      child: ScaleTransition(
                                        scale: scale,
                                        child: child,
                                      ),
                                    );
                                  },
                                  child: KeyedSubtree(
                                    key: ValueKey(_showLyric),
                                    child: _showLyric
                                        ? _LyricView(
                                            track: track,
                                            lyrics: state.lyrics,
                                            lyricsLoading: state.lyricsLoading,
                                            lyricsError: state.lyricsError,
                                            onRetry: () => ref
                                                .read(playerProvider.notifier)
                                                .retryLyrics(),
                                            progress: cur,
                                            fontSize:
                                                lyricFontSizes[_lyricFontIndex],
                                            style: scene.lyrics,
                                            darkBackdrop: darkBackdrop,
                                            offset: Duration(
                                              milliseconds:
                                                  (_lyricOffsetSeconds * 1000)
                                                      .round(),
                                            ),
                                            calibrating: _calibrating,
                                            onToggleCalibrate: () => setState(
                                              () =>
                                                  _calibrating = !_calibrating,
                                            ),
                                            onOffsetChanged: (seconds) =>
                                                setState(
                                                  () => _lyricOffsetSeconds =
                                                      seconds,
                                                ),
                                            onTapCover: () => setState(
                                              () => _showLyric = false,
                                            ),
                                            onFontSize: () => setState(
                                              () => _lyricFontIndex =
                                                  (_lyricFontIndex + 1) %
                                                  lyricFontSizes.length,
                                            ),
                                            onSeek: (f) => ref
                                                .read(playerProvider.notifier)
                                                .seekTo(f),
                                          )
                                        : NoraHero(
                                            tag: 'nora-active-player-artwork',
                                            // 唱片和唱臂随整页移动，保持原有比例。
                                            enabled: !useVinyl,
                                            borderRadius: BorderRadius.circular(
                                              playerTokens.coverRadius,
                                            ),
                                            child: useVinyl
                                                ? Transform.translate(
                                                    offset: Offset(
                                                      playerTokens.tonearmEnabled
                                                          ? -vinylSize * 0.018
                                                          : 0.0,
                                                      0.0,
                                                    ),
                                                    child: VinylRecord(
                                                      size: vinylSize,
                                                      playing: playing,
                                                      rotationDuration:
                                                          playerTokens
                                                              .vinylRotationDuration,
                                                      tonearmEnabled:
                                                          playerTokens
                                                              .tonearmEnabled,
                                                      tonearmRotationAngle:
                                                          playerTokens
                                                              .tonearmRotationAngle,
                                                      progress: dur > 0
                                                          ? (cur / dur).clamp(
                                                              0.0,
                                                              1.0,
                                                            )
                                                          : 0.0,
                                                      haloColors:
                                                          vibrantPalette,
                                                      trackKey:
                                                          catalogTrack?.key
                                                              .toString() ??
                                                          track.id,
                                                      onTap: () => context.push(
                                                        '/player/lyrics',
                                                      ),
                                                      onNext: () => ref
                                                          .read(
                                                            playerProvider
                                                                .notifier,
                                                          )
                                                          .next(),
                                                      onPrevious: () => ref
                                                          .read(
                                                            playerProvider
                                                                .notifier,
                                                          )
                                                          .prev(),
                                                      child: ClipOval(
                                                        child: PlayerCoverStage(
                                                          tokens: playerTokens,
                                                          colors:
                                                              vibrantPalette,
                                                          playing: playing,
                                                          animate: animate,
                                                          title: track.title,
                                                          placeholderColors:
                                                              track
                                                                  .coverGradient,
                                                          image: cover,
                                                          fallbackImage:
                                                              originalCover,
                                                          embeddedInVinyl: true,
                                                        ),
                                                      ),
                                                    ),
                                                  )
                                                : PlayerCoverStage(
                                                    tokens: playerTokens,
                                                    colors: vibrantPalette,
                                                    playing: playing,
                                                    animate: animate,
                                                    title: track.title,
                                                    placeholderColors:
                                                        track.coverGradient,
                                                    image: cover,
                                                    fallbackImage:
                                                        originalCover,
                                                    onTap: () => context.push(
                                                      '/player/lyrics',
                                                    ),
                                                  ),
                                          ),
                                  ),
                                );
                                return Padding(
                                  padding: EdgeInsets.only(
                                    right: contentRightPadding,
                                  ),
                                  child: coverStage,
                                );
                              },
                            ),
                          ),
                          SizedBox(height: tokens.space.lg),
                          // 黑胶布局的操作按钮与底部播控区共用右边距；
                          // 歌名上方实时展示当前歌词(无歌词时占位避免跳动),
                          // 收藏(描边圆形)与更多按钮与歌名首行起平。
                          Padding(
                            padding: EdgeInsets.symmetric(
                              horizontal: tokens.space.lg,
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Container(
                                  height: 22,
                                  padding: EdgeInsets.only(
                                    right: contentRightPadding,
                                  ),
                                  child: Align(
                                    alignment: Alignment.centerLeft,
                                    child: _ImmersiveLyricLine(
                                      text: _activeLyricText(
                                        state.lyrics?.lines ??
                                            const <LyricLine>[],
                                        Duration(seconds: cur),
                                      ),
                                      color: _playerTextColor(
                                        darkBackdrop,
                                        isPrimary: false,
                                      ),
                                      style: tokens.typo.body.copyWith(
                                        fontSize: 14,
                                      ),
                                      onTap: () =>
                                          context.push('/player/lyrics'),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(
                                      child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          // 歌曲名
                                          Text(
                                            title,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: tokens.typo.display.copyWith(
                                              fontSize: 23,
                                              fontWeight: FontWeight.w700,
                                              letterSpacing: -0.3,
                                              height: 1.2,
                                              color: _playerTextColor(
                                                darkBackdrop,
                                                isPrimary: true,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(height: 6),
                                          // 歌手名（移除来源标签）
                                          GestureDetector(
                                            onTap: () =>
                                                _goArtist(context, track),
                                            child: Text(
                                              artist,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: tokens.typo.body.copyWith(
                                                fontSize: 14,
                                                fontWeight: FontWeight.w400,
                                                height: 1.3,
                                                color: darkBackdrop
                                                    ? const Color(0xFFB5BAC2)
                                                    : const Color(0xFF70747A),
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    SizedBox(width: tokens.space.md),
                                    _buildTrackActionButtons(
                                      context,
                                      tokens: tokens,
                                      darkBackdrop: darkBackdrop,
                                      favorite: favorite,
                                      favoriteKey:
                                          catalogTrack?.key.toString() ??
                                          track.id,
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                        if (state.playbackError != null)
                          Padding(
                            padding: EdgeInsets.only(
                              top: tokens.space.sm,
                              right: contentRightPadding,
                            ),
                            child: Text(
                              state.playbackError!,
                              maxLines: 2,
                              textAlign: TextAlign.center,
                              style: tokens.typo.caption.copyWith(
                                color: tokens.colors.warning,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                // 播控区:进度条 + 传输按钮(模式/上一首/播放/下一首/队列)。
                PlayerControlsSection(
                  progress: PlayerProgressBar(
                    key: ValueKey(track.id),
                    current: cur,
                    duration: dur,
                    enabled: dur > 0,
                    darkBackdrop: darkBackdrop,
                    onSeek: (f) => ref.read(playerProvider.notifier).seekTo(f),
                  ),
                  controls: PlayerTransportControls(
                    mode: state.mode,
                    isPlaying: playing,
                    isLoading: state.isLoading,
                    darkBackdrop: darkBackdrop,
                    primaryColor: _primaryControlColor(darkBackdrop),
                    secondaryColor: _secondaryControlColor(darkBackdrop),
                    onCycleMode: () {
                      ref.read(playerProvider.notifier).cycleMode();
                      final mode = ref.read(playerProvider).mode;
                      _showModeNotice(mode);
                    },
                    onPrevious: () => ref.read(playerProvider.notifier).prev(),
                    onTogglePlay: () =>
                        ref.read(playerProvider.notifier).togglePlay(),
                    onNext: () => ref.read(playerProvider.notifier).next(),
                    onShowQueue: () => showQueueSheet(context),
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
    return GestureDetector(
      onVerticalDragUpdate: _showLyric ? null : _onVerticalDragUpdate,
      onVerticalDragEnd: _showLyric ? null : _onVerticalDragEnd,
      onVerticalDragCancel: _showLyric ? null : _restoreDismissOffset,
      child: page,
    );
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

  /// 按 [_rateOptions] 循环切换到下一档播放倍速并写入播放选项控制器。
  void _cycleRate() {
    final currentRate = ref.read(playerProvider).rate;
    final i = _rateOptions.indexOf(currentRate);
    final next = _rateOptions[(i + 1) % _rateOptions.length];
    ref.read(playbackOptionsProvider.notifier).setSpeed(next);
  }

  /// 展示播放模式浮层,1.2 秒后自动隐藏;连续切换时重置计时。
  void _showModeNotice(PlaybackMode mode) {
    _modeNoticeTimer?.cancel();
    setState(() => _modeNotice = mode);
    _modeNoticeTimer = Timer(const Duration(milliseconds: 1200), () {
      if (mounted) setState(() => _modeNotice = null);
    });
  }

  /// 跳转首个歌手艺人页;无远端歌手 ID 时不做导航。
  void _goArtist(BuildContext context, PlaybackQueueItem track) {
    final artist = track.track.artists.firstOrNull;
    final source = artist?.sourceCode ?? track.track.key.sourceCode;
    final remoteId = artist?.remoteId;
    if (remoteId == null || remoteId.isEmpty) return;
    context.push('/artist/${Uri.encodeComponent('$source:$remoteId')}');
  }

  /// 构建对称的液态玻璃收藏与更多操作按钮。
  Widget _buildTrackActionButtons(
    BuildContext context, {
    required NoraThemeTokens tokens,
    required bool darkBackdrop,
    required bool favorite,
    required String favoriteKey,
  }) {
    final tint = darkBackdrop
        ? Colors.black.withValues(alpha: 0.26)
        : Colors.white.withValues(alpha: 0.52);
    final iconColor = _primaryControlColor(darkBackdrop);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        NoraGlassIconButton(
          icon: favorite ? Icons.favorite_rounded : Icons.favorite_border_rounded,
          size: 42,
          minTapSize: 46,
          iconSize: 21,
          excludeFromBatch: true,
          semanticLabel: favorite ? '取消收藏' : '收藏歌曲',
          color: favorite ? tokens.colors.favorite : iconColor,
          tint: tint,
          onTap: () => ref.read(playerProvider.notifier).toggleFav(favoriteKey),
        ),
        SizedBox(width: tokens.space.sm),
        NoraGlassIconButton(
          icon: Icons.more_horiz_rounded,
          size: 42,
          minTapSize: 46,
          iconSize: 21,
          excludeFromBatch: true,
          tooltip: '更多选项',
          semanticLabel: '更多选项',
          color: iconColor,
          tint: tint,
          onTap: () => showPlayerMoreSheet(context),
        ),
      ],
    );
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

/// 顶栏的圆形图标按钮(收起/返回等)。
class _TopButton extends StatelessWidget {
  /// 创建顶栏按钮。
  const _TopButton({
    required this.icon,
    required this.onTap,
    this.darkBackdrop = false,
  });

  /// 按钮图标。
  final IconData icon;
  /// 点击回调。
  final VoidCallback onTap;

  /// 背景是否偏暗(由 scene.foreground 或主题亮度决定),决定按钮配色。
  final bool darkBackdrop;

  /// 构建液态玻璃圆形顶栏按钮;深浅底分别切换半透明黑/白底与图标颜色。
  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final isDark = darkBackdrop;
    final size = tokens.space.huge + tokens.space.xs + 2;
    return NoraGlassIconButton(
      icon: icon,
      size: size,
      minTapSize: size,
      iconSize: tokens.space.xl,
      excludeFromBatch: true,
      tint: isDark
          ? Colors.black.withValues(alpha: 0.28)
          : Colors.white.withValues(alpha: 0.58),
      color: isDark ? const Color(0xFFF7F6F3) : const Color(0xFF333333),
      onTap: onTap,
    );
  }
}

/// 根据背景明暗返回播放页文字颜色。[darkBackdrop] 由 scene.foreground 或
/// 主题亮度决定:背景遮罩偏暗时用浅色文字,保证任何封面下都清晰可读。
Color _playerTextColor(bool darkBackdrop, {required bool isPrimary}) {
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

/// 背景上方的遮罩渐变,保证前景文字可读。
///
/// 内置主题的基础色是不透明的:线性遮罩中混入封面取色([palette] 主色/辅色),
/// 顶部着色更浓、底部回归基础色,背景随封面呈现明显的色彩渐变,同时保持
/// 文字与控制区可读。主题包若已把基础色写成半透明(如 0x5C140D08),说明
/// 它选择让模糊封面直接透出,此时尊重其设置,沿用原来的明暗遮罩。
Gradient _overlayColors(
  BuildContext context,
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
  return LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [
      Color.lerp(
        Color.lerp(base, primary, 0.42)!,
        Colors.white,
        o * 0.20,
      )!.withValues(alpha: 0.58),
      Color.lerp(
        Color.lerp(base, secondary!, 0.24)!,
        Colors.white,
        o * 0.35,
      )!.withValues(alpha: 0.74),
    ],
  );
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

/// 沉浸布局里浮动的当前歌词行,点击进全屏歌词页。
class _ImmersiveLyricLine extends StatelessWidget {
  /// 创建浮动当前歌词行。
  const _ImmersiveLyricLine({
    required this.text,
    required this.color,
    required this.style,
    required this.onTap,
  });

  /// 当前歌词文本;为 null 时折叠为不可见。
  final String? text;
  final Color color;
  final TextStyle style;
  /// 点击回调(进入全屏歌词页)。
  final VoidCallback onTap;

  /// 歌词切换时通过 AnimatedSwitcher 对新旧行做交叉淡入淡出。
  @override
  Widget build(BuildContext context) {
    final value = text;
    if (value == null) return const SizedBox.shrink();
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 220),
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeInCubic,
        layoutBuilder: (currentChild, previousChildren) => Stack(
          alignment: Alignment.centerLeft,
          children: [...previousChildren, ?currentChild],
        ),
        child: Text(
          value,
          key: ValueKey(value),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: style.copyWith(color: color, fontWeight: FontWeight.w600),
        ),
      ),
    );
  }
}

/// 歌词视图:居中滚动高亮歌词并带上下边缘渐隐,提供字号切换与时间校正工具。
class _LyricView extends StatelessWidget {
  /// 创建歌词视图。
  const _LyricView({
    required this.track,
    required this.progress,
    required this.fontSize,
    required this.style,
    required this.darkBackdrop,
    required this.offset,
    required this.calibrating,
    required this.onTapCover,
    required this.onFontSize,
    required this.onToggleCalibrate,
    required this.onOffsetChanged,
    required this.onRetry,
    required this.onSeek,
    this.lyrics,
    this.lyricsLoading = false,
    this.lyricsError,
  });

  /// 当前队列项(点歌词 seek 时按全曲时长换算比例)。
  final PlaybackQueueItem track;
  /// 当前播放进度(秒)。
  final int progress;
  /// 当前歌词字号。
  final double fontSize;
  final PlayerLyricsSpec style;
  final bool darkBackdrop;
  /// 歌词全局校正偏移(由校准工具条调整)。
  final Duration offset;
  /// 是否处于校正模式(显示偏移微调工具条)。
  final bool calibrating;
  final VoidCallback onTapCover;
  final VoidCallback onFontSize;
  final VoidCallback onToggleCalibrate;
  final ValueChanged<double> onOffsetChanged;
  final VoidCallback onRetry;
  final ValueChanged<double> onSeek;
  final LyricsDocument? lyrics;
  final bool lyricsLoading;
  final String? lyricsError;

  /// 构建歌词主区(加载/错误/空态按状态切换)与底部字号、校正工具条。
  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final lines = lyrics?.lines ?? const <LyricLine>[];
    final translations = lyrics?.translatedLines ?? const <LyricLine>[];
    return Column(
      children: [
        // 歌词滚动区:由 CenteredLyrics 内部单层 ShaderMask 负责上下边缘渐隐。
        Expanded(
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
                  translations: translations,
                  style: style,
                  darkBackdrop: darkBackdrop,
                  position: Duration(seconds: progress),
                  fontSize: fontSize,
                  offset: offset,
                  onTap: onTapCover,
                  onSwipeBack: onTapCover,
                  onSeek: (duration) {
                    final durationSeconds = track.duration.inSeconds;
                    if (durationSeconds > 0) {
                      final fraction = duration.inSeconds / durationSeconds;
                      onSeek(fraction);
                    }
                  },
                ),
        ),
        // 校正工具条:±0.5s 微调偏移、查看当前偏移并支持重置。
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
                SizedBox(width: tokens.space.sm),
                Text(
                  _offsetLabel(offset),
                  style: tokens.typo.label.copyWith(
                    color: _playerTextColor(darkBackdrop, isPrimary: true),
                  ),
                ),
                SizedBox(width: tokens.space.sm),
                _LyrTool(
                  label: '+0.5s',
                  onTap: () => onOffsetChanged(
                    _round1(offset.inMilliseconds / 1000 + 0.5),
                  ),
                ),
                SizedBox(width: tokens.space.sm),
                _LyrTool(label: '重置', onTap: () => onOffsetChanged(0)),
              ],
            ),
          ),
        // 底部工具行:循环切换字号、开关校正模式。
        Padding(
          padding: EdgeInsets.only(top: tokens.space.sm + 2, bottom: 2),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _LyrTool(label: '字号', onTap: onFontSize),
              SizedBox(width: tokens.space.sm),
              _LyrTool(label: '校正', onTap: onToggleCalibrate),
            ],
          ),
        ),
      ],
    );
  }

  /// 保留一位小数,避免浮点误差在校正中累积。
  static double _round1(double value) => (value * 10).round() / 10;

  /// 将校正偏移格式化为「歌词 +0.5s」形式的提示文本。
  static String _offsetLabel(Duration offset) {
    final seconds = offset.inMilliseconds / 1000;
    final sign = seconds > 0 ? '+' : (seconds < 0 ? '-' : '');
    return '歌词 $sign${_round1(seconds.abs()).toStringAsFixed(1)}s';
  }
}

/// 歌词工具条中的液态玻璃胶囊小按钮(字号/校正/±0.5s/重置)。
class _LyrTool extends StatelessWidget {
  /// 创建歌词工具条胶囊按钮。
  const _LyrTool({required this.label, required this.onTap});

  /// 按钮文案。
  final String label;
  /// 点击回调。
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return NoraGlassPillButton(
      label: label,
      lite: true,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      onTap: onTap,
    );
  }
}

typedef _PlayerMoreAction = FutureOr<void> Function(BuildContext);

AnimationStyle _playerMoreSheetMotion(BuildContext context) =>
    MediaQuery.disableAnimationsOf(context)
    ? AnimationStyle.noAnimation
    : const AnimationStyle(
        duration: MotionDurations.playerEnter,
        reverseDuration: MotionDurations.micro,
        curve: MotionCurves.routeTransition,
        reverseCurve: MotionCurves.routeTransition,
      );

/// 打开播放选项，菜单退场后在仍处于前台的播放器上执行所选操作。
Future<void> showPlayerMoreSheet(BuildContext context) async {
  final playerRoute = ModalRoute.of(context);
  if (playerRoute?.isCurrent == false) return;

  final action = await showNoraSheet<_PlayerMoreAction>(
    context,
    fullBleed: true,
    animationStyle: _playerMoreSheetMotion(context),
    waitForExit: true,
    child: const _PlayerMoreSheet(),
  );
  if (action == null || !context.mounted || playerRoute?.isCurrent == false) {
    return;
  }
  await action(context);
}

/// 「更多」播放选项弹层:睡眠定时、倍速播放与各项歌曲操作。
class _PlayerMoreSheet extends ConsumerWidget {
  /// 创建播放选项弹层。
  const _PlayerMoreSheet();

  /// 构建睡眠定时与倍速选项区,以及评论/音效/投屏/歌单/下载等操作列表。
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = NoraTokens.of(context);
    final player = ref.watch(playerProvider);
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
    return Column(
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
                  style: tokens.typo.caption.copyWith(
                    color: tokens.colors.textSecondary,
                  ),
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
              Text(
                options.error!,
                style: TextStyle(color: tokens.colors.danger),
              ),
              if (options.error!.startsWith('定时'))
                TextButton(
                  onPressed: controller.retryPause,
                  child: const Text('重试暂停'),
                ),
            ],
            SizedBox(height: tokens.space.lg + tokens.space.xs),
            ListTile(
              leading: const Icon(Icons.chat_bubble_outline_rounded),
              title: const Text('评论'),
              enabled: sheetTrack != null,
              onTap: sheetTrack == null
                  ? null
                  : () => _select(
                      context,
                      (playerContext) => showCommentsSheet(
                        playerContext,
                        sheetTrack,
                        animationStyle: _playerMoreSheetMotion(playerContext),
                      ),
                    ),
            ),
            Divider(
              height: 1,
              indent: 52,
              endIndent: 16,
              color: tokens.colors.hairline,
            ),
            ListTile(
              leading: const Icon(Icons.equalizer_rounded),
              title: const Text('音效'),
              onTap: () => _select(
                context,
                (playerContext) => playerContext.push<void>('/player/effects'),
              ),
            ),
            Divider(
              height: 1,
              indent: 52,
              endIndent: 16,
              color: tokens.colors.hairline,
            ),
            ListTile(
              leading: const Icon(Icons.time_to_leave),
              title: const Text('驾驶模式'),
              onTap: () => _select(
                context,
                (playerContext) => playerContext.push<void>('/drive-mode'),
              ),
            ),
            Divider(
              height: 1,
              indent: 52,
              endIndent: 16,
              color: tokens.colors.hairline,
            ),
            ListTile(
              leading: const Icon(Icons.cast),
              title: const Text('投屏播放'),
              enabled: player.catalogTrack != null,
              onTap: () => _select(
                context,
                (playerContext) => showNoraSheet<void>(
                  playerContext,
                  fullBleed: true,
                  animationStyle: _playerMoreSheetMotion(playerContext),
                  child: const PlayerCastSheet(),
                ),
              ),
            ),
            Divider(
              height: 1,
              indent: 52,
              endIndent: 16,
              color: tokens.colors.hairline,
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
                      animationStyle: MediaQuery.disableAnimationsOf(context)
                          ? AnimationStyle.noAnimation
                          : const AnimationStyle(
                              duration: MotionDurations.contentFade,
                              curve: MotionCurves.routeTransition,
                              reverseCurve: MotionCurves.routeTransition,
                            ),
                    ),
            ),
            Divider(
              height: 1,
              indent: 52,
              endIndent: 16,
              color: tokens.colors.hairline,
            ),
            ListTile(
              leading: const Icon(Icons.download_outlined),
              title: const Text('下载'),
              enabled: player.catalogTrack != null,
              onTap: player.catalogTrack == null
                  ? null
                  : () => _select(
                      context,
                      (playerContext) => _chooseDownloadQuality(
                        playerContext,
                        player.catalogTrack!,
                      ),
                    ),
            ),
            Divider(
              height: 1,
              indent: 52,
              endIndent: 16,
              color: tokens.colors.hairline,
            ),
            ListTile(
              leading: const Icon(Icons.info_outline),
              title: const Text('歌曲信息'),
              onTap: () {
                final track = player.currentTrack;
                _select(
                  context,
                  track == null
                      ? null
                      : (playerContext) => playerContext.push<void>(
                          '/song/${Uri.encodeComponent(track.id)}/info',
                        ),
                );
              },
            ),
          ],
        );
  }

  static void _select(BuildContext context, _PlayerMoreAction? action) {
    if (ModalRoute.isCurrentOf(context) == true) {
      Navigator.pop<_PlayerMoreAction>(context, action);
    }
  }

  /// 选择下载音质后创建下载任务并 toast 提示,成功后关闭弹层。
  static Future<void> _chooseDownloadQuality(
    BuildContext context,
    Track track,
  ) async {
    final rootContext = Navigator.of(context, rootNavigator: true).context;
    final library = ProviderScope.containerOf(context, listen: false)
        .read(libraryProvider.notifier);
    final messenger = ScaffoldMessenger.maybeOf(rootContext);
    final choice = await chooseDownloadQuality(
      rootContext,
      [track],
      fullBleed: true,
      animationStyle: _playerMoreSheetMotion(context),
    );
    if (!rootContext.mounted || choice == null) return;
    final created = library.createDownloadTask(track, quality: choice.quality);
    messenger?.showSnackBar(
      SnackBar(content: Text(created ? '已加入下载任务' : '这首歌已在下载任务中')),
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
      padding: EdgeInsets.symmetric(
        horizontal: tokens.space.md + 2,
        vertical: tokens.space.sm,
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
  /// 校验错误提示;为 null 表示无错误。
  String? _error;
  /// 对话框销毁时释放输入控制器。
  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  /// 构建输入框与操作按钮;确定时校验 1–1440 整数,通过后带结果 pop。
  @override
  Widget build(BuildContext context) => NoraGlassDialog(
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
