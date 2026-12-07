import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/designsystem/glass/glass_bottom_bar.dart';
import 'package:noramusic/designsystem/glass/nora_floating_chrome.dart';
import 'package:noramusic/designsystem/nora_sheet.dart';
import 'package:noramusic/designsystem/source_chip.dart';
import 'package:noramusic/designsystem/source_picker_sheet.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/features/agent/application/agent_settings.dart';
import 'package:noramusic/features/catalog/application/catalog_feed.dart';
import 'package:noramusic/features/catalog/application/catalog_playlist_categories.dart';
import 'package:noramusic/features/catalog/application/catalog_search.dart';
import 'package:noramusic/features/discover/application/discover_roaming.dart';
import 'package:noramusic/features/discover/presentation/discover_category_roam.dart';
import 'package:noramusic/features/discover/presentation/discover_feed_sections.dart';
import 'package:noramusic/features/discover/presentation/discover_notifier.dart';
import 'package:noramusic/features/discover/presentation/discover_roaming_card.dart';
import 'package:noramusic/routing/route_ids.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

class DiscoverPage extends ConsumerStatefulWidget {
  const DiscoverPage({super.key});

  @override
  ConsumerState<DiscoverPage> createState() => _DiscoverPageState();
}

class _DiscoverPageState extends ConsumerState<DiscoverPage> {
  static const _categoryBatchSize = 6;
  static const _loadMoreThreshold = 200.0;

  int _visibleCategoryCount = _categoryBatchSize;
  bool _loadingMoreCategories = false;
  String? _lastFeedSource;
  Timer? _batchTimer;

  @override
  void dispose() {
    _batchTimer?.cancel();
    super.dispose();
  }

  void _triggerLoadMoreCategories(int totalCount) {
    if (_loadingMoreCategories || _visibleCategoryCount >= totalCount) return;
    setState(() => _loadingMoreCategories = true);
    _batchTimer?.cancel();
    _batchTimer = Timer(const Duration(milliseconds: 180), () {
      if (!mounted) return;
      setState(() {
        _visibleCategoryCount = math.min(
          totalCount,
          _visibleCategoryCount + _categoryBatchSize,
        );
        _loadingMoreCategories = false;
      });
    });
  }

  Future<void> _showAiRadioSheet(BuildContext context, String source) async {
    final tokens = NoraThemeTokens.of(context);
    final home = NoraHomeTokens.of(context);
    final colors = tokens.colors;
    final isDark = tokens.brightness == Brightness.dark;
    HapticFeedback.lightImpact();

    await showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      useSafeArea: true,
      backgroundColor: colors.surface,
      barrierColor: noraGlassBarrierColor(tokens),
      sheetAnimationStyle: noraSheetAnimationStyle(context),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(tokens.shape.lg),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      builder: (sheetContext) {
        const presets = [
          ('深夜独处', '温柔慢调 · 沉浸治愈', '深夜治愈'),
          ('通勤提神', '轻快节拍 · 唤醒活力', '轻快流行'),
          ('国风书卷', '古韵丝竹 · 雅致清音', '国风'),
          ('专注白噪', '纯音乐 · 轻盈无打扰', '轻音乐'),
        ];
        return Padding(
          padding: EdgeInsets.fromLTRB(
            home.pageHorizontal,
            tokens.space.md,
            home.pageHorizontal,
            tokens.space.lg + MediaQuery.viewPaddingOf(sheetContext).bottom,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: colors.textTertiary.withValues(alpha: 0.35),
                    borderRadius: home.pillRadius,
                  ),
                  child: const SizedBox(width: 36, height: 4),
                ),
              ),
              SizedBox(height: tokens.space.md),
              Row(
                children: [
                  Icon(
                    Icons.auto_awesome_rounded,
                    size: 18,
                    color: colors.accent,
                  ),
                  SizedBox(width: tokens.space.xs + 2),
                  Text('AI 灵感电台', style: home.sectionTitleStyle),
                  const Spacer(),
                  Tooltip(
                    message: '关闭',
                    child: Material(
                      color: colors.surfaceVariant,
                      shape: CircleBorder(side: home.cardBorder),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: () => Navigator.pop(sheetContext),
                        child: SizedBox.square(
                          dimension: 32,
                          child: Icon(
                            Icons.close_rounded,
                            size: tokens.heights.iconSm + 2,
                            color: colors.textSecondary,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              SizedBox(height: tokens.space.xs),
              Text(
                '选一种此刻的氛围，或进入 AI 音乐助手自由点歌',
                style: tokens.typo.caption.copyWith(
                  color: colors.textSecondary,
                ),
              ),
              SizedBox(height: tokens.space.md),
              GridView.count(
                shrinkWrap: true,
                primary: false,
                physics: const NeverScrollableScrollPhysics(),
                crossAxisCount: 2,
                mainAxisSpacing: tokens.space.sm,
                crossAxisSpacing: tokens.space.sm,
                childAspectRatio: 2.35,
                children: [
                  for (final (title, desc, query) in presets)
                    Material(
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.06)
                          : colors.surfaceVariant,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                        side: home.cardBorder,
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: () {
                          Navigator.pop(sheetContext);
                          context.push(
                            RouteIds.search(query, sourceCode: source),
                          );
                        },
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: tokens.typo.bodyStrong.copyWith(
                                  fontSize: 13.5,
                                  color: colors.textPrimary,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                desc,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: tokens.typo.caption.copyWith(
                                  fontSize: 11,
                                  color: colors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              SizedBox(height: tokens.space.md),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: colors.accent,
                    foregroundColor: colors.textOnAccent,
                    minimumSize: const Size.fromHeight(44),
                    shape: const StadiumBorder(),
                  ),
                  icon: const Icon(Icons.auto_awesome_rounded, size: 18),
                  label: const Text('进入 AI 音乐助手'),
                  onPressed: () {
                    Navigator.pop(sheetContext);
                    context.push('/agent');
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = NoraThemeTokens.of(context);
    final agentEnabled = ref.watch(
      agentSettingsProvider.select((s) => s.settings.enabled),
    );
    final feedSource = ref.watch(discoverSourceProvider);
    if (_lastFeedSource != feedSource) {
      _lastFeedSource = feedSource;
      _visibleCategoryCount = _categoryBatchSize;
      _loadingMoreCategories = false;
      _batchTimer?.cancel();
    }

    final spotlightQuery = recommendationsQuery(
      feedSource,
      CatalogSort.hot,
      maxPages: 3,
    );
    final chartQuery = ref.watch(discoverSupportsChartsProvider(feedSource))
        ? chartsQuery(feedSource)
        : null;
    // Keep the feed queries live while their sections move offscreen.
    final spotlight = ref.watch(catalogFeedProvider(spotlightQuery));
    final charts = chartQuery == null
        ? null
        : ref.watch(catalogFeedProvider(chartQuery));
    final categoriesState = ref.watch(playlistCategoriesProvider(feedSource));
    final roamCategories = orderedRoamCategories(categoriesState.value ?? []);
    final categoryError = categoriesState.error;
    final shownCategories = math.min(
      _visibleCategoryCount,
      roamCategories.length,
    );
    final home = NoraHomeTokens.of(context);

    Future<void> refresh() async {
      if (chartQuery != null) ref.invalidate(chartPreviewProvider);
      await Future.wait([
        for (final query in {spotlightQuery, ?chartQuery})
          ref.read(catalogFeedProvider(query).notifier).refresh(),
        ref
            .refresh(playlistCategoriesProvider(feedSource).future)
            .then<void>((_) {}, onError: (Object _) {}),
      ]);
      if (mounted && ref.read(discoverSourceProvider) == feedSource) {
        await ref.read(discoverRoamingProvider(feedSource).notifier).refresh();
      }
    }

    return Scaffold(
      key: const ValueKey('route-discover'),
      backgroundColor: tokens.colors.canvas,
      body: NoraFloatingHeader(
        leading: _DiscoverSearch(
          source: feedSource,
          onSourceTap: (anchorContext) => showSourcePickerSheet(
            context,
            anchorContext: anchorContext,
            sources: catalogSearchSources,
            current: feedSource,
            onSelect: ref.read(discoverSourceProvider.notifier).set,
          ),
          onSearchTap: () =>
              context.push(RouteIds.search('', sourceCode: feedSource)),
        ),
        actions: [
          if (agentEnabled)
            NoraFloatingHeaderAction(
              icon: Icons.auto_awesome_rounded,
              tooltip: 'AI 灵感电台',
              onPressed: () => _showAiRadioSheet(context, feedSource),
            ),
        ],
        body: LayoutBuilder(
          builder: (context, constraints) {
            final insets = NoraFloatingHeader.contentInsetsOf(
              context,
              viewportWidth: constraints.maxWidth,
            );
            final topInset = NoraFloatingHeader.contentTopInset(context);
            return RefreshIndicator(
              edgeOffset: topInset,
              onRefresh: refresh,
              child: NotificationListener<ScrollNotification>(
                onNotification: (notification) {
                  if (notification.depth == 0 &&
                      notification.metrics.axis == Axis.vertical &&
                      notification.metrics.extentAfter < _loadMoreThreshold &&
                      shownCategories < roamCategories.length) {
                    _triggerLoadMoreCategories(roamCategories.length);
                  }
                  return false;
                },
                child: CustomScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  slivers: [
                    SliverToBoxAdapter(child: SizedBox(height: topInset)),
                    SliverPadding(
                      padding: insets,
                      sliver: SliverToBoxAdapter(
                        child: DiscoverRoamingCard(
                          key: ValueKey('roaming-$feedSource'),
                          source: feedSource,
                        ),
                      ),
                    ),
                    SliverPadding(
                      padding: insets.copyWith(
                        top: home.sectionGap - 2,
                        bottom: home.sectionTitleGap,
                      ),
                      sliver: SliverToBoxAdapter(
                        child: _DiscoverSectionHeader(
                          '推荐歌单',
                          onTap: () => context.push('/discover/playlists'),
                        ),
                      ),
                    ),
                    SliverToBoxAdapter(
                      child: DiscoverPlaylistRail(
                        key: ValueKey(spotlightQuery),
                        state: spotlight,
                        controller: ref.read(
                          catalogFeedProvider(spotlightQuery).notifier,
                        ),
                        source: feedSource,
                        padding: insets,
                      ),
                    ),
                    if (chartQuery != null && charts != null) ...[
                      SliverPadding(
                        padding: insets.copyWith(
                          top: home.sectionGap - 2,
                          bottom: home.sectionTitleGap,
                        ),
                        sliver: SliverToBoxAdapter(
                          child: _DiscoverSectionHeader(
                            '排行榜',
                            onTap: () => context.push('/discover/charts'),
                          ),
                        ),
                      ),
                      DiscoverChartsSliver(
                        key: ValueKey(chartQuery),
                        state: charts,
                        controller: ref.read(
                          catalogFeedProvider(chartQuery).notifier,
                        ),
                        source: feedSource,
                        padding: insets,
                      ),
                    ],
                    SliverPadding(
                      padding: insets.copyWith(
                        top: home.sectionGap,
                        bottom: home.sectionTitleGap,
                      ),
                      sliver: const SliverToBoxAdapter(
                        child: DiscoverCategoryRoamHeader(),
                      ),
                    ),
                    DiscoverCategoryRoamSliver(
                      categories: roamCategories,
                      visibleCount: _visibleCategoryCount,
                      loading: categoriesState.isLoading,
                      error: categoryError == null
                          ? null
                          : catalogError(categoryError),
                      padding: insets,
                      onRetry: () => ref.invalidate(
                        playlistCategoriesProvider(feedSource),
                      ),
                      onCategoryTap: (category) => context.push(
                        Uri(
                          path: '/discover/playlists',
                          queryParameters: {
                            'category': category.id,
                            'source': feedSource,
                          },
                        ).toString(),
                      ),
                    ),
                    SliverPadding(
                      padding: insets,
                      sliver: SliverToBoxAdapter(
                        child: DiscoverCategoryRoamFooter(
                          shownCount: shownCategories,
                          totalCount: roamCategories.length,
                          loadingMore: _loadingMoreCategories,
                        ),
                      ),
                    ),
                    const NoraFloatingDockSpacer(),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _DiscoverSectionHeader extends StatelessWidget {
  const _DiscoverSectionHeader(this.title, {required this.onTap});

  final String title;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraThemeTokens.of(context);
    final home = NoraHomeTokens.of(context);
    return Semantics(
      header: true,
      button: true,
      label: '$title，查看全部',
      child: InkWell(
        onTap: onTap,
        borderRadius: home.innerRadius,
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: tokens.space.xxs),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Text(title, style: home.sectionTitleStyle),
              SizedBox(width: tokens.space.xs),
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
    );
  }
}

class _DiscoverSearch extends StatelessWidget {
  const _DiscoverSearch({
    required this.source,
    required this.onSourceTap,
    required this.onSearchTap,
  });

  final String source;
  final ValueChanged<BuildContext> onSourceTap;
  final VoidCallback onSearchTap;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraThemeTokens.of(context);
    final space = tokens.space;
    final textScaler = NoraFloatingHeader.leadingTextScalerOf(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 4 * tokens.heights.touchTarget;
        final outerPadding = compact ? space.sm : space.md;
        final dividerGap = compact ? space.xs : space.sm;
        final contentWidth = math.max(
          0.0,
          constraints.maxWidth - 2 * (outerPadding + dividerGap) - 1,
        );
        final searchTextWidth =
            textScaler.scale(tokens.typo.body.fontSize!) * '搜索音乐'.length;
        final sourceMaxWidth = contentWidth * 0.43;
        final showSearchIcon =
            contentWidth - sourceMaxWidth >=
            searchTextWidth + tokens.heights.iconMd + space.xs;
        final searchLabel = source == SourceCode.qs.value
            ? '搜索汽水歌曲'
            : '搜索音乐、歌单、歌手';
        final placeholder = compact ? '搜索音乐' : searchLabel;
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Builder(
              builder: (sourceContext) => Semantics(
                button: true,
                label: '切换音源，当前为${SourceChip.nameOf(source)}',
                onTap: () => onSourceTap(sourceContext),
                child: InkWell(
                  onTap: () => onSourceTap(sourceContext),
                  excludeFromSemantics: true,
                  child: Padding(
                    padding: EdgeInsetsDirectional.only(
                      start: outerPadding,
                      end: dividerGap,
                    ),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: sourceMaxWidth),
                      child: FittedBox(
                        alignment: AlignmentDirectional.centerStart,
                        fit: BoxFit.scaleDown,
                        child: ExcludeSemantics(
                          child: IgnorePointer(
                            child: MediaQuery(
                              data: MediaQuery.of(context)
                                  .copyWith(textScaler: textScaler),
                              child: InlineSourceSelector(
                                value: source,
                                onTap: () => onSourceTap(sourceContext),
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
            const Center(child: SourceSelectorDivider()),
            Expanded(
              child: Semantics(
                button: true,
                label: searchLabel,
                child: InkWell(
                  onTap: onSearchTap,
                  child: Padding(
                    padding: EdgeInsetsDirectional.only(
                      start: dividerGap,
                      end: outerPadding,
                    ),
                    child: Row(
                      children: [
                        if (showSearchIcon) ...[
                          Icon(
                            Icons.search_rounded,
                            size: tokens.heights.iconSm + 2,
                            color: tokens.colors.textSecondary,
                            applyTextScaling: false,
                          ),
                          SizedBox(width: space.xs + space.xxs),
                        ],
                        Expanded(
                          child: Text(
                            placeholder,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textScaler: textScaler,
                            style: tokens.typo.body.copyWith(
                              fontSize: 14,
                              fontWeight: FontWeight.w400,
                              color: tokens.colors.textSecondary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
