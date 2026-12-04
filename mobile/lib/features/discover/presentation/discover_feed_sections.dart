import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/designsystem/cover_image.dart';
import 'package:noramusic/designsystem/fallback_image.dart';
import 'package:noramusic/designsystem/glass/nora_floating_chrome.dart';
import 'package:noramusic/designsystem/nora_buttons.dart';
import 'package:noramusic/designsystem/skeleton/nora_skeleton.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/features/catalog/application/catalog_feed.dart';
import 'package:noramusic/features/catalog/presentation/catalog_artwork.dart';
import 'package:noramusic/features/discover/presentation/discover_spotlight_artwork.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';
import 'package:noramusic/routing/route_ids.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

String _playlistLocation(Playlist playlist, String source) => RouteIds.playlist(
  '${playlist.sourceCode?.value ?? source}:${Uri.encodeComponent(playlist.id)}',
);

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
    this.excludedIds = const {},
  });

  final CatalogFeedState state;
  final CatalogFeedController controller;
  final String source;
  final EdgeInsets padding;
  final Set<String> excludedIds;

  @override
  State<DiscoverPlaylistRail> createState() => _DiscoverPlaylistRailState();
}

class _DiscoverPlaylistRailState extends State<DiscoverPlaylistRail> {
  static const _prefetchDistance = 180.0;

  late final _scrollController = ScrollController()..addListener(_onScroll);
  bool _prefetchScheduled = false;
  late bool _showSpotlightFallback = _onlySpotlightPlaylists;

  bool get _onlySpotlightPlaylists => widget.state.playlists.every(
    (playlist) => widget.excludedIds.contains(playlist.id),
  );

  @override
  void didUpdateWidget(covariant DiscoverPlaylistRail oldWidget) {
    super.didUpdateWidget(oldWidget);
    final page = widget.state.pageInfo?.page;
    if (page == 1) {
      // 首批只有焦点歌单时保留已展示的卡片，让后续歌单仍从右侧追加。
      _showSpotlightFallback = _onlySpotlightPlaylists;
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

  List<Playlist> _visiblePlaylists() {
    final seen = <String>{};
    return [
      for (final playlist in widget.state.playlists)
        if ((_showSpotlightFallback ||
                !widget.excludedIds.contains(playlist.id)) &&
            seen.add(playlist.id))
          playlist,
    ];
  }

  @override
  Widget build(BuildContext context) {
    final tokens = NoraThemeTokens.of(context);
    final home = NoraHomeTokens.of(context);
    final state = widget.state;
    final padding = widget.padding;
    final playlists = _visiblePlaylists();
    return LayoutBuilder(
      builder: (context, constraints) {
        final viewportFromStart = math.max(
          0.0,
          constraints.maxWidth - padding.left,
        );
        // 黄金横滑比例：首屏完整展示 2 张 + 第 3 张露出约 28%，避开半字裁切区。
        final coverSize = math.min(
          math.max(0.0, constraints.maxWidth - padding.horizontal),
          ((viewportFromStart - 2 * home.gridGap) / 2.28).clamp(132.0, 172.0),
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

class DiscoverPlaylistCoverTile extends ConsumerWidget {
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
        fontSize: 13.5,
        fontWeight: FontWeight.w500,
        height: 1.3,
        color: tokens.colors.textPrimary,
      );

  static double tileHeight(BuildContext context, double coverSize) {
    final tokens = NoraThemeTokens.of(context);
    final twoLineHeight =
        _lineHeight(context, titleStyleOf(tokens)).ceilToDouble() * 2;
    return coverSize + tokens.space.sm + twoLineHeight;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = NoraThemeTokens.of(context);
    final home = NoraHomeTokens.of(context);
    final image = playlist.coverUrl;
    final sourceCode = playlist.sourceCode ?? SourceCode(source);
    final coverRadius = BorderRadius.circular(tokens.space.lg);
    return Semantics(
      button: true,
      child: SizedBox(
        width: coverSize,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: coverRadius,
            onTap: () => context.push(_playlistLocation(playlist, source)),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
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
                SizedBox(height: tokens.space.sm),
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: tokens.space.xxs),
                  child: Text(
                    playlist.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: titleStyleOf(tokens),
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
          // 黄金横滑比例：首屏完整展示 2 张纯海报，第 3 张自然露出约 28%。
          final posterWidth = ((viewportFromStart - 2 * home.gridGap) / 2.28)
              .clamp(136.0, 176.0);
          final posterHeight = posterWidth / posterAspectRatio;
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

  @override
  Widget build(BuildContext context) {
    final tokens = NoraThemeTokens.of(context);
    final home = NoraHomeTokens.of(context);
    final ink = tokens.colors.textOnAccent;
    final scrim = tokens.colors.scrim;
    final chart = widget.chart;
    final sourceCode = chart.sourceCode ?? SourceCode(widget.source);
    final query = chartPreviewProvider(
      SongKey(sourceCode: sourceCode, remoteSongId: chart.id),
    );
    final previewTrack = chart.coverUrl == null
        ? ref.watch(query).value?.items.firstOrNull
        : null;
    final cover = chart.coverUrl != null
        ? catalogCover(
            ref,
            chart.coverUrl!,
            sourceCode,
            preferHighResolution: true,
          )
        : (previewTrack == null
              ? null
              : catalogTrackCover(
                  ref,
                  previewTrack,
                  preferHighResolution: true,
                ));

    const fallbackPalettes = [
      (Color(0xFF1D243B), Color(0xFF3E4B78)),
      (Color(0xFF2B1D2E), Color(0xFF6B3553)),
      (Color(0xFF172C2A), Color(0xFF2F635D)),
      (Color(0xFF2D231A), Color(0xFF6E4E32)),
    ];
    final (gradStart, gradEnd) =
        fallbackPalettes[widget.paletteIndex % fallbackPalettes.length];

    final posterRadius = BorderRadius.circular(tokens.space.lg);
    return Semantics(
      button: true,
      label: chart.title,
      child: ClipRRect(
        borderRadius: posterRadius,
        child: Stack(
          fit: StackFit.expand,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [gradStart, gradEnd],
                ),
              ),
            ),
            if (cover != null)
              ExcludeSemantics(
                child: FallbackImage(
                  image: cover,
                  placeholder: const SizedBox.shrink(),
                ),
              ),
            // 底部柔和深色渐变，确保任意亮色海报上的白色标题清晰可读。
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    scrim.withValues(alpha: 0.04),
                    scrim.withValues(alpha: 0.08),
                    scrim.withValues(alpha: 0.50),
                    scrim.withValues(alpha: 0.88),
                  ],
                  stops: const [0, 0.46, 0.74, 1],
                ),
              ),
            ),
            Material(
              type: MaterialType.transparency,
              child: InkWell(
                onTap: () =>
                    context.push(_playlistLocation(chart, widget.source)),
                child: Padding(
                  padding: EdgeInsets.all(tokens.space.md),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        spacing: tokens.space.xs,
                        children: [
                          Expanded(
                            child: Text(
                              chart.title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: tokens.typo.bodyStrong.copyWith(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w600,
                                height: 1.22,
                                color: ink,
                              ),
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
                                  dimension: tokens.heights.touchTarget,
                                  child: Align(
                                    alignment: AlignmentDirectional.bottomEnd,
                                    child: Material(
                                      color: ink.withValues(alpha: 0.94),
                                      elevation: 1.5,
                                      shadowColor: scrim.withValues(
                                        alpha: 0.30,
                                      ),
                                      shape: const CircleBorder(),
                                      child: SizedBox.square(
                                        dimension: 34,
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
                                                ? SizedBox.square(
                                                    key: const ValueKey(
                                                      'loading',
                                                    ),
                                                    dimension: 14,
                                                    child:
                                                        CircularProgressIndicator(
                                                          strokeWidth: 2,
                                                          color: scrim
                                                              .withValues(
                                                                alpha: 1,
                                                              ),
                                                        ),
                                                  )
                                                : NoraFloatingPlayIcon(
                                                    key: const ValueKey('play'),
                                                    size: tokens.heights.iconMd,
                                                    color: scrim.withValues(
                                                      alpha: 1,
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
