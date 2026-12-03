import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/designsystem/glass/nora_floating_chrome.dart';
import 'package:noramusic/designsystem/glass/nora_glass_app_bar.dart';
import 'package:noramusic/designsystem/skeleton/nora_skeleton.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/features/catalog/application/catalog_feed.dart';
import 'package:noramusic/features/discover/presentation/discover_feed_sections.dart';
import 'package:noramusic/features/discover/presentation/discover_notifier.dart';
import 'package:noramusic/features/discover/presentation/playlist_categories.dart';
import 'package:noramusic/features/settings/presentation/settings_state.dart';
import 'package:noramusic/routing/route_pages.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// 发现页「推荐歌单」二级页：承载「热门 / 最新」切换、全部分类筛选与双列歌单网格。
class DiscoverPlaylistsPage extends ConsumerStatefulWidget {
  const DiscoverPlaylistsPage({super.key});

  @override
  ConsumerState<DiscoverPlaylistsPage> createState() =>
      _DiscoverPlaylistsPageState();
}

class _DiscoverPlaylistsPageState extends ConsumerState<DiscoverPlaylistsPage> {
  String _category = '';
  String? _categorySource;
  CatalogSort _sort = CatalogSort.hot;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraThemeTokens.of(context);
    final home = NoraHomeTokens.of(context);
    final space = tokens.space;
    final source = ref.watch(discoverSourceProvider);
    final defaultPlatform = ref.watch(
      settingsProvider.select((settings) => settings.defaultPlatform),
    );
    final feedSource = discoveryCatalogSource(source, defaultPlatform);
    final category = _categorySource == feedSource ? _category : '';
    final query = recommendationsQuery(
      feedSource,
      _sort,
      category: category,
    );
    final state = ref.watch(catalogFeedProvider(query));
    final controller = ref.read(catalogFeedProvider(query).notifier);

    Future<void> refresh() => Future.wait([
      ref.read(playlistCategoriesProvider(feedSource).notifier).refresh(),
      controller.refresh(),
    ]);

    return Scaffold(
      backgroundColor: tokens.colors.canvas,
      body: ImmersiveGlassAppBar(
        header: NoraGlassToolbar(
          title: '推荐歌单',
          onBack: () => routeBack(context, '/discover'),
          trailing: _DiscoverSortSegmentedPill(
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
            final bottomPadding =
                MediaQuery.paddingOf(context).bottom + space.lg;

            return RefreshIndicator(
              edgeOffset: topPadding,
              onRefresh: refresh,
              child: CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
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
                  if (state.playlists.isEmpty)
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
                  else ...[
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
                              playlist: state.playlists[index],
                              source: feedSource,
                              coverSize: coverSize,
                            ),
                      ),
                    ),
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: EdgeInsets.only(top: space.md),
                        child: Center(
                          child: DiscoverFeedPageAction(
                            state: state,
                            controller: controller,
                          ),
                        ),
                      ),
                    ),
                  ],
                  SliverToBoxAdapter(child: SizedBox(height: bottomPadding)),
                ],
              ),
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
    final source = ref.watch(discoverSourceProvider);
    final defaultPlatform = ref.watch(
      settingsProvider.select((settings) => settings.defaultPlatform),
    );
    final feedSource = discoveryCatalogSource(source, defaultPlatform);
    final query = chartsQuery(feedSource);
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
            final bottomPadding =
                MediaQuery.paddingOf(context).bottom + space.lg;

            return RefreshIndicator(
              edgeOffset: topPadding,
              onRefresh: refresh,
              child: CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  SliverToBoxAdapter(
                    child: SizedBox(height: topPadding + space.sm),
                  ),
                  if (state.playlists.isEmpty)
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
                  else ...[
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
                        itemBuilder: (context, index) =>
                            DiscoverChartPosterCard(
                              chart: state.playlists[index],
                              source: feedSource,
                              paletteIndex: index,
                            ),
                      ),
                    ),
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: EdgeInsets.only(top: space.md),
                        child: Center(
                          child: DiscoverFeedPageAction(
                            state: state,
                            controller: controller,
                          ),
                        ),
                      ),
                    ),
                  ],
                  SliverToBoxAdapter(child: SizedBox(height: bottomPadding)),
                ],
              ),
            );
          },
        ),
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
