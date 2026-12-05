import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/designsystem/glass/glass_bottom_bar.dart';
import 'package:noramusic/designsystem/glass/nora_floating_chrome.dart';
import 'package:noramusic/designsystem/glass/nora_glass_app_bar.dart';
import 'package:noramusic/designsystem/skeleton/nora_skeleton.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/features/catalog/application/catalog_feed.dart';
import 'package:noramusic/features/catalog/application/catalog_playlist_categories.dart';
import 'package:noramusic/features/discover/application/discover_roaming.dart';
import 'package:noramusic/features/discover/presentation/discover_feed_sections.dart';
import 'package:noramusic/features/discover/presentation/discover_notifier.dart';
import 'package:noramusic/features/discover/presentation/playlist_categories.dart';
import 'package:noramusic/routing/route_pages.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// 发现页「推荐歌单」二级页：承载「热门 / 最新」切换、全部分类筛选与双列歌单网格。
class DiscoverPlaylistsPage extends ConsumerStatefulWidget {
  const DiscoverPlaylistsPage({
    super.key,
    this.initialCategory,
    this.initialCategorySource,
  });

  final String? initialCategory;
  final String? initialCategorySource;

  @override
  ConsumerState<DiscoverPlaylistsPage> createState() =>
      _DiscoverPlaylistsPageState();
}

class _DiscoverPlaylistsPageState extends ConsumerState<DiscoverPlaylistsPage> {
  late String _category = widget.initialCategory ?? '';
  late String? _categorySource = widget.initialCategorySource;
  CatalogSort _sort = CatalogSort.hot;

  @override
  void didUpdateWidget(covariant DiscoverPlaylistsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialCategory != oldWidget.initialCategory ||
        widget.initialCategorySource != oldWidget.initialCategorySource) {
      _category = widget.initialCategory ?? '';
      _categorySource = widget.initialCategorySource;
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = NoraThemeTokens.of(context);
    final home = NoraHomeTokens.of(context);
    final space = tokens.space;
    final feedSource = ref.watch(discoverSourceProvider);
    final supportsNewest = feedSource != SourceCode.qs.value;
    final category = (_categorySource == null || _categorySource == feedSource)
        ? _category
        : '';
    final query = recommendationsQuery(
      feedSource,
      supportsNewest ? _sort : CatalogSort.hot,
      category: category,
    );
    final state = ref.watch(catalogFeedProvider(query));
    final controller = ref.read(catalogFeedProvider(query).notifier);

    Future<void> refresh() async {
      final categories = ref
          .refresh(playlistCategoriesProvider(feedSource).future)
          .then<void>((_) {}, onError: (Object _) {});
      if (feedSource == 'all' && category.isNotEmpty) {
        await categories;
        if (mounted && ref.read(discoverSourceProvider) == feedSource) {
          await ref.read(catalogFeedProvider(query).notifier).refresh();
        }
      } else {
        await Future.wait([categories, controller.refresh()]);
      }
    }

    return Scaffold(
      backgroundColor: tokens.colors.canvas,
      body: ImmersiveGlassAppBar(
        header: NoraGlassToolbar(
          title: '推荐歌单',
          onBack: () => routeBack(context, '/discover'),
          trailing: !supportsNewest
              ? null
              : _DiscoverSortSegmentedPill(
                  value: _sort,
                  onChanged: (option) => setState(() => _sort = option),
                ),
        ),
        bodyBuilder: (topPadding) => LayoutBuilder(
          builder: (context, constraints) {
            final insets = NoraFloatingHeader.contentInsetsOf(
              context,
              viewportWidth: constraints.maxWidth,
            );
            final contentWidth = math.max(
              0.0,
              constraints.maxWidth - insets.horizontal,
            );
            final columns = contentWidth >= 520 ? 3 : 2;
            final coverSize =
                (contentWidth - home.gridGap * (columns - 1)) / columns;
            final itemExtent = DiscoverPlaylistCoverTile.tileHeight(
              context,
              coverSize,
            );
            return _DiscoverPagedScrollView(
              key: ValueKey(query),
              state: state,
              controller: controller,
              edgeOffset: topPadding,
              onRefresh: refresh,
              insets: insets,
              slivers: [
                SliverToBoxAdapter(
                  child: SizedBox(height: topPadding + space.xs),
                ),
                SliverToBoxAdapter(
                  child: PlaylistCategories(
                    key: ValueKey(feedSource),
                    source: feedSource,
                    padding: insets,
                    selected: category,
                    onSelected: (id) => setState(() {
                      _categorySource = feedSource;
                      _category = id;
                    }),
                  ),
                ),
                SliverToBoxAdapter(
                  child: SizedBox(height: home.sectionTitleGap),
                ),
                if (state.playlists.isEmpty && state.pageInfo?.hasMore != true)
                  SliverPadding(
                    padding: insets,
                    sliver: SliverToBoxAdapter(
                      child: state.loading
                          ? NoraSkeletonGroup(
                              label: '加载推荐歌单',
                              child: Wrap(
                                spacing: home.gridGap,
                                runSpacing: home.gridGap,
                                children: [
                                  for (var i = 0; i < columns * 3; i++)
                                    NoraSkeletonBox(
                                      width: coverSize,
                                      height: itemExtent,
                                      borderRadius: tokens.shape.rMd,
                                    ),
                                ],
                              ),
                            )
                          : DiscoverFeedMessage(
                              message: state.error?.message ?? '暂无推荐歌单',
                              onRetry: state.error?.retryable == true
                                  ? controller.retry
                                  : null,
                            ),
                    ),
                  )
                else
                  SliverPadding(
                    padding: insets,
                    sliver: SliverGrid.builder(
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: columns,
                        mainAxisSpacing: home.gridGap,
                        crossAxisSpacing: home.gridGap,
                        mainAxisExtent: itemExtent,
                      ),
                      itemCount: state.playlists.length,
                      itemBuilder: (context, index) =>
                          DiscoverPlaylistCoverTile(
                            key: ValueKey(
                              discoverPlaylistKey(
                                state.playlists[index],
                                feedSource,
                              ),
                            ),
                            playlist: state.playlists[index],
                            source: feedSource,
                            coverSize: coverSize,
                          ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// 发现页「排行榜」二级页：纯海报双列网格查看全部榜单。
class DiscoverChartsPage extends ConsumerWidget {
  const DiscoverChartsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = NoraThemeTokens.of(context);
    final home = NoraHomeTokens.of(context);
    final space = tokens.space;
    final feedSource = ref.watch(discoverSourceProvider);
    if (!ref.watch(discoverSupportsChartsProvider(feedSource))) {
      return Scaffold(
        backgroundColor: tokens.colors.canvas,
        body: ImmersiveGlassAppBar(
          header: NoraGlassToolbar(
            title: '排行榜',
            onBack: () => routeBack(context, '/discover'),
          ),
          bodyBuilder: (topPadding) => Padding(
            padding: EdgeInsets.only(top: topPadding + space.md),
            child: const DiscoverFeedMessage(message: '当前平台暂无排行榜'),
          ),
        ),
      );
    }
    final query = chartsQuery(feedSource, pageSize: 12);
    final state = ref.watch(catalogFeedProvider(query));
    final controller = ref.read(catalogFeedProvider(query).notifier);

    Future<void> refresh() async {
      ref.invalidate(chartPreviewProvider);
      await controller.refresh();
    }

    return Scaffold(
      backgroundColor: tokens.colors.canvas,
      body: ImmersiveGlassAppBar(
        header: NoraGlassToolbar(
          title: '排行榜',
          onBack: () => routeBack(context, '/discover'),
        ),
        bodyBuilder: (topPadding) => LayoutBuilder(
          builder: (context, constraints) {
            final insets = NoraFloatingHeader.contentInsetsOf(
              context,
              viewportWidth: constraints.maxWidth,
            );
            final contentWidth = math.max(
              0.0,
              constraints.maxWidth - insets.horizontal,
            );
            final columns = contentWidth >= 520 ? 3 : 2;
            final cardWidth =
                (contentWidth - home.gridGap * (columns - 1)) / columns;
            final cardHeight =
                cardWidth / DiscoverChartsSliver.posterAspectRatio;
            return _DiscoverPagedScrollView(
              key: ValueKey(query),
              state: state,
              controller: controller,
              edgeOffset: topPadding,
              onRefresh: refresh,
              insets: insets,
              slivers: [
                SliverToBoxAdapter(
                  child: SizedBox(height: topPadding + space.sm),
                ),
                if (state.playlists.isEmpty && state.pageInfo?.hasMore != true)
                  SliverPadding(
                    padding: insets,
                    sliver: SliverToBoxAdapter(
                      child: state.loading
                          ? NoraSkeletonGroup(
                              label: '加载排行榜',
                              child: Wrap(
                                spacing: home.gridGap,
                                runSpacing: home.gridGap,
                                children: [
                                  for (var i = 0; i < columns * 3; i++)
                                    NoraSkeletonBox(
                                      width: cardWidth,
                                      height: cardHeight,
                                      borderRadius: home.cardRadius,
                                    ),
                                ],
                              ),
                            )
                          : DiscoverFeedMessage(
                              message: state.error?.message ?? '暂无排行榜',
                              onRetry: state.error?.retryable == true
                                  ? controller.retry
                                  : null,
                            ),
                    ),
                  )
                else
                  SliverPadding(
                    padding: insets,
                    sliver: SliverGrid.builder(
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: columns,
                        mainAxisSpacing: home.gridGap,
                        crossAxisSpacing: home.gridGap,
                        childAspectRatio:
                            DiscoverChartsSliver.posterAspectRatio,
                      ),
                      itemCount: state.playlists.length,
                      itemBuilder: (context, index) => DiscoverChartPosterCard(
                        key: ValueKey(
                          discoverPlaylistKey(
                            state.playlists[index],
                            feedSource,
                          ),
                        ),
                        chart: state.playlists[index],
                        source: feedSource,
                        paletteIndex: index,
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _DiscoverPagedScrollView extends StatefulWidget {
  const _DiscoverPagedScrollView({
    required super.key,
    required this.state,
    required this.controller,
    required this.edgeOffset,
    required this.onRefresh,
    required this.insets,
    required this.slivers,
  });

  final CatalogFeedState state;
  final CatalogFeedController controller;
  final double edgeOffset;
  final RefreshCallback onRefresh;
  final EdgeInsets insets;
  final List<Widget> slivers;

  @override
  State<_DiscoverPagedScrollView> createState() =>
      _DiscoverPagedScrollViewState();
}

class _DiscoverPagedScrollViewState extends State<_DiscoverPagedScrollView> {
  static const _prefetchDistance = 240.0;

  late final _scrollController = ScrollController(keepScrollOffset: false)
    ..addListener(_onScroll);
  bool _isVisible = false;
  bool _prefetchScheduled = false;

  bool get _canPrefetch =>
      _isVisible &&
      !widget.state.loading &&
      widget.state.error == null &&
      widget.state.pageInfo?.hasMore == true;

  bool get _nearEnd {
    if (!_scrollController.hasClients) return false;
    final position = _scrollController.position;
    return position.hasContentDimensions &&
        position.extentAfter <= _prefetchDistance;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _isVisible =
        TickerMode.valuesOf(context).enabled &&
        ModalRoute.isCurrentOf(context) != false;
    _schedulePrefetch();
  }

  @override
  void didUpdateWidget(covariant _DiscoverPagedScrollView oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 追加内容可能只填满已有的最后一行，滚动范围没变也需要重新检查。
    if (widget.state != oldWidget.state) _schedulePrefetch();
  }

  void _onScroll() {
    if (_nearEnd) _schedulePrefetch();
  }

  void _schedulePrefetch() {
    if (_prefetchScheduled || !_canPrefetch) return;
    _prefetchScheduled = true;
    final binding = WidgetsBinding.instance;
    binding.addPostFrameCallback((_) {
      _prefetchScheduled = false;
      if (mounted && _canPrefetch && _nearEnd) {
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
    return RefreshIndicator(
      edgeOffset: widget.edgeOffset,
      onRefresh: widget.onRefresh,
      child: NotificationListener<ScrollMetricsNotification>(
        onNotification: (notification) {
          if (notification.depth == 0 &&
              notification.metrics.axis == Axis.vertical) {
            _schedulePrefetch();
          }
          return false;
        },
        child: CustomScrollView(
          controller: _scrollController,
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            ...widget.slivers,
            // 页尾哨兵在空闲和加载完成时折叠，底栏留白计入剩余滚动距离。
            SliverPadding(
              padding: widget.insets,
              sliver: SliverToBoxAdapter(child: _buildFooter(context)),
            ),
            const NoraFloatingDockSpacer(),
          ],
        ),
      ),
    );
  }

  Widget _buildFooter(BuildContext context) {
    final state = widget.state;
    final tokens = NoraThemeTokens.of(context);
    final color = tokens.colors.textSecondary;
    final style = tokens.typo.caption.copyWith(color: color);
    if (state.loadingMore) {
      return Padding(
        padding: EdgeInsets.only(top: tokens.space.md),
        child: Semantics(
          liveRegion: true,
          child: Center(
            child: Wrap(
              spacing: tokens.space.sm,
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (!MediaQuery.disableAnimationsOf(context))
                  SizedBox.square(
                    dimension: tokens.heights.iconSm,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: color,
                    ),
                  ),
                Text('正在加载...', style: style),
              ],
            ),
          ),
        ),
      );
    }
    final error = state.error;
    if (state.pageInfo == null || error == null) return const SizedBox.shrink();

    return Padding(
      padding: EdgeInsets.only(top: tokens.space.md),
      child: Center(
        child: error.retryable
            ? TextButton(
                onPressed: widget.controller.retry,
                style: TextButton.styleFrom(
                  foregroundColor: color,
                  textStyle: style,
                  minimumSize: Size(0, tokens.heights.touchTarget),
                ),
                child: const Text('加载失败，轻触重试', textAlign: TextAlign.center),
              )
            : Text(error.message, style: style, textAlign: TextAlign.center),
      ),
    );
  }
}

class _DiscoverSortSegmentedPill extends StatelessWidget {
  const _DiscoverSortSegmentedPill({
    required this.value,
    required this.onChanged,
  });

  final CatalogSort value;
  final ValueChanged<CatalogSort> onChanged;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraThemeTokens.of(context);
    final home = NoraHomeTokens.of(context);
    final colors = tokens.colors;
    final dark = tokens.brightness == Brightness.dark;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surfaceVariant,
        borderRadius: home.pillRadius,
        border: Border.fromBorderSide(home.cardBorder),
      ),
      child: Padding(
        padding: const EdgeInsets.all(2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (option, label) in const [
              (CatalogSort.hot, '热门'),
              (CatalogSort.newItems, '最新'),
            ])
              Semantics(
                button: true,
                selected: value == option,
                label: label,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onChanged(option),
                  child: AnimatedContainer(
                    duration: MediaQuery.disableAnimationsOf(context)
                        ? Duration.zero
                        : tokens.motion.fast,
                    curve: Curves.easeOutCubic,
                    padding: EdgeInsets.symmetric(
                      horizontal: tokens.space.sm + 2,
                      vertical: tokens.space.xs + 1,
                    ),
                    decoration: BoxDecoration(
                      color: value == option
                          ? colors.surface
                          : Colors.transparent,
                      borderRadius: home.pillRadius,
                      boxShadow: value == option && !dark
                          ? [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.06),
                                blurRadius: 4,
                                offset: const Offset(0, 1),
                              ),
                            ]
                          : null,
                    ),
                    child: Text(
                      label,
                      style: tokens.typo.caption.copyWith(
                        height: 1.15,
                        fontWeight: value == option
                            ? FontWeight.w600
                            : FontWeight.w500,
                        color: value == option
                            ? colors.textPrimary
                            : colors.textSecondary,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
