import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/designsystem/cover_image.dart';
import 'package:noramusic/designsystem/fallback_image.dart';
import 'package:noramusic/designsystem/glass/nora_floating_chrome.dart';
import 'package:noramusic/designsystem/skeleton/nora_skeleton.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/features/catalog/application/catalog_feed.dart';
import 'package:noramusic/features/catalog/presentation/catalog_artwork.dart';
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
    required this.retry,
    required this.startingPlaylist,
    required this.onPlay,
  });

  final CatalogFeedState state;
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
    final playlists = widget.state.playlists.take(3).toList();
    if (playlists.isEmpty &&
        !widget.state.loading &&
        widget.state.error == null) {
      return const SizedBox.shrink();
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final height = (constraints.maxWidth * 0.54).clamp(176.0, 258.0);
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
                : _FeedMessage(
                    message: widget.state.error!.message,
                    onRetry: widget.state.error!.retryable
                        ? widget.retry
                        : null,
                  ),
          );
        }
        return SizedBox(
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
                    return _SpotlightCard(
                      playlist: playlist,
                      playingBusy: widget.startingPlaylist == playlist,
                      onPlay: widget.startingPlaylist == null
                          ? () => widget.onPlay(playlist)
                          : null,
                    );
                  },
                ),
                if (playlists.length > 1)
                  PositionedDirectional(
                    top: tokens.space.lg + tokens.space.xs,
                    end: tokens.space.lg,
                    child: IgnorePointer(
                      child: Semantics(
                        label: '精选歌单 ${_page + 1} / ${playlists.length}',
                        liveRegion: true,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: tokens.colors.scrim.withValues(alpha: 0.42),
                            borderRadius: home.pillRadius,
                          ),
                          child: Padding(
                            padding: EdgeInsets.symmetric(
                              horizontal: tokens.space.sm,
                              vertical: tokens.space.xs + 1,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                for (
                                  var index = 0;
                                  index < playlists.length;
                                  index++
                                )
                                  AnimatedContainer(
                                    duration:
                                        MediaQuery.disableAnimationsOf(context)
                                        ? Duration.zero
                                        : tokens.motion.fast,
                                    curve: Curves.easeOutCubic,
                                    margin: EdgeInsets.symmetric(
                                      horizontal: tokens.space.xxs,
                                    ),
                                    width: index == _page
                                        ? tokens.space.md + 2
                                        : tokens.space.xs + 1,
                                    height: tokens.space.xs + 1,
                                    decoration: BoxDecoration(
                                      color: index == _page
                                          ? tokens.colors.textOnAccent
                                          : tokens.colors.textOnAccent
                                                .withValues(alpha: 0.45),
                                      borderRadius: home.pillRadius,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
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
        );
      },
    );
  }
}

class _SpotlightCard extends ConsumerWidget {
  const _SpotlightCard({
    required this.playlist,
    required this.playingBusy,
    required this.onPlay,
  });

  final Playlist playlist;
  final bool playingBusy;
  final VoidCallback? onPlay;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = NoraThemeTokens.of(context);
    final home = NoraHomeTokens.of(context);
    final image = playlist.coverUrl;
    // The artwork blends into a dark backing in either theme, keeping both
    // labels legible even on bright covers.
    final ink = tokens.colors.textOnAccent;
    final scrim = tokens.colors.scrim;
    return ColoredBox(
      color: scrim.withValues(alpha: 1),
      child: Stack(
        fit: StackFit.expand,
        children: [
          ExcludeSemantics(
            child: FallbackImage(
              image: image == null
                  ? null
                  : catalogCover(ref, image, playlist.sourceCode),
              placeholder: Icon(
                Icons.library_music_outlined,
                color: ink.withValues(alpha: 0.65),
                size: tokens.heights.iconLg * 2,
              ),
            ),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  scrim.withValues(alpha: 0.68),
                  scrim.withValues(alpha: 0.10),
                  scrim.withValues(alpha: 0.36),
                  scrim.withValues(alpha: 0.90),
                ],
                stops: const [0, 0.36, 0.64, 1],
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.all(tokens.space.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: scrim.withValues(alpha: 0.52),
                    borderRadius: home.pillRadius,
                    border: Border.all(
                      color: ink.withValues(alpha: 0.22),
                      width: 0.8,
                    ),
                  ),
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: tokens.space.sm + 2,
                      vertical: tokens.space.xs,
                    ),
                    child: Text(
                      '精选歌单',
                      maxLines: 1,
                      style: tokens.typo.label.copyWith(
                        color: ink,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  spacing: tokens.space.md,
                  children: [
                    Expanded(
                      child: Text(
                        playlist.title,
                        overflow: TextOverflow.ellipsis,
                        maxLines: 2,
                        style: tokens.typo.title.copyWith(
                          color: ink,
                          height: 1.24,
                        ),
                      ),
                    ),
                    Material(
                      color: ink,
                      shape: const CircleBorder(),
                      child: IconButton(
                        tooltip: '播放 ${playlist.title}',
                        onPressed: onPlay,
                        color: scrim.withValues(alpha: 1),
                        padding: EdgeInsets.zero,
                        constraints: BoxConstraints.tightFor(
                          width: tokens.heights.touchTarget,
                          height: tokens.heights.touchTarget,
                        ),
                        icon: playingBusy
                            ? SizedBox.square(
                                dimension: tokens.heights.iconSm,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: scrim.withValues(alpha: 1),
                                ),
                              )
                            : NoraFloatingPlayIcon(
                                size: tokens.heights.iconLg,
                              ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class DiscoverPlaylistRail extends StatelessWidget {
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

  List<Playlist> _visiblePlaylists() {
    final seen = <String>{};
    final deduped = <Playlist>[];
    for (final playlist in state.playlists) {
      if (excludedIds.contains(playlist.id)) continue;
      if (seen.add(playlist.id)) deduped.add(playlist);
    }
    if (deduped.isNotEmpty) return deduped;
    final fallbackSeen = <String>{};
    return [
      for (final playlist in state.playlists)
        if (fallbackSeen.add(playlist.id)) playlist,
    ];
  }

  @override
  Widget build(BuildContext context) {
    final tokens = NoraThemeTokens.of(context);
    final home = NoraHomeTokens.of(context);
    final space = tokens.space;
    final artworkLabelGap = space.sm;
    final titleHeight = _lineHeight(
      context,
      tokens.typo.bodyStrong,
    ).ceilToDouble();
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
        final tileHeight = coverSize + artworkLabelGap + titleHeight + space.xs;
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
                                Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  spacing: artworkLabelGap,
                                  children: [
                                    NoraSkeletonBox(
                                      width: coverSize,
                                      height: coverSize,
                                      borderRadius: home.innerRadius,
                                    ),
                                    NoraSkeletonBox(
                                      width: coverSize * 0.75,
                                      height: titleHeight,
                                    ),
                                  ],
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
                  child: _FeedMessage(
                    message: state.error?.message ?? '暂无推荐歌单',
                    onRetry: state.error?.retryable == true
                        ? controller.retry
                        : null,
                  ),
                );
        }
        final showAction =
            state.loading ||
            state.pageInfo?.hasMore == true ||
            state.error?.retryable == true;
        return SizedBox(
          height: tileHeight,
          child: ListView.separated(
            padding: padding,
            primary: false,
            scrollDirection: Axis.horizontal,
            itemCount: playlists.length + (showAction ? 1 : 0),
            separatorBuilder: (_, _) => SizedBox(width: home.gridGap),
            itemBuilder: (context, index) {
              if (index == playlists.length) {
                return SizedBox(
                  width: coverSize,
                  child: Center(
                    child: _FeedPageAction(
                      state: state,
                      controller: controller,
                    ),
                  ),
                );
              }
              return _PlaylistCoverTile(
                playlist: playlists[index],
                source: source,
                coverSize: coverSize,
              );
            },
          ),
        );
      },
    );
  }
}

class _PlaylistCoverTile extends ConsumerWidget {
  const _PlaylistCoverTile({
    required this.playlist,
    required this.source,
    required this.coverSize,
  });

  final Playlist playlist;
  final String source;
  final double coverSize;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = NoraThemeTokens.of(context);
    final home = NoraHomeTokens.of(context);
    final image = playlist.coverUrl;
    final sourceCode = playlist.sourceCode ?? SourceCode(source);
    return Semantics(
      button: true,
      child: InkWell(
        onTap: () => context.push(_playlistLocation(playlist, source)),
        borderRadius: home.innerRadius,
        child: SizedBox(
          width: coverSize,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ExcludeSemantics(
                child: DecoratedBox(
                  position: DecorationPosition.foreground,
                  decoration: BoxDecoration(
                    borderRadius: home.innerRadius,
                    border: Border.fromBorderSide(home.cardBorder),
                  ),
                  child: CoverImage(
                    semanticLabel: '',
                    size: coverSize,
                    borderRadius: home.innerRadius,
                    image: image == null
                        ? null
                        : catalogCover(ref, image, sourceCode),
                  ),
                ),
              ),
              SizedBox(height: tokens.space.sm),
              Text(
                playlist.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: tokens.typo.bodyStrong.copyWith(
                  color: tokens.colors.textPrimary,
                ),
              ),
            ],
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
    required this.expanded,
    required this.source,
    required this.padding,
  });

  final CatalogFeedState state;
  final CatalogFeedController controller;
  final bool expanded;
  final String source;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraThemeTokens.of(context);
    final home = NoraHomeTokens.of(context);
    final space = tokens.space;
    final height =
        _chartRowHeight(context, tokens) * 3 +
        _chartHeaderHeight(context, tokens) +
        space.sm;
    final charts = state.playlists;
    if (charts.isEmpty) {
      return SliverPadding(
        padding: padding,
        sliver: SliverToBoxAdapter(
          child: state.loading
              ? NoraSkeletonGroup(
                  label: '加载排行榜',
                  child: NoraSkeletonBox(
                    height: height,
                    borderRadius: home.cardRadius,
                  ),
                )
              : _FeedMessage(
                  message: state.error?.message ?? '暂无排行榜',
                  onRetry: state.error?.retryable == true
                      ? controller.retry
                      : null,
                ),
        ),
      );
    }
    if (expanded) {
      return SliverPadding(
        padding: padding,
        sliver: SliverList.separated(
          itemCount: charts.length + 1,
          separatorBuilder: (_, _) => SizedBox(height: home.gridGap),
          itemBuilder: (context, index) {
            if (index == charts.length) {
              return Center(
                child: _FeedPageAction(state: state, controller: controller),
              );
            }
            return _ChartCard(chart: charts[index], source: source);
          },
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
          // 单卡约占 80%，右侧第 2 张榜单可完整露出标题前缀与缩略图。
          final width = ((viewportFromStart - home.gridGap) * 0.80).clamp(
            248.0,
            316.0,
          );
          return SizedBox(
            height: height,
            child: ListView.separated(
              primary: false,
              padding: padding,
              scrollDirection: Axis.horizontal,
              itemCount: math.min(3, charts.length),
              separatorBuilder: (_, _) => SizedBox(width: home.gridGap),
              itemBuilder: (context, index) => SizedBox(
                width: width,
                child: _ChartCard(chart: charts[index], source: source),
              ),
            ),
          );
        },
      ),
    );
  }
}

double _chartHeaderHeight(BuildContext context, NoraThemeTokens tokens) =>
    math.max(
      tokens.heights.touchTarget,
      _lineHeight(context, tokens.typo.heading) + tokens.space.md,
    );

double _chartRowHeight(BuildContext context, NoraThemeTokens tokens) =>
    math.max(
      54.0,
      _lineHeight(context, tokens.typo.body) +
          _lineHeight(context, tokens.typo.label) +
          tokens.space.md,
    );

class _ChartCard extends ConsumerWidget {
  const _ChartCard({required this.chart, required this.source});

  final Playlist chart;
  final String source;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = NoraThemeTokens.of(context);
    final home = NoraHomeTokens.of(context);
    final space = tokens.space;
    final rankWidth = tokens.heights.iconMd + space.xs;
    final thumbnailSize = 40.0;
    final rowInsets = EdgeInsets.symmetric(horizontal: space.lg);
    final query = chartPreviewProvider(
      SongKey(
        sourceCode: chart.sourceCode ?? SourceCode(source),
        remoteSongId: chart.id,
      ),
    );
    final result = ref.watch(query);
    final tracks = result.value?.items.take(3).toList() ?? [];
    final rowHeight = _chartRowHeight(context, tokens);
    final playingKey = ref.watch(
      playerProvider.select(
        (state) => state.isPlaying ? state.currentTrack?.track.key : null,
      ),
    );
    final rankColors = [
      tokens.colors.rankFirst,
      tokens.colors.rankSecond,
      tokens.colors.rankThird,
    ];
    return Material(
      color: tokens.colors.surface,
      shape: RoundedRectangleBorder(
        side: home.cardBorder,
        borderRadius: home.cardRadius,
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            height: _chartHeaderHeight(context, tokens),
            child: InkWell(
              onTap: () => context.push(_playlistLocation(chart, source)),
              child: Padding(
                padding: rowInsets,
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        chart.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: tokens.typo.heading.copyWith(
                          color: tokens.colors.textPrimary,
                        ),
                      ),
                    ),
                    SizedBox(width: space.xs),
                    Icon(
                      Icons.chevron_right_rounded,
                      size: tokens.heights.iconMd,
                      color: tokens.colors.textSecondary,
                      applyTextScaling: false,
                    ),
                  ],
                ),
              ),
            ),
          ),
          SizedBox(
            height: rowHeight * 3,
            child: tracks.isEmpty
                ? Center(
                    child: result.isLoading
                        ? NoraSkeletonGroup(
                            label: '加载榜单预览',
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                              children: [
                                for (var i = 0; i < 3; i++)
                                  NoraSkeletonBox(
                                    width: tokens.heights.rowCompact * 2,
                                    height: space.md,
                                  ),
                              ],
                            ),
                          )
                        : _FeedMessage(
                            message: result.hasError ? '预览加载失败' : '暂无曲目',
                            onRetry: result.hasError
                                ? () => ref.invalidate(query)
                                : null,
                          ),
                  )
                : Column(
                    children: [
                      for (final (index, track) in tracks.indexed)
                        SizedBox(
                          height: rowHeight,
                          child: InkWell(
                            onTap: () => ref
                                .read(playerProvider.notifier)
                                .playCatalogTrack(track),
                            child: Padding(
                              padding: rowInsets,
                              child: Row(
                                children: [
                                  SizedBox(
                                    width: rankWidth,
                                    child: Text(
                                      '${index + 1}',
                                      textAlign: TextAlign.start,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: tokens.typo.numeric.copyWith(
                                        color: index < rankColors.length
                                            ? rankColors[index]
                                            : tokens.colors.textSecondary,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                  ExcludeSemantics(
                                    child: CoverImage(
                                      semanticLabel: '',
                                      size: thumbnailSize,
                                      image: catalogTrackCover(
                                        ref,
                                        track,
                                        preferResolved: false,
                                      ),
                                      borderRadius: home.innerRadius,
                                    ),
                                  ),
                                  SizedBox(width: space.sm + 2),
                                  Expanded(
                                    child: Column(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          track.title,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style:
                                              (playingKey == track.key
                                                      ? tokens.typo.bodyStrong
                                                      : tokens.typo.body)
                                                  .copyWith(
                                                    color: playingKey ==
                                                            track.key
                                                        ? tokens
                                                              .colors
                                                              .currentPlaying
                                                        : tokens
                                                              .colors
                                                              .textPrimary,
                                                  ),
                                        ),
                                        if (track.artists.isNotEmpty) ...[
                                          SizedBox(height: space.xxs),
                                          Text(
                                            track.artists
                                                .map((artist) => artist.name)
                                                .join(' / '),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: tokens.typo.label.copyWith(
                                              color:
                                                  tokens.colors.textSecondary,
                                              fontWeight: FontWeight.w500,
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                  if (playingKey == track.key) ...[
                                    SizedBox(width: space.xs),
                                    Icon(
                                      Icons.equalizer_rounded,
                                      size: tokens.heights.iconMd,
                                      color: tokens.colors.currentPlaying,
                                      semanticLabel: '正在播放',
                                      applyTextScaling: false,
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
          ),
          SizedBox(height: space.sm),
        ],
      ),
    );
  }
}

class _FeedMessage extends StatelessWidget {
  const _FeedMessage({required this.message, this.onRetry});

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

class _FeedPageAction extends StatelessWidget {
  const _FeedPageAction({required this.state, required this.controller});

  final CatalogFeedState state;
  final CatalogFeedController controller;

  @override
  Widget build(BuildContext context) {
    if (state.loading) {
      final tokens = NoraThemeTokens.of(context);
      return SizedBox.square(
        dimension: tokens.heights.iconMd,
        child: const CircularProgressIndicator(strokeWidth: 2),
      );
    }
    if (state.error case final error?) {
      return _FeedMessage(
        message: error.message,
        onRetry: error.retryable ? controller.retry : null,
      );
    }
    if (state.pageInfo?.hasMore == true) {
      return TextButton(
        onPressed: controller.loadMore,
        child: const Text('加载更多'),
      );
    }
    return const SizedBox.shrink();
  }
}
