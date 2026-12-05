import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter, TileMode, lerpDouble;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/designsystem/cover_image.dart';
import 'package:noramusic/designsystem/fallback_image.dart';
import 'package:noramusic/designsystem/glass/nora_floating_chrome.dart';
import 'package:noramusic/designsystem/nora_buttons.dart';
import 'package:noramusic/designsystem/skeleton/nora_skeleton.dart';
import 'package:noramusic/designsystem/source_chip.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/features/catalog/application/catalog_feed.dart';
import 'package:noramusic/features/catalog/presentation/catalog_artwork.dart';
import 'package:noramusic/features/discover/presentation/discover_spotlight_artwork.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';
import 'package:noramusic/routing/route_ids.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

String discoverPlaylistKey(Playlist playlist, String source) =>
    '${playlist.sourceCode?.value ?? source}:${Uri.encodeComponent(playlist.id)}';

String _playlistLocation(Playlist playlist, String source) =>
    RouteIds.playlist(discoverPlaylistKey(playlist, source));

double _lineHeight(BuildContext context, TextStyle style) =>
    MediaQuery.textScalerOf(context).scale(style.fontSize ?? 14) *
    (style.height ?? 1.25);

class DiscoverSpotlight extends StatefulWidget {
  const DiscoverSpotlight({
    super.key,
    required this.state,
    required this.source,
    required this.retry,
    required this.startingPlaylist,
    required this.onPlay,
  });

  final CatalogFeedState state;
  final String source;
  final VoidCallback retry;
  final Playlist? startingPlaylist;
  final ValueChanged<Playlist> onPlay;

  @override
  State<DiscoverSpotlight> createState() => _DiscoverSpotlightState();
}

class _DiscoverSpotlightState extends State<DiscoverSpotlight> {
  int _page = 0;
  final _controller = PageController();

  @override
  void didUpdateWidget(DiscoverSpotlight oldWidget) {
    super.didUpdateWidget(oldWidget);
    final lastPage = math.min(3, widget.state.playlists.length) - 1;
    if (_page <= math.max(0, lastPage)) return;
    _page = math.max(0, lastPage);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _controller.hasClients) _controller.jumpToPage(_page);
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = NoraThemeTokens.of(context);
    final home = NoraHomeTokens.of(context);
    final space = tokens.space;
    final playlists = widget.state.playlists.take(3).toList();
    if (playlists.isEmpty &&
        !widget.state.loading &&
        widget.state.error == null) {
      return const SizedBox.shrink();
    }
    final showIndicator = playlists.length > 1;
    final contentPadding = EdgeInsets.all(space.md + space.xxs);
    final badgeStyle = tokens.typo.label.copyWith(
      fontSize: 11.5,
      fontWeight: FontWeight.w600,
      height: 1.2,
    );
    final titleStyle = tokens.typo.title.copyWith(
      fontSize: 16,
      height: 1.28,
      fontWeight: FontWeight.w700,
    );
    final ctaTextStyle = tokens.typo.label.copyWith(
      fontSize: 12.5,
      fontWeight: FontWeight.w600,
      height: 1.2,
    );
    final badgeHeight =
        _lineHeight(context, badgeStyle).ceilToDouble() + space.xxs * 2 + 2;
    final titleHeight = _lineHeight(context, titleStyle).ceilToDouble() * 2;
    final ctaHeight = math.max(
      32.0,
      _lineHeight(context, ctaTextStyle).ceilToDouble() + space.sm + 2,
    );
    final rightColumnHeight =
        badgeHeight + titleHeight + ctaHeight + space.xs * 2;
    final minHeight =
        contentPadding.vertical +
        math.max(DiscoverSpotlightArtwork.preferredCoverSize, rightColumnHeight);
    return LayoutBuilder(
      builder: (context, constraints) {
        final height = math.max(minHeight, 132.0);
        if (playlists.isEmpty) {
          return SizedBox(
            height: widget.state.loading ? height : null,
            child: widget.state.loading
                ? NoraSkeletonGroup(
                    label: '加载精选歌单',
                    child: NoraSkeletonBox(
                      width: constraints.maxWidth,
                      height: height,
                      borderRadius: home.cardRadius,
                    ),
                  )
                : DiscoverFeedMessage(
                    message: widget.state.error!.message,
                    onRetry: widget.state.error!.retryable
                        ? widget.retry
                        : null,
                  ),
          );
        }
        final disableMotion = MediaQuery.disableAnimationsOf(context);
        double currentPage() {
          if (!disableMotion &&
              _controller.hasClients &&
              _controller.position.hasContentDimensions) {
            return _controller.page ?? _page.toDouble();
          }
          return _page.toDouble();
        }
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DecoratedBox(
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
                      PageView.builder(
                        controller: _controller,
                        itemCount: playlists.length,
                        allowImplicitScrolling: true,
                        onPageChanged: (page) => setState(() => _page = page),
                        itemBuilder: (context, index) {
                          final playlist = playlists[index];
                          return AnimatedBuilder(
                            animation: _controller,
                            builder: (context, _) {
                              final delta = disableMotion
                                  ? 0.0
                                  : (index - currentPage()).clamp(-1.0, 1.0);
                              return _SpotlightCard(
                                playlist: playlist,
                                padding: contentPadding,
                                badgeStyle: badgeStyle,
                                titleStyle: titleStyle,
                                ctaTextStyle: ctaTextStyle,
                                ctaHeight: ctaHeight,
                                parallaxOffset: delta * 8.0,
                                playingBusy:
                                    widget.startingPlaylist == playlist,
                                onOpen: () => context.push(
                                  _playlistLocation(playlist, widget.source),
                                ),
                                onPlay: widget.startingPlaylist == null
                                    ? () => widget.onPlay(playlist)
                                    : null,
                              );
                            },
                          );
                        },
                      ),
                      IgnorePointer(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            borderRadius: home.cardRadius,
                            border: Border.fromBorderSide(home.cardBorder),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (showIndicator) ...[
              SizedBox(height: space.sm + space.xxs),
              IgnorePointer(
                child: Semantics(
                  label: '精选歌单 ${_page + 1} / ${playlists.length}',
                  liveRegion: true,
                  child: AnimatedBuilder(
                    animation: _controller,
                    builder: (context, _) {
                      final page = currentPage();
                      return Row(
                        mainAxisSize: MainAxisSize.min,
                        spacing: space.xs + 1,
                        children: [
                          for (var index = 0; index < playlists.length; index++)
                            Builder(
                              builder: (context) {
                                final activity = disableMotion
                                    ? (index == _page ? 1.0 : 0.0)
                                    : (1.0 - (page - index).abs()).clamp(
                                        0.0,
                                        1.0,
                                      );
                                return Container(
                                  width: lerpDouble(
                                    space.xs + 1,
                                    space.md + 2,
                                    activity,
                                  )!,
                                  height: space.xs + 1,
                                  decoration: BoxDecoration(
                                    color: Color.lerp(
                                      tokens.colors.textTertiary.withValues(
                                        alpha: 0.42,
                                      ),
                                      tokens.colors.textPrimary.withValues(
                                        alpha: 0.85,
                                      ),
                                      activity,
                                    ),
                                    borderRadius: home.pillRadius,
                                  ),
                                );
                              },
                            ),
                        ],
                      );
                    },
                  ),
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}

class _SpotlightCard extends ConsumerWidget {
  const _SpotlightCard({
    required this.playlist,
    required this.padding,
    required this.badgeStyle,
    required this.titleStyle,
    required this.ctaTextStyle,
    required this.ctaHeight,
    required this.parallaxOffset,
    required this.playingBusy,
    required this.onOpen,
    required this.onPlay,
  });

  final Playlist playlist;
  final EdgeInsets padding;
  final TextStyle badgeStyle;
  final TextStyle titleStyle;
  final TextStyle ctaTextStyle;
  final double ctaHeight;
  final double parallaxOffset;
  final bool playingBusy;
  final VoidCallback onOpen;
  final VoidCallback? onPlay;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = NoraThemeTokens.of(context);
    final home = NoraHomeTokens.of(context);
    final coverUrl = playlist.coverUrl;
    final colors = tokens.colors;
    final ctaBg = colors.accent;
    final ctaFg = colors.textOnAccent;

    return DiscoverSpotlightArtwork(
      onTap: onOpen,
      parallaxOffset: parallaxOffset,
      image: coverUrl == null
          ? null
          : catalogCover(
              ref,
              coverUrl,
              playlist.sourceCode,
              preferHighResolution: true,
            ),
      padding: padding,
      trailing: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              color: colors.accentSubtle,
              borderRadius: home.pillRadius,
            ),
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: tokens.space.sm,
                vertical: tokens.space.xxs + 1,
              ),
              child: Text(
                '精选歌单',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: badgeStyle.copyWith(color: colors.accent),
              ),
            ),
          ),
          Text(
            playlist.title,
            overflow: TextOverflow.ellipsis,
            maxLines: 2,
            style: titleStyle.copyWith(color: colors.textPrimary),
          ),
          GestureDetector(
            // 播放按钮停用时，点击仍留在按钮自己的区域内。
            onTap: onPlay == null ? () {} : null,
            excludeFromSemantics: true,
            child: NoraButtonScale(
              enabled: onPlay != null,
              pressScale: MotionTokens.standard.iconPressScale,
              child: Tooltip(
                message: playingBusy
                    ? '正在加载 ${playlist.title}'
                    : '播放 ${playlist.title}',
                child: Material(
                  color: ctaBg,
                  elevation: 1,
                  shadowColor: ctaBg.withValues(alpha: 0.28),
                  shape: const StadiumBorder(),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: onPlay,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(minHeight: ctaHeight),
                      child: Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: tokens.space.md,
                          vertical: tokens.space.xs,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          spacing: tokens.space.xs,
                          children: [
                            AnimatedSwitcher(
                              duration: MotionDurations.resolve(
                                context,
                                MotionDurations.micro,
                              ),
                              switchInCurve: MotionCurves.micro,
                              switchOutCurve: MotionCurves.micro,
                              transitionBuilder: (child, animation) =>
                                  FadeTransition(
                                    opacity: animation,
                                    child: ScaleTransition(
                                      scale: Tween<double>(
                                        begin: 0.82,
                                        end: 1.0,
                                      ).animate(animation),
                                      child: child,
                                    ),
                                  ),
                              child: playingBusy
                                  ? SizedBox.square(
                                      key: const ValueKey('loading'),
                                      dimension: 13,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: ctaFg,
                                      ),
                                    )
                                  : Icon(
                                      key: const ValueKey('play'),
                                      Icons.play_arrow_rounded,
                                      size: 16,
                                      color: ctaFg,
                                      applyTextScaling: false,
                                    ),
                            ),
                            Flexible(
                              child: Text(
                                playingBusy ? '加载中' : '立即播放',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: ctaTextStyle.copyWith(color: ctaFg),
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
        ],
      ),
    );
  }
}

class DiscoverPlaylistRail extends StatefulWidget {
  const DiscoverPlaylistRail({
    super.key,
    required this.state,
    required this.controller,
    required this.source,
    required this.padding,
  });

  final CatalogFeedState state;
  final CatalogFeedController controller;
  final String source;
  final EdgeInsets padding;

  @override
  State<DiscoverPlaylistRail> createState() => _DiscoverPlaylistRailState();
}

class _DiscoverPlaylistRailState extends State<DiscoverPlaylistRail> {
  static const _prefetchDistance = 180.0;

  late final _scrollController = ScrollController()..addListener(_onScroll);
  bool _prefetchScheduled = false;

  @override
  void didUpdateWidget(covariant DiscoverPlaylistRail oldWidget) {
    super.didUpdateWidget(oldWidget);
    final page = widget.state.pageInfo?.page;
    if (page == 1) {
      if (widget.state != oldWidget.state) {
        _schedulePrefetch(onlyWhenRailFits: true);
      }
    } else if (page != null && page != oldWidget.state.pageInfo?.page) {
      _schedulePrefetch();
    }
  }

  bool _shouldPrefetch({bool onlyWhenRailFits = false}) {
    if (!_scrollController.hasClients) return false;
    final position = _scrollController.position;
    if (!position.hasContentDimensions) return false;
    return onlyWhenRailFits
        ? position.minScrollExtent == position.maxScrollExtent
        : position.extentAfter < _prefetchDistance;
  }

  void _onScroll() {
    if (_shouldPrefetch()) _schedulePrefetch();
  }

  void _schedulePrefetch({bool onlyWhenRailFits = false}) {
    final state = widget.state;
    if (_prefetchScheduled ||
        state.loading ||
        state.error != null ||
        state.pageInfo?.hasMore != true) {
      return;
    }
    _prefetchScheduled = true;
    final binding = WidgetsBinding.instance;
    binding.addPostFrameCallback((_) {
      _prefetchScheduled = false;
      if (mounted && _shouldPrefetch(onlyWhenRailFits: onlyWhenRailFits)) {
        unawaited(widget.controller.loadMore());
      }
    });
    binding.ensureVisualUpdate();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = NoraThemeTokens.of(context);
    final home = NoraHomeTokens.of(context);
    final state = widget.state;
    final padding = widget.padding;
    final playlists = state.playlists;
    return LayoutBuilder(
      builder: (context, constraints) {
        final viewportFromStart = math.max(
          0.0,
          constraints.maxWidth - padding.left,
        );
        // 黄金横滑比例：每屏约展示 2.35 列（露出第 3 张约 35%–40%），提升首屏浏览效率。
        final coverSize = math.min(
          math.max(0.0, constraints.maxWidth - padding.horizontal),
          ((viewportFromStart - 2 * home.gridGap) / 2.37).clamp(124.0, 160.0),
        );
        final tileHeight = DiscoverPlaylistCoverTile.tileHeight(
          context,
          coverSize,
        );
        if (playlists.isEmpty) {
          return state.loading
              ? SizedBox(
                  height: tileHeight,
                  child: Padding(
                    padding: padding,
                    child: NoraSkeletonGroup(
                      label: '加载推荐歌单',
                      child: ClipRect(
                        child: OverflowBox(
                          maxWidth: double.infinity,
                          alignment: AlignmentDirectional.topStart,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            spacing: home.gridGap,
                            children: [
                              for (var i = 0; i < 4; i++)
                                SizedBox(
                                  width: coverSize,
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      NoraSkeletonBox(
                                        width: coverSize,
                                        height: coverSize,
                                        borderRadius: BorderRadius.circular(
                                          tokens.space.lg,
                                        ),
                                      ),
                                      SizedBox(height: tokens.space.sm),
                                      NoraSkeletonLine(
                                        widthFactors: const [0.85, 0.55],
                                        style:
                                            DiscoverPlaylistCoverTile.titleStyleOf(
                                              tokens,
                                            ),
                                      ),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                )
              : Padding(
                  padding: padding,
                  child: DiscoverFeedMessage(
                    message: state.error?.message ?? '暂无推荐歌单',
                    onRetry: state.error?.retryable == true
                        ? widget.controller.retry
                        : null,
                  ),
                );
        }
        return SizedBox(
          height: tileHeight,
          child: NotificationListener<ScrollMetricsNotification>(
            onNotification: (notification) {
              final metrics = notification.metrics;
              if (notification.depth == 0 &&
                  metrics.maxScrollExtent == metrics.minScrollExtent) {
                _schedulePrefetch(onlyWhenRailFits: true);
              }
              return false;
            },
            child: ListView.separated(
              controller: _scrollController,
              padding: padding,
              primary: false,
              scrollDirection: Axis.horizontal,
              itemCount: playlists.length + (state.loadingMore ? 1 : 0),
              separatorBuilder: (_, _) => SizedBox(width: home.gridGap),
              itemBuilder: (context, index) {
                if (index == playlists.length) {
                  return SizedBox(
                    width: coverSize,
                    child: NoraSkeletonGroup(
                      label: '正在预加载推荐歌单',
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          NoraSkeletonBox(
                            width: coverSize,
                            height: coverSize,
                            borderRadius: BorderRadius.circular(
                              tokens.space.lg,
                            ),
                          ),
                          SizedBox(height: tokens.space.sm),
                          NoraSkeletonLine(
                            widthFactors: const [0.82, 0.52],
                            style: DiscoverPlaylistCoverTile.titleStyleOf(
                              tokens,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }
                return DiscoverPlaylistCoverTile(
                  key: ValueKey(
                    discoverPlaylistKey(playlists[index], widget.source),
                  ),
                  playlist: playlists[index],
                  source: widget.source,
                  coverSize: coverSize,
                );
              },
            ),
          ),
        );
      },
    );
  }
}

class DiscoverPlaylistCoverTile extends ConsumerStatefulWidget {
  const DiscoverPlaylistCoverTile({
    super.key,
    required this.playlist,
    required this.source,
    required this.coverSize,
  });

  final Playlist playlist;
  final String source;
  final double coverSize;

  static TextStyle titleStyleOf(NoraThemeTokens tokens) =>
      tokens.typo.body.copyWith(
        fontSize: 13,
        fontWeight: FontWeight.w500,
        height: 1.36,
        color: tokens.colors.textPrimary,
      );

  static double tileHeight(BuildContext context, double coverSize) {
    final tokens = NoraThemeTokens.of(context);
    final twoLineHeight =
        _lineHeight(context, titleStyleOf(tokens)).ceilToDouble() * 2;
    return coverSize + tokens.space.sm + twoLineHeight;
  }

  static final _playCountPattern = RegExp(r'(\d+(?:\.\d+)?[万亿wW])');

  static String? _badgeTextOf(Playlist playlist) {
    final desc = playlist.description;
    if (desc != null && desc.isNotEmpty) {
      final match = _playCountPattern.firstMatch(desc);
      if (match != null) return match.group(1);
    }
    return null;
  }

  @override
  ConsumerState<DiscoverPlaylistCoverTile> createState() =>
      _DiscoverPlaylistCoverTileState();
}

class _DiscoverPlaylistCoverTileState
    extends ConsumerState<DiscoverPlaylistCoverTile> {
  bool _starting = false;

  Future<void> _quickPlay() async {
    if (_starting) return;
    setState(() => _starting = true);
    try {
      final source = widget.playlist.sourceCode ?? SourceCode(widget.source);
      final tracks = await ref.read(playlistPlaybackLoaderProvider)(
        source,
        widget.playlist.id,
      );
      if (!mounted) return;
      if (tracks.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('此歌单暂无可播放歌曲')),
        );
        return;
      }
      await ref.read(playerProvider.notifier).playCatalogQueue(tracks);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('歌单播放失败，请重试')),
        );
      }
    } finally {
      if (mounted) setState(() => _starting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = NoraThemeTokens.of(context);
    final home = NoraHomeTokens.of(context);
    final playlist = widget.playlist;
    final coverSize = widget.coverSize;
    final image = playlist.coverUrl;
    final sourceCode = playlist.sourceCode ?? SourceCode(widget.source);
    final sourceName = widget.source == 'all'
        ? SourceChip.nameOf(sourceCode.value)
        : null;
    final coverRadius = BorderRadius.circular(tokens.space.lg);
    final badgeText = DiscoverPlaylistCoverTile._badgeTextOf(playlist);

    return Semantics(
      button: true,
      label: sourceName == null
          ? playlist.title
          : '${playlist.title}，$sourceName',
      child: SizedBox(
        width: coverSize,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: coverRadius,
            onTap: () =>
                context.push(_playlistLocation(playlist, widget.source)),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox.square(
                  dimension: coverSize,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      ExcludeSemantics(
                        child: DecoratedBox(
                          position: DecorationPosition.foreground,
                          decoration: BoxDecoration(
                            borderRadius: coverRadius,
                            border: Border.fromBorderSide(home.cardBorder),
                          ),
                          child: CoverImage(
                            semanticLabel: '',
                            size: coverSize,
                            borderRadius: coverRadius,
                            image: image == null
                                ? null
                                : catalogCover(
                                    ref,
                                    image,
                                    sourceCode,
                                    preferHighResolution: true,
                                  ),
                          ),
                        ),
                      ),
                      // 底部轻柔渐变托底，保证亮色封面上来源角标与播放按钮清晰可读
                      IgnorePointer(
                        child: ExcludeSemantics(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              borderRadius: coverRadius,
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [
                                  Colors.transparent,
                                  Colors.black.withValues(alpha: 0.24),
                                ],
                                stops: const [0.66, 1.0],
                              ),
                            ),
                          ),
                        ),
                      ),
                      // 仅在接口返回真实播放量时展示右上角半透明角标，无数据时保持封面干净
                      if (badgeText != null)
                        PositionedDirectional(
                          top: 7,
                          end: 7,
                          child: IgnorePointer(
                            child: ExcludeSemantics(
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  color: const Color(0x940F1014),
                                  borderRadius: home.pillRadius,
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 2,
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    spacing: 2,
                                    children: [
                                      const Icon(
                                        Icons.play_arrow_rounded,
                                        size: 11,
                                        color: Colors.white,
                                        applyTextScaling: false,
                                      ),
                                      Text(
                                        badgeText,
                                        maxLines: 1,
                                        textScaler: TextScaler.noScaling,
                                        style: const TextStyle(
                                          fontSize: 10,
                                          fontWeight: FontWeight.w600,
                                          color: Colors.white,
                                          height: 1.2,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      if (sourceName != null)
                        PositionedDirectional(
                          start: tokens.space.sm,
                          bottom: 11,
                          child: IgnorePointer(
                            child: ExcludeSemantics(
                              child: ConstrainedBox(
                                constraints: BoxConstraints(
                                  maxWidth: math.max(0.0, coverSize - 52),
                                ),
                                child: SourceOverlayBadge(
                                  code: sourceCode.value,
                                ),
                              ),
                            ),
                          ),
                        ),
                      // 右下角快捷播放按钮（扩大触控区防误触歌单详情）
                      PositionedDirectional(
                        bottom: 0,
                        end: 0,
                        child: Semantics(
                          button: true,
                          label: _starting
                              ? '正在加载 ${playlist.title}'
                              : '播放 ${playlist.title}',
                          child: NoraButtonScale(
                            enabled: !_starting,
                            pressScale: MotionTokens.standard.iconPressScale,
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: _quickPlay,
                              child: SizedBox.square(
                                dimension: 44,
                                child: Align(
                                  alignment: AlignmentDirectional.bottomEnd,
                                  child: Padding(
                                    padding: const EdgeInsets.only(
                                      right: 8,
                                      bottom: 8,
                                    ),
                                    child: Material(
                                      color: Colors.white.withValues(
                                        alpha: 0.92,
                                      ),
                                      elevation: 2,
                                      shadowColor: Colors.black.withValues(
                                        alpha: 0.24,
                                      ),
                                      shape: const CircleBorder(),
                                      child: SizedBox.square(
                                        dimension: 28,
                                        child: Center(
                                          child: _starting
                                              ? const SizedBox.square(
                                                  dimension: 12,
                                                  child:
                                                      CircularProgressIndicator(
                                                        strokeWidth: 1.8,
                                                        color: Color(
                                                          0xFF16171B,
                                                        ),
                                                      ),
                                                )
                                              : const NoraFloatingPlayIcon(
                                                  size: 16,
                                                  color: Color(0xFF16171B),
                                                ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(height: tokens.space.sm - 1),
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: tokens.space.xxs),
                  child: Text(
                    playlist.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: DiscoverPlaylistCoverTile.titleStyleOf(tokens),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class DiscoverChartsSliver extends StatelessWidget {
  const DiscoverChartsSliver({
    super.key,
    required this.state,
    required this.controller,
    required this.source,
    required this.padding,
  });

  final CatalogFeedState state;
  final CatalogFeedController controller;
  final String source;
  final EdgeInsets padding;

  static const posterAspectRatio = 0.84;

  @override
  Widget build(BuildContext context) {
    final home = NoraHomeTokens.of(context);
    final charts = state.playlists;
    if (charts.isEmpty) {
      return SliverPadding(
        padding: padding,
        sliver: SliverToBoxAdapter(
          child: state.loading
              ? LayoutBuilder(
                  builder: (context, constraints) {
                    final cardWidth = ((constraints.maxWidth - home.gridGap) / 2)
                        .clamp(132.0, 180.0);
                    final cardHeight = cardWidth / posterAspectRatio;
                    return NoraSkeletonGroup(
                      label: '加载排行榜',
                      child: Row(
                        spacing: home.gridGap,
                        children: [
                          for (var i = 0; i < 2; i++)
                            Expanded(
                              child: NoraSkeletonBox(
                                height: cardHeight,
                                borderRadius: BorderRadius.circular(
                                  NoraThemeTokens.of(context).space.lg,
                                ),
                              ),
                            ),
                        ],
                      ),
                    );
                  },
                )
              : DiscoverFeedMessage(
                  message: state.error?.message ?? '暂无排行榜',
                  onRetry: state.error?.retryable == true
                      ? controller.retry
                      : null,
                ),
        ),
      );
    }
    return SliverToBoxAdapter(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final viewportFromStart = math.max(
            0.0,
            constraints.maxWidth - padding.left,
          );
          // 编辑化榜单横滑比例：展示 2 张 + 第 3 张自然露出，收敛卡片高度减少上下留白。
          final posterWidth = ((viewportFromStart - 2 * home.gridGap) / 2.08)
              .clamp(164.0, 192.0);
          final textScale = MediaQuery.textScalerOf(context).scale(1.0);
          final posterHeight = math.max(
            158.0,
            (158.0 * textScale.clamp(1.0, 1.35)).ceilToDouble(),
          );
          return SizedBox(
            height: posterHeight,
            child: ListView.separated(
              primary: false,
              padding: padding,
              scrollDirection: Axis.horizontal,
              itemCount: charts.length,
              separatorBuilder: (_, _) => SizedBox(width: home.gridGap),
              itemBuilder: (context, index) => SizedBox(
                width: posterWidth,
                height: posterHeight,
                child: DiscoverChartPosterCard(
                  key: ValueKey(discoverPlaylistKey(charts[index], source)),
                  chart: charts[index],
                  source: source,
                  paletteIndex: index,
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class DiscoverChartPosterCard extends ConsumerStatefulWidget {
  const DiscoverChartPosterCard({
    super.key,
    required this.chart,
    required this.source,
    required this.paletteIndex,
  });

  final Playlist chart;
  final String source;
  final int paletteIndex;

  @override
  ConsumerState<DiscoverChartPosterCard> createState() =>
      _DiscoverChartPosterCardState();
}

class _DiscoverChartPosterCardState
    extends ConsumerState<DiscoverChartPosterCard> {
  bool _starting = false;

  Future<void> _playChart() async {
    if (_starting) return;
    setState(() => _starting = true);
    try {
      final source = widget.chart.sourceCode ?? SourceCode(widget.source);
      final tracks = await ref.read(playlistPlaybackLoaderProvider)(
        source,
        widget.chart.id,
      );
      if (!mounted) return;
      if (tracks.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('此榜单暂无可播放歌曲')),
        );
        return;
      }
      await ref.read(playerProvider.notifier).playCatalogQueue(tracks);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('榜单播放失败，请重试')),
        );
      }
    } finally {
      if (mounted) setState(() => _starting = false);
    }
  }

  static String _chartStatusTag(String title) {
    if (title.contains('飙升') ||
        title.contains('热歌') ||
        title.contains('热播') ||
        title.contains('抖音') ||
        title.contains('快手') ||
        title.contains('趋势')) {
      return '实时';
    }
    return '每日更新';
  }

  static String _chartShortSubtitle(String title) {
    if (title.contains('飙升')) return '实时飙升';
    if (title.contains('新歌')) return '新歌速递';
    if (title.contains('热歌') || title.contains('热播')) return '全网热播';
    if (title.contains('抖音') || title.contains('快手') || title.contains('短视频')) {
      return '热门趋势';
    }
    if (title.contains('怀旧') || title.contains('经典')) return '经典必听';
    if (title.contains('欧美') ||
        title.contains('日语') ||
        title.contains('韩语') ||
        title.contains('粤语')) {
      return '语种精选';
    }
    return '官方榜单';
  }

  static final _ambientBlur = ImageFilter.blur(
    sigmaX: 22,
    sigmaY: 22,
    tileMode: TileMode.clamp,
  );

  @override
  Widget build(BuildContext context) {
    final tokens = NoraThemeTokens.of(context);
    final home = NoraHomeTokens.of(context);
    final ink = tokens.colors.textOnAccent;
    final chart = widget.chart;
    final sourceCode = chart.sourceCode ?? SourceCode(widget.source);
    final previewState = ref.watch(
      chartPreviewProvider(
        SongKey(sourceCode: sourceCode, remoteSongId: chart.id),
      ),
    );
    final previewTracks = previewState.value?.items.take(2).toList() ?? const [];
    final leadTrack = previewTracks.firstOrNull;
    final leadCover = leadTrack == null
        ? null
        : catalogTrackCover(ref, leadTrack, preferHighResolution: false);

    // 差异化编辑榜单色板（暖橙 / 深绯红 / 深海蓝 / 翡翠绿 / 暮色紫），彻底去第三方水印雷同感。
    const editorialPalettes = [
      (Color(0xFFD96432), Color(0xFF7D2A19), Color(0xFFFFB27D)),
      (Color(0xFFB52D52), Color(0xFF56132E), Color(0xFFFF8AA8)),
      (Color(0xFF215A99), Color(0xFF0E2547), Color(0xFF7CC0FF)),
      (Color(0xFF1F7462), Color(0xFF0D3831), Color(0xFF7AE5CE)),
      (Color(0xFF5E3FA3), Color(0xFF281952), Color(0xFFBBA3FF)),
    ];
    final (gradStart, gradEnd, glowColor) =
        editorialPalettes[widget.paletteIndex % editorialPalettes.length];

    final posterRadius = BorderRadius.circular(tokens.space.xl);
    final showSource = widget.source == 'all';
    final tagLabel = showSource
        ? SourceChip.nameOf(sourceCode.value)
        : _chartStatusTag(chart.title);
    final subLabel = _chartShortSubtitle(chart.title);

    return Semantics(
      button: true,
      label: showSource ? '${chart.title}，$tagLabel' : chart.title,
      child: ClipRRect(
        borderRadius: posterRadius,
        child: Stack(
          fit: StackFit.expand,
          children: [
            // 编辑化差异色底
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [gradStart, gradEnd],
                ),
              ),
            ),
            // 若已拉取到首曲封面，仅作为低不透明度柔和氛围纹理叠加，不使用带水印的榜单原图。
            if (leadCover != null)
              ExcludeSemantics(
                child: Opacity(
                  opacity: 0.24,
                  child: ImageFiltered(
                    imageFilter: _ambientBlur,
                    child: Transform.scale(
                      scale: 1.24,
                      child: FallbackImage(
                        image: leadCover,
                        fit: BoxFit.cover,
                        placeholder: const SizedBox.shrink(),
                      ),
                    ),
                  ),
                ),
              ),
            // 右上角柔光层次
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: const Alignment(0.75, -0.75),
                  radius: 1.05,
                  colors: [
                    glowColor.withValues(alpha: 0.34),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
            // 底部深色渐变保证标题与热歌文字高对比度清晰可读
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color(0x14000000),
                    Color(0x3D000000),
                    Color(0xAD000000),
                  ],
                  stops: [0.0, 0.50, 1.0],
                ),
              ),
            ),
            Material(
              type: MaterialType.transparency,
              child: InkWell(
                onTap: () =>
                    context.push(_playlistLocation(chart, widget.source)),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(13, 11, 13, 11),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      if (showSource)
                        ExcludeSemantics(
                          child: SourceOverlayBadge(
                            code: sourceCode.value,
                            subtle: true,
                          ),
                        )
                      else
                        DecoratedBox(
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.20),
                            borderRadius: home.pillRadius,
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2.5,
                            ),
                            child: Text(
                              tagLabel,
                              maxLines: 1,
                              textScaler: MediaQuery.textScalerOf(
                                context,
                              ).clamp(maxScaleFactor: 1.2),
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                                letterSpacing: 0.3,
                                color: ink,
                                height: 1.2,
                              ),
                            ),
                          ),
                        ),
                      // 中部：前 2 首热歌预览
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: previewTracks.isNotEmpty
                            ? Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                spacing: 3,
                                children: [
                                  for (
                                    var i = 0;
                                    i < previewTracks.length;
                                    i++
                                  )
                                    Text.rich(
                                      TextSpan(
                                        children: [
                                          TextSpan(
                                            text: '${i + 1}  ',
                                            style: TextStyle(
                                              fontWeight: FontWeight.w700,
                                              color: ink,
                                            ),
                                          ),
                                          TextSpan(
                                            text: previewTracks[i].title,
                                          ),
                                          if (previewTracks[i]
                                              .artists
                                              .isNotEmpty)
                                            TextSpan(
                                              text:
                                                  ' - ${previewTracks[i].artists.first.name}',
                                              style: TextStyle(
                                                color: ink.withValues(
                                                  alpha: 0.68,
                                                ),
                                              ),
                                            ),
                                        ],
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        height: 1.3,
                                        color: ink.withValues(alpha: 0.90),
                                      ),
                                    ),
                                ],
                              )
                            : previewState.isLoading
                            ? Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                spacing: 6,
                                children: [
                                  FractionallySizedBox(
                                    widthFactor: 0.82,
                                    child: Container(
                                      height: 9,
                                      decoration: BoxDecoration(
                                        color: Colors.white.withValues(
                                          alpha: 0.22,
                                        ),
                                        borderRadius: home.pillRadius,
                                      ),
                                    ),
                                  ),
                                  FractionallySizedBox(
                                    widthFactor: 0.64,
                                    child: Container(
                                      height: 9,
                                      decoration: BoxDecoration(
                                        color: Colors.white.withValues(
                                          alpha: 0.16,
                                        ),
                                        borderRadius: home.pillRadius,
                                      ),
                                    ),
                                  ),
                                ],
                              )
                            : Text(
                                chart.description?.trim().isNotEmpty == true
                                    ? chart.description!.trim()
                                    : '实时热度精选榜单',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  height: 1.35,
                                  color: ink.withValues(alpha: 0.80),
                                ),
                              ),
                      ),
                      // 底部：强制单行标题 + 副标题 + 右侧统一规格白色圆形快捷播放按钮
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        spacing: tokens.space.xs,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  chart.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: tokens.typo.bodyStrong.copyWith(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                    height: 1.2,
                                    color: ink,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  subLabel,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11,
                                    height: 1.2,
                                    color: ink.withValues(alpha: 0.74),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Semantics(
                            button: true,
                            label: _starting
                                ? '正在加载 ${chart.title}'
                                : '播放 ${chart.title}',
                            child: NoraButtonScale(
                              enabled: !_starting,
                              pressScale: MotionTokens.standard.iconPressScale,
                              child: GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: _playChart,
                                child: SizedBox.square(
                                  dimension: 44,
                                  child: Align(
                                    alignment: AlignmentDirectional.bottomEnd,
                                    child: Material(
                                      color: Colors.white.withValues(
                                        alpha: 0.94,
                                      ),
                                      elevation: 2,
                                      shadowColor: Colors.black.withValues(
                                        alpha: 0.25,
                                      ),
                                      shape: const CircleBorder(),
                                      child: SizedBox.square(
                                        dimension: 32,
                                        child: Center(
                                          child: AnimatedSwitcher(
                                            duration: MotionDurations.resolve(
                                              context,
                                              MotionDurations.micro,
                                            ),
                                            switchInCurve: MotionCurves.micro,
                                            switchOutCurve: MotionCurves.micro,
                                            transitionBuilder:
                                                (child, animation) =>
                                                    FadeTransition(
                                                      opacity: animation,
                                                      child: ScaleTransition(
                                                        scale: Tween<double>(
                                                          begin: 0.84,
                                                          end: 1.0,
                                                        ).animate(animation),
                                                        child: child,
                                                      ),
                                                    ),
                                            child: _starting
                                                ? const SizedBox.square(
                                                    key: ValueKey('loading'),
                                                    dimension: 13,
                                                    child:
                                                        CircularProgressIndicator(
                                                          strokeWidth: 2,
                                                          color: Color(
                                                            0xFF16171B,
                                                          ),
                                                        ),
                                                  )
                                                : const NoraFloatingPlayIcon(
                                                    key: ValueKey('play'),
                                                    size: 18,
                                                    color: Color(0xFF16171B),
                                                  ),
                                          ),
                                        ),
                                      ),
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
              ),
            ),
            IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: posterRadius,
                  border: Border.fromBorderSide(home.cardBorder),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class DiscoverFeedMessage extends StatelessWidget {
  const DiscoverFeedMessage({super.key, required this.message, this.onRetry});

  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraThemeTokens.of(context);
    return Padding(
      padding: EdgeInsets.symmetric(vertical: tokens.space.sm),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            message,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: tokens.typo.body.copyWith(
              color: tokens.colors.textSecondary,
            ),
            textAlign: TextAlign.center,
          ),
          if (onRetry != null)
            TextButton(onPressed: onRetry, child: const Text('重试')),
        ],
      ),
    );
  }
}
