import 'dart:math' as math;
import 'dart:ui' show ImageFilter, TileMode;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/designsystem/cover_image.dart';
import 'package:noramusic/designsystem/fallback_image.dart';
import 'package:noramusic/designsystem/glass/nora_floating_chrome.dart';
import 'package:noramusic/designsystem/nora_buttons.dart';
import 'package:noramusic/designsystem/skeleton/nora_skeleton.dart';
import 'package:noramusic/designsystem/spectrum_bars.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/features/catalog/presentation/catalog_artwork.dart';
import 'package:noramusic/features/discover/application/discover_roaming.dart';
import 'package:noramusic/features/discover/presentation/discover_feed_sections.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

double _roamingLineHeight(BuildContext context, TextStyle style) =>
    MediaQuery.textScalerOf(context).scale(style.fontSize ?? 14) *
    (style.height ?? 1.25);

/// 发现页顶部「私人漫游」三封面叠层主卡：
/// 右侧以 3 张完整 1:1 高清封面形成递进叠层（不裁切封面主体），
/// 切歌时后方封面顺滑前移放大补位，背景由当前高清封面生成柔和氛围光晕。
class DiscoverRoamingCard extends ConsumerStatefulWidget {
  const DiscoverRoamingCard({super.key, required this.source});

  final String source;

  @override
  ConsumerState<DiscoverRoamingCard> createState() =>
      _DiscoverRoamingCardState();
}

class _DiscoverRoamingCardState extends ConsumerState<DiscoverRoamingCard> {
  static const _preferredCoverSize = 96.0;
  static const _deckStepOffset = 10.0;

  bool _starting = false;
  int _playGeneration = 0;
  double _dragDelta = 0.0;

  Future<void> _playTrack(DiscoverRoamingState roaming, Track track) async {
    final player = ref.read(playerProvider);
    // 若目标曲目已在当前播放队列中，直接切换队列项，避免重复重建整条播放队列。
    for (final entry in player.catalogTracks.entries) {
      if (entry.value.key == track.key) {
        ref.read(playerProvider.notifier).playQueuedTrack(entry.key);
        return;
      }
    }

    final generation = ++_playGeneration;
    setState(() => _starting = true);
    try {
      await ref
          .read(playerProvider.notifier)
          .playCatalogQueue(roaming.tracks, startTrack: track);
    } catch (_) {
      if (mounted && generation == _playGeneration) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('漫游播放失败，请重试')));
      }
    } finally {
      if (mounted && generation == _playGeneration) {
        setState(() => _starting = false);
      }
    }
  }

  Future<void> _playOrToggle(
    DiscoverRoamingState roaming,
    Track track,
    bool isCurrentTrack,
  ) async {
    if (isCurrentTrack) {
      ref.read(playerProvider.notifier).togglePlay();
      return;
    }
    await _playTrack(roaming, track);
  }

  Future<void> _handleCardTap(
    DiscoverRoamingState roaming,
    Track track,
    bool isCurrentTrack,
  ) async {
    if (isCurrentTrack) {
      context.push('/player');
      return;
    }
    await _playTrack(roaming, track);
  }

  Future<void> _stepTrack({
    required int delta,
    required bool shouldContinuePlayback,
  }) async {
    final notifier = ref.read(discoverRoamingProvider(widget.source).notifier);
    final target = delta >= 0 ? notifier.nextTrack() : notifier.previousTrack();
    if (target == null) return;
    if (!shouldContinuePlayback) return;
    final latest = ref.read(discoverRoamingProvider(widget.source));
    await _playTrack(latest, target);
  }

  void _handleHorizontalDragEnd(
    DragEndDetails details, {
    required bool hasMultiple,
    required bool shouldContinuePlayback,
  }) {
    final dx = _dragDelta;
    _dragDelta = 0.0;
    if (!hasMultiple) return;
    final velocity = details.primaryVelocity ?? 0.0;
    final int? delta;
    if (velocity < -180 || dx < -36) {
      delta = 1;
    } else if (velocity > 180 || dx > 36) {
      delta = -1;
    } else {
      delta = null;
    }
    if (delta == null) return;
    HapticFeedback.selectionClick();
    _stepTrack(delta: delta, shouldContinuePlayback: shouldContinuePlayback);
  }

  List<Track> _visibleDeck(DiscoverRoamingState roaming) {
    final total = roaming.tracks.length;
    if (total == 0) return const [];
    final count = math.min(3, total);
    return [
      for (var i = 0; i < count; i++)
        roaming.tracks[(roaming.currentIndex + i) % total],
    ];
  }

  @override
  Widget build(BuildContext context) {
    final tokens = NoraThemeTokens.of(context);
    final home = NoraHomeTokens.of(context);
    final colors = tokens.colors;
    final space = tokens.space;
    final disableMotion = MediaQuery.disableAnimationsOf(context);
    final blurEnabled = NoraFloatingGlass.blurEnabledOf(context);

    // 底部播控条切歌或歌曲播完自动下一首时，让漫游卡的三封面叠层同步翻页。
    ref.listen<SongKey?>(
      playerProvider.select((player) => player.catalogTrack?.key),
      (previous, next) {
        if (next != null && next != previous) {
          ref
              .read(discoverRoamingProvider(widget.source).notifier)
              .syncToTrack(next);
        }
      },
    );

    // 漫游曲池初次加载完成时，若底部播控条正在播放池中曲目，立即对齐到该曲目。
    ref.listen<DiscoverRoamingState>(
      discoverRoamingProvider(widget.source),
      (previous, next) {
        if ((previous == null || previous.tracks.isEmpty) &&
            next.tracks.isNotEmpty) {
          final currentKey = ref.read(playerProvider).catalogTrack?.key;
          if (currentKey != null) {
            ref
                .read(discoverRoamingProvider(widget.source).notifier)
                .syncToTrack(currentKey);
          }
        }
      },
    );

    final roaming = ref.watch(discoverRoamingProvider(widget.source));
    final (playingKey, isPlaying) = ref.watch(
      playerProvider.select(
        (player) => (player.catalogTrack?.key, player.isPlaying),
      ),
    );

    final dark = tokens.brightness == Brightness.dark;
    final ink = colors.textOnAccent;
    final scrim = colors.scrim;
    final contentPadding = EdgeInsets.fromLTRB(space.lg, 14, 15, 14);
    final badgeStyle = tokens.typo.label.copyWith(
      fontSize: 11,
      fontWeight: FontWeight.w600,
      height: 1.2,
    );
    final titleStyle = tokens.typo.title.copyWith(
      fontSize: 17.5,
      fontWeight: FontWeight.w700,
      height: 1.24,
      letterSpacing: -0.25,
    );
    final artistStyle = tokens.typo.body.copyWith(
      fontSize: 12.5,
      fontWeight: FontWeight.w500,
      height: 1.24,
    );
    final ctaTextStyle = tokens.typo.label.copyWith(
      fontSize: 12.5,
      fontWeight: FontWeight.w700,
      height: 1.2,
    );

    final badgeHeight =
        _roamingLineHeight(context, badgeStyle).ceilToDouble() + space.xs * 2;
    final infoHeight =
        _roamingLineHeight(context, titleStyle).ceilToDouble() +
        space.xxs +
        _roamingLineHeight(context, artistStyle).ceilToDouble();
    final ctaHeight = math.max(
      34.0,
      _roamingLineHeight(context, ctaTextStyle).ceilToDouble() + space.sm + 2,
    );
    final leftMinHeight = badgeHeight + infoHeight + ctaHeight + space.sm * 2;
    final minHeight =
        contentPadding.vertical + math.max(_preferredCoverSize, leftMinHeight);

    return LayoutBuilder(
      builder: (context, constraints) {
        final height = math.max(minHeight, 142.0);
        final deck = _visibleDeck(roaming);

        if (deck.isEmpty) {
          if (roaming.loading) {
            return SizedBox(
              height: height,
              child: NoraSkeletonGroup(
                label: '加载私人漫游',
                child: NoraSkeletonBox(
                  width: constraints.maxWidth,
                  height: height,
                  borderRadius: home.cardRadius,
                ),
              ),
            );
          }
          if (roaming.errorMessage != null) {
            return SizedBox(
              height: height,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: colors.surface,
                  borderRadius: home.cardRadius,
                  border: Border.fromBorderSide(home.cardBorder),
                ),
                child: Center(
                  child: DiscoverFeedMessage(
                    message: roaming.errorMessage!,
                    onRetry: () => ref
                        .read(discoverRoamingProvider(widget.source).notifier)
                        .refresh(),
                  ),
                ),
              ),
            );
          }
          return const SizedBox.shrink();
        }

        final track = deck.first;
        final isCurrentTrack = playingKey == track.key;
        final isActivePlaying = isCurrentTrack && isPlaying;
        final deckImages = [
          for (final item in deck)
            catalogTrackCover(ref, item, preferHighResolution: true),
        ];
        final coverSize = math.min(
          _preferredCoverSize,
          math.min(
            height - contentPadding.vertical,
            constraints.maxWidth * 0.27,
          ),
        );
        final deckExtraWidth = (deck.length - 1) * _deckStepOffset;
        final switchDuration = MotionDurations.resolve(
          context,
          MotionDurations.contentFade,
        );
        final deckDuration = MotionDurations.resolve(
          context,
          MotionDurations.pageEnter,
        );

        final badge = DecoratedBox(
          decoration: BoxDecoration(
            color: ink.withValues(alpha: 0.14),
            borderRadius: home.pillRadius,
            border: Border.all(
              color: ink.withValues(alpha: 0.20),
              width: tokens.glass.borderWidth,
            ),
          ),
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: space.sm + space.xxs,
              vertical: space.xxs + 2,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: space.xs + 1,
              children: [
                if (isActivePlaying && !disableMotion)
                  SpectrumBars(playing: true, color: ink, height: 10)
                else
                  Icon(
                    Icons.graphic_eq_rounded,
                    size: 12,
                    color: ink,
                    applyTextScaling: false,
                  ),
                Text(
                  isActivePlaying ? '漫游中' : '私人漫游',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: badgeStyle.copyWith(color: ink),
                ),
              ],
            ),
          ),
        );

        return DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: home.cardRadius,
            boxShadow: tokens.elevation.raised,
          ),
          child: SizedBox(
            height: height,
            child: ClipRRect(
              borderRadius: home.cardRadius,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  IgnorePointer(
                    child: ExcludeSemantics(
                      child: RepaintBoundary(
                        child: _RoamingAmbientBackdrop(
                          trackKey: track.key,
                          image: deckImages.first,
                          duration: switchDuration,
                        ),
                      ),
                    ),
                  ),
                  Material(
                    type: MaterialType.transparency,
                    child: GestureDetector(
                      behavior: HitTestBehavior.translucent,
                      onHorizontalDragStart: (_) => _dragDelta = 0.0,
                      onHorizontalDragUpdate: (details) =>
                          _dragDelta += details.delta.dx,
                      onHorizontalDragCancel: () => _dragDelta = 0.0,
                      onHorizontalDragEnd: (details) =>
                          _handleHorizontalDragEnd(
                            details,
                            hasMultiple: roaming.tracks.length > 1,
                            shouldContinuePlayback: isActivePlaying,
                          ),
                      child: InkWell(
                        onTap: () =>
                            _handleCardTap(roaming, track, isCurrentTrack),
                        child: Padding(
                        padding: contentPadding,
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          spacing: space.md,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  if (blurEnabled)
                                    ClipRRect(
                                      borderRadius: home.pillRadius,
                                      child: BackdropFilter(
                                        filter: ImageFilter.blur(
                                          sigmaX: tokens.glass.lightBlur,
                                          sigmaY: tokens.glass.lightBlur,
                                        ),
                                        child: badge,
                                      ),
                                    )
                                  else
                                    badge,
                                  AnimatedSwitcher(
                                    duration: switchDuration,
                                    switchInCurve: MotionCurves.contentFade,
                                    switchOutCurve: MotionCurves.micro,
                                    layoutBuilder:
                                        (currentChild, previousChildren) =>
                                            Stack(
                                              alignment: AlignmentDirectional
                                                  .centerStart,
                                              children: [
                                                ...previousChildren,
                                                ?currentChild,
                                              ],
                                            ),
                                    child: Column(
                                      key: ValueKey(track.key),
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          track.title,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: titleStyle.copyWith(
                                            color: ink,
                                          ),
                                        ),
                                        SizedBox(height: space.xxs),
                                        Text(
                                          track.artists
                                              .map((artist) => artist.name)
                                              .join(' / '),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: artistStyle.copyWith(
                                            color: ink.withValues(alpha: 0.78),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Row(
                                    spacing: space.sm,
                                    children: [
                                      Flexible(
                                        child: GestureDetector(
                                          onTap: _starting ? () {} : null,
                                          excludeFromSemantics: true,
                                          child: NoraButtonScale(
                                            enabled: !_starting,
                                            pressScale: MotionTokens
                                                .standard
                                                .iconPressScale,
                                            child: Tooltip(
                                              message: _starting
                                                  ? '正在加载 ${track.title}'
                                                  : (isActivePlaying
                                                        ? '暂停 ${track.title}'
                                                        : '开启漫游 ${track.title}'),
                                              child: Material(
                                                color: ink.withValues(
                                                  alpha: 0.96,
                                                ),
                                                elevation: 1.5,
                                                shadowColor: scrim.withValues(
                                                  alpha: 0.32,
                                                ),
                                                shape: const StadiumBorder(),
                                                clipBehavior: Clip.antiAlias,
                                                child: InkWell(
                                                  onTap: () => _playOrToggle(
                                                    roaming,
                                                    track,
                                                    isCurrentTrack,
                                                  ),
                                                  child: ConstrainedBox(
                                                    constraints: BoxConstraints(
                                                      minHeight: ctaHeight,
                                                    ),
                                                    child: Padding(
                                                      padding:
                                                          EdgeInsets.symmetric(
                                                            horizontal:
                                                                space.md,
                                                            vertical: space.xs,
                                                          ),
                                                      child: Row(
                                                        mainAxisSize:
                                                            MainAxisSize.min,
                                                        spacing: space.xs,
                                                        children: [
                                                          AnimatedSwitcher(
                                                            duration:
                                                                MotionDurations.resolve(
                                                                  context,
                                                                  MotionDurations
                                                                      .micro,
                                                                ),
                                                            switchInCurve:
                                                                MotionCurves
                                                                    .micro,
                                                            switchOutCurve:
                                                                MotionCurves
                                                                    .micro,
                                                            transitionBuilder:
                                                                (
                                                                  child,
                                                                  animation,
                                                                ) => FadeTransition(
                                                                  opacity:
                                                                      animation,
                                                                  child: ScaleTransition(
                                                                    scale:
                                                                        Tween<
                                                                              double
                                                                            >(
                                                                              begin:
                                                                                  0.82,
                                                                              end:
                                                                                  1.0,
                                                                            )
                                                                            .animate(
                                                                              animation,
                                                                            ),
                                                                    child:
                                                                        child,
                                                                  ),
                                                                ),
                                                            child: _starting
                                                                ? SizedBox.square(
                                                                    key: const ValueKey(
                                                                      'loading',
                                                                    ),
                                                                    dimension:
                                                                        13,
                                                                    child: CircularProgressIndicator(
                                                                      strokeWidth:
                                                                          2,
                                                                      color: scrim
                                                                          .withValues(
                                                                            alpha:
                                                                                1,
                                                                          ),
                                                                    ),
                                                                  )
                                                                : Icon(
                                                                    key: ValueKey(
                                                                      isActivePlaying,
                                                                    ),
                                                                    isActivePlaying
                                                                        ? Icons
                                                                              .pause_rounded
                                                                        : Icons
                                                                              .play_arrow_rounded,
                                                                    size: 17,
                                                                    color: scrim
                                                                        .withValues(
                                                                          alpha:
                                                                              1,
                                                                        ),
                                                                    applyTextScaling:
                                                                        false,
                                                                  ),
                                                          ),
                                                          Flexible(
                                                            child: Text(
                                                              _starting
                                                                  ? '加载中'
                                                                  : (isActivePlaying
                                                                        ? '暂停'
                                                                        : '播放'),
                                                              maxLines: 1,
                                                              overflow:
                                                                  TextOverflow
                                                                      .ellipsis,
                                                              style: ctaTextStyle
                                                                  .copyWith(
                                                                    color: scrim
                                                                        .withValues(
                                                                          alpha:
                                                                              1,
                                                                        ),
                                                                  ),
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
                                        ),
                                      ),
                                      if (roaming.tracks.length > 1)
                                        _RoamingNextButton(
                                          size: ctaHeight,
                                          enabled: true,
                                          blurEnabled: blurEnabled,
                                          onTap: () => _stepTrack(
                                            delta: 1,
                                            shouldContinuePlayback:
                                                isCurrentTrack,
                                          ),
                                        ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            Center(
                              child: ExcludeSemantics(
                                child: _RoamingCoverDeck(
                                  tracks: deck,
                                  images: deckImages,
                                  coverSize: coverSize,
                                  stepOffset: _deckStepOffset,
                                  totalWidth: coverSize + deckExtraWidth,
                                  duration: deckDuration,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                  IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: home.cardRadius,
                        border: Border.all(
                          color: Colors.white.withValues(
                            alpha: dark ? 0.12 : 0.22,
                          ),
                          width: 1,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// 三张 1:1 高清封面递进叠层：最前方为主曲高清封面，后两张依次缩小并向右错位露出，
/// 切歌时通过 key 复用实现顺滑前移与放大补位。
class _RoamingCoverDeck extends StatelessWidget {
  const _RoamingCoverDeck({
    required this.tracks,
    required this.images,
    required this.coverSize,
    required this.stepOffset,
    required this.totalWidth,
    required this.duration,
  });

  final List<Track> tracks;
  final List<ImageProvider?> images;
  final double coverSize;
  final double stepOffset;
  final double totalWidth;
  final Duration duration;

  static const _scales = [1.0, 0.88, 0.76];
  static const _opacities = [1.0, 0.82, 0.56];

  @override
  Widget build(BuildContext context) {
    final tokens = NoraThemeTokens.of(context);
    final ink = tokens.colors.textOnAccent;
    final coverRadius = BorderRadius.circular(
      tokens.shape.sm + tokens.space.xxs,
    );

    return SizedBox(
      width: totalWidth,
      height: coverSize,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          for (var i = tracks.length - 1; i >= 0; i--)
            AnimatedPositionedDirectional(
              key: ValueKey(tracks[i].key),
              duration: duration,
              curve: MotionCurves.pageEnter,
              start: i * stepOffset,
              top: 0,
              bottom: 0,
              child: Center(
                child: AnimatedScale(
                  duration: duration,
                  curve: MotionCurves.pageEnter,
                  scale: _scales[i],
                  alignment: Alignment.centerRight,
                  child: AnimatedOpacity(
                    duration: duration,
                    curve: MotionCurves.contentFade,
                    opacity: _opacities[i],
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: coverRadius,
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(
                              alpha: i == 0 ? 0.34 : 0.22,
                            ),
                            blurRadius: i == 0 ? 18 : 10,
                            offset: Offset(0, i == 0 ? 6 : 3),
                          ),
                        ],
                      ),
                      child: DecoratedBox(
                        position: DecorationPosition.foreground,
                        decoration: BoxDecoration(
                          borderRadius: coverRadius,
                          border: Border.all(
                            color: ink.withValues(alpha: i == 0 ? 0.28 : 0.16),
                            width: 0.9,
                          ),
                        ),
                        child: CoverImage(
                          semanticLabel: '',
                          size: coverSize,
                          image: images[i],
                          borderRadius: coverRadius,
                        ),
                      ),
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

class _RoamingNextButton extends StatelessWidget {
  const _RoamingNextButton({
    required this.size,
    required this.enabled,
    required this.blurEnabled,
    required this.onTap,
  });

  final double size;
  final bool enabled;
  final bool blurEnabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraThemeTokens.of(context);
    final ink = tokens.colors.textOnAccent;

    final circle = DecoratedBox(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: ink.withValues(alpha: 0.16),
        border: Border.all(
          color: ink.withValues(alpha: 0.24),
          width: tokens.glass.borderWidth,
        ),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: enabled ? onTap : null,
          child: SizedBox.square(
            dimension: size,
            child: Center(
              child: Icon(
                Icons.skip_next_rounded,
                size: 20,
                color: ink,
                applyTextScaling: false,
              ),
            ),
          ),
        ),
      ),
    );

    return GestureDetector(
      onTap: enabled ? null : () {},
      excludeFromSemantics: true,
      child: NoraButtonScale(
        enabled: enabled,
        pressScale: MotionTokens.standard.iconPressScale,
        child: Tooltip(
          message: '换一首',
          child: blurEnabled
              ? ClipOval(
                  child: BackdropFilter(
                    filter: ImageFilter.blur(
                      sigmaX: tokens.glass.lightBlur,
                      sigmaY: tokens.glass.lightBlur,
                    ),
                    child: circle,
                  ),
                )
              : circle,
        ),
      ),
    );
  }
}

class _RoamingAmbientBackdrop extends StatelessWidget {
  const _RoamingAmbientBackdrop({
    required this.trackKey,
    required this.image,
    required this.duration,
  });

  final Object trackKey;
  final ImageProvider? image;
  final Duration duration;

  static ColorFilter _colorFilterFor({required bool isDark}) {
    const saturation = 1.38;
    final brightness = isDark ? 0.68 : 0.80;
    final saturated = saturation * brightness;
    final red = 0.213 * (1 - saturation) * brightness;
    final green = 0.715 * (1 - saturation) * brightness;
    final blue = 0.072 * (1 - saturation) * brightness;
    return ColorFilter.matrix([
      red + saturated, green, blue, 0, 0,
      red, green + saturated, blue, 0, 0,
      red, green, blue + saturated, 0, 0,
      0, 0, 0, 1, 0,
    ]);
  }

  static final _blur = ImageFilter.blur(
    sigmaX: 30,
    sigmaY: 30,
    tileMode: TileMode.clamp,
  );

  @override
  Widget build(BuildContext context) {
    final tokens = NoraThemeTokens.of(context);
    final colors = tokens.colors;
    final isDark = tokens.brightness == Brightness.dark;
    final darkScrim = colors.scrim.withValues(alpha: 1);

    return ClipRect(
      child: Stack(
        fit: StackFit.expand,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: AlignmentDirectional.topStart,
                end: AlignmentDirectional.bottomEnd,
                colors: isDark
                    ? const [
                        Color(0xFF272336),
                        Color(0xFF3D2C28),
                        Color(0xFF4A3524),
                      ]
                    : const [
                        Color(0xFF443A54),
                        Color(0xFF614946),
                        Color(0xFF735843),
                      ],
                stops: const [0.0, 0.55, 1.0],
              ),
            ),
          ),
          AnimatedSwitcher(
            duration: duration,
            layoutBuilder: (currentChild, previousChildren) => Stack(
              fit: StackFit.expand,
              children: [...previousChildren, ?currentChild],
            ),
            child: image == null
                ? const SizedBox.expand()
                : SizedBox.expand(
                    key: ValueKey(trackKey),
                    child: ImageFiltered(
                      imageFilter: _blur,
                      child: ColorFiltered(
                        colorFilter: _colorFilterFor(isDark: isDark),
                        child: Transform.scale(
                          scale: 1.28,
                          child: FallbackImage(
                            image: image,
                            fit: BoxFit.cover,
                            placeholder: const SizedBox.shrink(),
                          ),
                        ),
                      ),
                    ),
                  ),
          ),
          // 右侧柔和暖色氛围光晕，浅色模式柔化深色厚重感。
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: const Alignment(0.56, -0.40),
                radius: 1.05,
                colors: [
                  const Color(0xFFFFC682).withValues(alpha: isDark ? 0.16 : 0.24),
                  Colors.transparent,
                ],
              ),
            ),
          ),
          // 左侧柔和托底保证文字高对比度，浅色模式下控制暗度避免沉重黑块感。
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: AlignmentDirectional.centerStart,
                end: AlignmentDirectional.centerEnd,
                colors: [
                  darkScrim.withValues(alpha: isDark ? 0.48 : 0.34),
                  darkScrim.withValues(alpha: isDark ? 0.14 : 0.08),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
