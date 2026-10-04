import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:noramusic/designsystem/nora_sheet.dart';
import 'package:noramusic/designsystem/animations/pressable_widget.dart';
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
import 'package:noramusic/features/settings/application/audio_effects_controller.dart';
import 'package:noramusic/routing/route_pages.dart';
import 'package:noramusic/theme/tokens/component_tokens.dart';
import 'package:noramusic/features/settings/application/appearance_controller.dart';
import 'package:noramusic/theme/theme_controller.dart';
import 'package:noramusic/features/player/presentation/vinyl_record.dart';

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

class _PlayerPageState extends ConsumerState<PlayerPage> {
  bool _showLyric = false;
  int _lyricFontIndex = 1;
  bool _calibrating = false;
  double _lyricOffsetSeconds = 0;
  Timer? _modeNoticeTimer;
  PlaybackMode? _modeNotice;

  @override
  void dispose() {
    _modeNoticeTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(playerProvider);

    // 从有效主题 provider 获取主题与用户播放器覆盖设置。
    final activeTheme = ref.watch(appearanceEffectiveThemeProvider);
    final themeScene = ref.watch(activeThemeProvider).tokens.player.scene;
    final tokens = activeTheme.tokens;
    final playerTokens = tokens.player;
    final animate = !MediaQuery.disableAnimationsOf(context);

    final track =
        state.currentTrack ??
        (state.catalogTrack == null
            ? null
            : PlaybackQueueItem(
                track: state.catalogTrack!,
                catalogTrack: state.catalogTrack,
              ));
    if (track == null) return _emptyPlayer(context, tokens);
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
    final personalizedBackground = appearancePersonalizedBackground(tokens);
    final backgroundSpec = playerTokens.scene.preset == PlayerPreset.coverOnly &&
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
    // 前景(文字/图标)明暗:scene.foreground 可覆盖主题亮度,
    // 用于浅色主题下深色遮罩 + 白字的沉浸播放页。
    final darkBackdrop = switch (scene.foreground) {
      PlayerForeground.light => true,
      PlayerForeground.dark => false,
      PlayerForeground.auto => Theme.of(context).brightness == Brightness.dark,
    };
    final favorite = state.favorites.contains(
      catalogTrack?.key.toString() ?? track.id,
    );

    return Scaffold(
      body: Stack(
        children: [
          Positioned.fill(
            child: PlayerBackdrop(
              spec: backgroundSpec,
              colors: palette,
              overlay: _overlayColors(context, playerTokens, palette),
              blur: playerTokens.backgroundBlurIntensity,
              imageOpacity: tokens.backgroundImageOpacity,
              image: cover,
              fallbackImage: originalCover,
              animate: playing && animate,
            ),
          ),
          SafeArea(
            child: Column(
              children: [
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      playerTokens.topBarPaddingH,
                      playerTokens.topBarPaddingTop,
                      playerTokens.topBarPaddingH,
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
                          SizedBox(
                            height: playerTokens.topBarHeight,
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                _TopButton(
                                  icon: Icons.expand_more,
                                  darkBackdrop: darkBackdrop,
                                  onTap: () => routeBack(context, '/discover'),
                                ),
                                GestureDetector(
                                  onTap: _cycleRate,
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Row(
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
                                            Container(
                                              padding: EdgeInsets.symmetric(
                                                horizontal: tokens.space.sm,
                                                vertical: tokens.space.xs / 2,
                                              ),
                                              decoration: BoxDecoration(
                                                color: tokens.colors.warning
                                                    .withValues(alpha: 0.12),
                                                borderRadius:
                                                    BorderRadius.circular(
                                                      tokens.shape.pill,
                                                    ),
                                                border: Border.all(
                                                  color: tokens.colors.warning
                                                      .withValues(alpha: 0.3),
                                                ),
                                              ),
                                              child: Text(
                                                '${rate}x',
                                                style: tokens.typo.label
                                                    .copyWith(
                                                      fontWeight:
                                                          FontWeight.w600,
                                                      color:
                                                          tokens.colors.warning,
                                                    ),
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                      // 标题下划线装饰
                                      if (playerTokens
                                          .titleUnderlineEnabled) ...[
                                        SizedBox(height: tokens.space.xs),
                                        Container(
                                          width:
                                              playerTokens.titleUnderlineWidth *
                                              0.82,
                                          height:
                                              playerTokens
                                                  .titleUnderlineHeight *
                                              0.9,
                                          decoration: BoxDecoration(
                                            color:
                                                playerTokens
                                                        .titleUnderlineColor !=
                                                    null
                                                ? Color(
                                                    playerTokens
                                                        .titleUnderlineColor!,
                                                  )
                                                : tokens.colors.accent,
                                            borderRadius: BorderRadius.circular(
                                              playerTokens
                                                      .titleUnderlineHeight /
                                                  2,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                                // 「更多」已移到歌名行(与收藏并排),
                                // 此处按 _TopButton 尺寸占位,保持标题居中。
                                SizedBox(
                                  width:
                                      tokens.space.huge + tokens.space.xs + 2,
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
                                padding: EdgeInsets.symmetric(
                                  horizontal: tokens.space.xl,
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
                            padding: EdgeInsets.symmetric(
                              horizontal: tokens.space.xl,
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
                                // 收藏与更多整体右移 8px,图标贴近右缘
                                Transform.translate(
                                  offset: const Offset(8, 0),
                                  child: Row(
                                    children: [
                                      PressableWidget(
                                        onTap: () => ref
                                            .read(playerProvider.notifier)
                                            .toggleFav(
                                              catalogTrack?.key.toString() ??
                                                  track.id,
                                            ),
                                        child: SizedBox(
                                          width: 48,
                                          height: 48,
                                          child: Center(
                                            child: Icon(
                                              favorite
                                                  ? Icons.favorite
                                                  : Icons.favorite_border,
                                              size: 26,
                                              color: favorite
                                                  ? tokens.colors.favorite
                                                  : _primaryControlColor(
                                                      darkBackdrop,
                                                    ),
                                            ),
                                          ),
                                        ),
                                      ),
                                      PressableWidget(
                                        onTap: () => _showMoreSheet(context),
                                        child: SizedBox(
                                          width: 48,
                                          height: 48,
                                          child: Center(
                                            child: Icon(
                                              Icons.more_vert,
                                              size: 26,
                                              color: _primaryControlColor(
                                                darkBackdrop,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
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
                                final vinylSize = math.min(
                                  playerTokens.vinylSize,
                                  math.min(
                                    cons.maxHeight * 0.92,
                                    cons.maxWidth * 0.78,
                                  ),
                                );
                                return AnimatedSwitcher(
                                  duration: const Duration(milliseconds: 280),
                                  switchInCurve: Curves.easeOutCubic,
                                  switchOutCurve: Curves.easeInCubic,
                                  transitionBuilder: (child, animation) {
                                    final slide = Tween<Offset>(
                                      begin: const Offset(0.08, 0),
                                      end: Offset.zero,
                                    ).animate(animation);
                                    return FadeTransition(
                                      opacity: animation,
                                      child: SlideTransition(
                                        position: slide,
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
                                        : playerTokens.vinylEnabled
                                        ? GestureDetector(
                                            // 黑胶整个圆盘(含封面)点击都进歌词页
                                            onTap: () =>
                                                context.push('/player/lyrics'),
                                            child: VinylRecord(
                                              size: vinylSize,
                                              playing: playing,
                                              rotationDuration: playerTokens
                                                  .vinylRotationDuration,
                                              tonearmEnabled:
                                                  playerTokens.tonearmEnabled,
                                              tonearmRotationAngle: playerTokens
                                                  .tonearmRotationAngle,
                                              progress: dur > 0
                                                  ? (cur / dur).clamp(0.0, 1.0)
                                                  : 0.0,
                                              child: ClipOval(
                                                child: PlayerCoverStage(
                                                  tokens: playerTokens,
                                                  colors: palette,
                                                  playing: playing,
                                                  animate: animate,
                                                  title: track.title,
                                                  placeholderColors:
                                                      track.coverGradient,
                                                  image: cover,
                                                  fallbackImage: originalCover,
                                                  onTap: () => context.push(
                                                    '/player/lyrics',
                                                  ),
                                                ),
                                              ),
                                            ),
                                          )
                                        : PlayerCoverStage(
                                            tokens: playerTokens,
                                            colors: palette,
                                            playing: playing,
                                            animate: animate,
                                            title: track.title,
                                            placeholderColors:
                                                track.coverGradient,
                                            image: cover,
                                            fallbackImage: originalCover,
                                            onTap: () =>
                                                context.push('/player/lyrics'),
                                          ),
                                  ),
                                );
                              },
                            ),
                          ),
                          SizedBox(height: tokens.space.lg),
                          // 标题区左对齐,与进度条同一左右边距;
                          // 歌名上方实时展示当前歌词(无歌词时占位避免跳动),
                          // 收藏(描边圆形)与更多按钮与歌名首行起平。
                          Padding(
                            padding: EdgeInsets.symmetric(
                              horizontal: tokens.space.lg,
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                SizedBox(
                                  height: 22,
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
                                    // 按钮中心与歌名首行文字中心对齐
                                    Transform.translate(
                                      offset: const Offset(8, -4),
                                      child: PressableWidget(
                                        onTap: () => ref
                                            .read(playerProvider.notifier)
                                            .toggleFav(
                                              catalogTrack?.key.toString() ??
                                                  track.id,
                                            ),
                                        child: Container(
                                          width: 46,
                                          height: 46,
                                          decoration: BoxDecoration(
                                            shape: BoxShape.circle,
                                            border: Border.all(
                                              color: darkBackdrop
                                                  ? Colors.white.withValues(
                                                      alpha: 0.22,
                                                    )
                                                  : Colors.black.withValues(
                                                      alpha: 0.12,
                                                    ),
                                            ),
                                          ),
                                          alignment: Alignment.center,
                                          child: AnimatedSwitcher(
                                            duration: const Duration(
                                              milliseconds: 200,
                                            ),
                                            transitionBuilder:
                                                (child, animation) =>
                                                    ScaleTransition(
                                                      scale: animation,
                                                      child: child,
                                                    ),
                                            child: Icon(
                                              favorite
                                                  ? Icons.favorite_rounded
                                                  : Icons
                                                        .favorite_border_rounded,
                                              key: ValueKey(favorite),
                                              size: 22,
                                              color: favorite
                                                  ? tokens.colors.favorite
                                                  : _primaryControlColor(
                                                      darkBackdrop,
                                                    ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                    // 更多操作(原顶栏 ⋮),与收藏并排
                                    Transform.translate(
                                      offset: const Offset(8, -4),
                                      child: PressableWidget(
                                        onTap: () => _showMoreSheet(context),
                                        child: SizedBox(
                                          width: 46,
                                          height: 46,
                                          child: Center(
                                            child: Icon(
                                              Icons.more_vert,
                                              size: 24,
                                              color: _primaryControlColor(
                                                darkBackdrop,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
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
                      ],
                    ),
                  ),
                ),
                PlayerControlsSection(
                  progress: IgnorePointer(
                    ignoring: dur <= 0,
                    child: _ProgressBar(
                      key: ValueKey(track.id),
                      current: cur,
                      duration: dur,
                      darkBackdrop: darkBackdrop,
                      onSeek: (f) =>
                          ref.read(playerProvider.notifier).seekTo(f),
                    ),
                  ),
                  controls: PlayerTransportControls(
                    mode: state.mode,
                    isPlaying: playing,
                    isLoading: state.isLoading,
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

  void _goArtist(BuildContext context, PlaybackQueueItem track) {
    final artist = track.track.artists.firstOrNull;
    final source = artist?.sourceCode ?? track.track.key.sourceCode;
    final remoteId = artist?.remoteId;
    if (remoteId == null || remoteId.isEmpty) return;
    context.push('/artist/${Uri.encodeComponent('$source:$remoteId')}');
  }

  void _showMoreSheet(BuildContext context) {
    showNoraSheet(context, child: const PlayerMoreSheet());
  }

  void _showAddToPlaylistSheet(BuildContext context, PlaybackQueueItem track) {
    showCatalogTrackActions(context, track.track);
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

class _TopButton extends StatelessWidget {
  const _TopButton({
    required this.icon,
    required this.onTap,
    this.darkBackdrop = false,
  });

  final IconData icon;
  final VoidCallback onTap;

  /// 背景是否偏暗(由 scene.foreground 或主题亮度决定),决定按钮配色。
  final bool darkBackdrop;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final isDark = darkBackdrop;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: tokens.space.huge + tokens.space.xs + 2,
        height: tokens.space.huge + tokens.space.xs + 2,
        decoration: BoxDecoration(
          color: isDark
              ? Colors.black.withValues(alpha: 0.25)
              : Colors.white.withValues(alpha: 0.55),
          shape: BoxShape.circle,
          border: Border.all(
            color: isDark
                ? Colors.white.withValues(alpha: 0.1)
                : Colors.black.withValues(alpha: 0.06),
          ),
        ),
        alignment: Alignment.center,
        child: Icon(
          icon,
          size: tokens.space.xl,
          color: isDark ? const Color(0xFFF7F6F3) : const Color(0xFF333333),
        ),
      ),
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
  List<Color> palette,
) {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  final o = t.backgroundOverlayOpacity;
  final primary = palette.isNotEmpty ? palette.first : null;
  final secondary = palette.length > 1 ? palette[1] : primary;
  if (isDark) {
    final base = Color(t.darkBackgroundBase);
    final alpha = base.a;
    if (alpha < 0.99 || primary == null) {
      // 主题包半透明基础色:模糊封面直接透出,维持原逻辑。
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
    // 内置深色:深色底混入封面主色,顶部色调更饱和。
    return LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [
        Color.lerp(
          Color.lerp(base, primary, 0.4)!,
          Colors.black,
          o * 0.35,
        )!.withValues(alpha: 0.88),
        Color.lerp(
          Color.lerp(base, secondary!, 0.2)!,
          Colors.black,
          o * 0.55,
        )!.withValues(alpha: 0.96),
      ],
    );
  }
  final base = Color(t.lightBackgroundBase);
  final alpha = base.a;
  if (alpha < 0.99 || primary == null) {
    // 主题包半透明基础色:模糊封面直接透出,维持原逻辑。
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
  // 内置浅色:纸感底混入封面主色(顶部浓)与辅色(底部淡),
  // 再向白柔化,得到明显但不刺眼的颜色渐变。
  return LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [
      Color.lerp(
        Color.lerp(base, primary, 0.55)!,
        Colors.white,
        o * 0.3,
      )!.withValues(alpha: 0.94),
      Color.lerp(
        Color.lerp(base, secondary!, 0.28)!,
        Colors.white,
        o * 0.45,
      )!.withValues(alpha: 0.97),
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
  const _ImmersiveLyricLine({
    required this.text,
    required this.color,
    required this.style,
    required this.onTap,
  });

  final String? text;
  final Color color;
  final TextStyle style;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final value = text;
    if (value == null) return const SizedBox.shrink();
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 280),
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

class _LyricView extends StatelessWidget {
  const _LyricView({
    required this.track,
    required this.progress,
    required this.fontSize,
    required this.style,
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

  final PlaybackQueueItem track;
  final int progress;
  final double fontSize;
  final PlayerLyricsSpec style;
  final Duration offset;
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

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final lines = lyrics?.lines ?? const <LyricLine>[];
    final translations = lyrics?.translatedLines ?? const <LyricLine>[];
    final fade = style.fadeEdge;
    return Column(
      children: [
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
                  style: tokens.typo.label.copyWith(
                    color: tokens.colors.textPrimary,
                  ),
                ),
                _LyrTool(
                  label: '+0.5s',
                  onTap: () => onOffsetChanged(
                    _round1(offset.inMilliseconds / 1000 + 0.5),
                  ),
                ),
                _LyrTool(label: '重置', onTap: () => onOffsetChanged(0)),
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
    this.darkBackdrop = false,
  });

  final int current;
  final int duration;
  final ValueChanged<double> onSeek;

  /// 背景是否偏暗,决定轨道与时间文字的配色。
  final bool darkBackdrop;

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
    final currentProgress =
        _dragProgress ??
        (widget.duration == 0
            ? 0.0
            : (widget.current / widget.duration).clamp(0.0, 1.0));
    final displayTime = _isDragging
        ? (widget.duration * currentProgress).toInt()
        : widget.current;
    final timeColor = widget.darkBackdrop
        ? const Color(0xFFD4D6DB)
        : tokens.colors.textSecondary;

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
                    padding: EdgeInsets.symmetric(
                      horizontal: tokens.space.md,
                      vertical: tokens.space.xs + 2,
                    ),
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
                fontSize: 13,
                color: timeColor,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            SizedBox(width: tokens.space.sm),
            Expanded(
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                height: _isDragging ? 20 : 16,
                child: LayoutBuilder(
                  builder: (context, cons) {
                    return GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTapDown: (d) {
                        final progress = (d.localPosition.dx / cons.maxWidth)
                            .clamp(0.0, 1.0);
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
                        final progress = (d.localPosition.dx / cons.maxWidth)
                            .clamp(0.0, 1.0);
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
                          height: _isDragging ? 4 : 3,
                          child: Stack(
                            clipBehavior: Clip.none,
                            children: [
                              Container(
                                decoration: BoxDecoration(
                                  color: widget.darkBackdrop
                                      ? tokens.colors.surfaceVariant.withValues(
                                          alpha: 0.4,
                                        )
                                      : tokens.colors.hairlineStrong.withValues(
                                          alpha: 0.15,
                                        ),
                                  borderRadius: BorderRadius.circular(2),
                                ),
                              ),
                              FractionallySizedBox(
                                widthFactor: currentProgress,
                                child: Container(
                                  decoration: BoxDecoration(
                                    color: tokens.colors.accent,
                                    borderRadius: BorderRadius.circular(2),
                                    boxShadow: [
                                      BoxShadow(
                                        color: tokens.colors.accent.withValues(
                                          alpha: 0.25,
                                        ),
                                        blurRadius: 6,
                                        spreadRadius: 0,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              Positioned(
                                left:
                                    (cons.maxWidth * currentProgress -
                                            (_isDragging ? 6 : 4))
                                        .clamp(
                                          0.0,
                                          cons.maxWidth -
                                              (_isDragging ? 12 : 8),
                                        ),
                                top: _isDragging ? -4 : -2.5,
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 150),
                                  key: const ValueKey('progress-thumb'),
                                  width: _isDragging ? 12 : 8,
                                  height: _isDragging ? 12 : 8,
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: tokens.colors.accent,
                                      width: 1.2,
                                    ),
                                    boxShadow: [
                                      BoxShadow(
                                        color: tokens.colors.accent.withValues(
                                          alpha: 0.4,
                                        ),
                                        blurRadius: _isDragging ? 8 : 4,
                                        spreadRadius: 0,
                                      ),
                                      BoxShadow(
                                        color: const Color(0x1A000000),
                                        blurRadius: 3,
                                        offset: const Offset(0, 1),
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
            SizedBox(width: tokens.space.sm),
            Text(
              widget.duration > 0 ? _fmt(widget.duration) : '--:--',
              style: tokens.typo.label.copyWith(
                fontSize: 13,
                color: timeColor,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _CompactAction extends StatelessWidget {
  const _CompactAction({
    required this.icon,
    required this.label,
    this.color,
    this.count,
    this.onTap,
    this.textColor,
  });

  final IconData icon;
  final String label;
  final Color? color;
  final String? count;
  final VoidCallback? onTap;
  final Color? textColor;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final actionColor = color ?? textColor ?? tokens.colors.textSecondary;
    final finalTextColor = textColor ?? tokens.colors.textSecondary;

    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        width: 64,
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              height: 26,
              child: Icon(icon, color: actionColor, size: 25),
            ),
            const SizedBox(height: 5),
            SizedBox(
              height: 16,
              child: Text(
                label,
                style: tokens.typo.label.copyWith(
                  fontSize: 13,
                  color: finalTextColor,
                  height: 1,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            SizedBox(
              height: 14,
              child: count != null
                  ? Padding(
                      padding: const EdgeInsets.only(top: 1),
                      child: Text(
                        count!,
                        style: tokens.typo.label.copyWith(
                          fontSize: 10,
                          color: finalTextColor.withValues(alpha: 0.48),
                          height: 1,
                        ),
                        maxLines: 1,
                      ),
                    )
                  : const SizedBox.shrink(),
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
    final sheetTrack =
        player.currentTrack ??
        (player.catalogTrack == null
            ? null
            : PlaybackQueueItem(
                track: player.catalogTrack!,
                catalogTrack: player.catalogTrack,
              ));
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          tokens.space.xs,
          tokens.space.xs,
          tokens.space.xs,
          0,
        ),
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
            Divider(color: tokens.colors.hairline),
            ListTile(
              leading: const Icon(Icons.chat_bubble_outline_rounded),
              title: const Text('评论'),
              enabled: sheetTrack != null,
              onTap: sheetTrack == null
                  ? null
                  : () => showCommentsSheet(context, sheetTrack),
            ),
            ListTile(
              leading: const Icon(Icons.equalizer_rounded),
              title: const Text('音效'),
              onTap: () {
                final router = GoRouter.of(context);
                Navigator.of(context).pop();
                router.push('/player/effects');
              },
            ),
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
                  : () => _chooseDownloadQuality(
                      context,
                      ref,
                      player.catalogTrack!,
                    ),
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
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(created ? '已加入下载任务' : '这首歌已在下载任务中')));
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
          padding: EdgeInsets.symmetric(
            horizontal: tokens.space.md + 2,
            vertical: tokens.space.sm,
          ),
          decoration: BoxDecoration(
            gradient: active
                ? LinearGradient(
                    colors: [tokens.colors.accent, tokens.colors.accent],
                  )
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
