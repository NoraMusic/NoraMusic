import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/designsystem/glass/glass_bottom_bar.dart';
import 'package:noramusic/designsystem/glass/nora_floating_chrome.dart';
import 'package:noramusic/designsystem/source_chip.dart';
import 'package:noramusic/designsystem/source_picker_sheet.dart';
import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/features/catalog/application/catalog_feed.dart';
import 'package:noramusic/features/catalog/application/catalog_search.dart';
import 'package:noramusic/features/discover/presentation/discover_feed_sections.dart';
import 'package:noramusic/features/discover/presentation/discover_notifier.dart';
import 'package:noramusic/features/discover/presentation/playlist_categories.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';
import 'package:noramusic/features/settings/presentation/settings_state.dart';
import 'package:noramusic/features/sources/application/source_manager_providers.dart';
import 'package:noramusic/routing/route_ids.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

class DiscoverPage extends ConsumerStatefulWidget {
  const DiscoverPage({super.key});

  @override
  ConsumerState<DiscoverPage> createState() => _DiscoverPageState();
}

class _DiscoverPageState extends ConsumerState<DiscoverPage> {
  String _category = '';
  String? _categorySource;
  CatalogSort _sort = CatalogSort.hot;
  bool _chartsExpanded = false;
  Playlist? _startingPlaylist;

  Future<void> _playSpotlight(Playlist playlist, String feedSource) async {
    if (_startingPlaylist != null) return;
    setState(() => _startingPlaylist = playlist);
    try {
      final source = playlist.sourceCode ?? SourceCode(feedSource);
      final tracks = await ref.read(playlistPlaybackLoaderProvider)(
        source,
        playlist.id,
      );
      if (!mounted) return;
      if (tracks.isEmpty) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('此歌单暂无可播放歌曲')));
        return;
      }
      await ref.read(playerProvider.notifier).playCatalogQueue(tracks);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              error is CatalogException ? error.error.message : '歌单播放失败，请重试',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _startingPlaylist = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = NoraThemeTokens.of(context);
    final space = tokens.space;
    final source = ref.watch(discoverSourceProvider);
    final defaultPlatform = ref.watch(
      settingsProvider.select((settings) => settings.defaultPlatform),
    );
    final feedSource = discoveryCatalogSource(source, defaultPlatform);
    final sourceReady = ref.watch(
      sourceManagerProvider.select((state) => state.isReady),
    );
    ref.listen(discoverSourceProvider, (previous, next) {
      if (previous == next) return;
      setState(() {
        _category = '';
        _categorySource = null;
        _chartsExpanded = false;
      });
    });
    final category = _categorySource == feedSource ? _category : '';
    final spotlightQuery = recommendationsQuery(feedSource, CatalogSort.hot);
    final recommendationQuery = recommendationsQuery(
      feedSource,
      _sort,
      category: category,
    );
    final chartQuery = chartsQuery(feedSource);
    // Keep the three queries live while their sections move offscreen.
    final spotlight = ref.watch(catalogFeedProvider(spotlightQuery));
    final recommendations = ref.watch(catalogFeedProvider(recommendationQuery));
    final charts = ref.watch(catalogFeedProvider(chartQuery));
    ref.watch(playlistCategoriesProvider(feedSource).select((_) => null));
    final home = NoraHomeTokens.of(context);
    final spotlightIds = {
      for (final item in spotlight.playlists.take(3)) item.id,
    };

    Future<void> refresh() async {
      ref.invalidate(chartPreviewProvider);
      await Future.wait([
        ref.read(playlistCategoriesProvider(feedSource).notifier).refresh(),
        for (final query in {spotlightQuery, recommendationQuery, chartQuery})
          ref.read(catalogFeedProvider(query).notifier).refresh(),
      ]);
    }

    return Scaffold(
      key: const ValueKey('route-discover'),
      backgroundColor: tokens.colors.canvas,
      body: NoraFloatingHeader(
        leading: _DiscoverSearch(
          source: source,
          onSourceTap: () => showSourcePickerSheet(
            context,
            sources: catalogSearchSources,
            current: source,
            onSelect: ref.read(discoverSourceProvider.notifier).set,
          ),
          onSearchTap: () =>
              context.push(RouteIds.search('', sourceCode: source)),
        ),
        actions: [
          NoraFloatingHeaderAction(
            icon: Icons.auto_awesome_rounded,
            badgeLabel: 'AI',
            tooltip: 'AI 音乐助手',
            onPressed: () => context.push('/agent'),
          ),
          NoraFloatingHeaderAction(
            icon: Icons.graphic_eq_rounded,
            badgeLabel: '音源',
            tooltip: sourceReady ? '音源管理（已就绪）' : '音源管理',
            onPressed: () => context.push('/sources'),
            statusColor: sourceReady ? tokens.colors.success : null,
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
              child: CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  SliverToBoxAdapter(child: SizedBox(height: topInset)),
                  SliverPadding(
                    padding: insets,
                    sliver: SliverToBoxAdapter(
                      child: DiscoverSpotlight(
                        key: ValueKey(spotlightQuery),
                        state: spotlight,
                        retry: ref
                            .read(catalogFeedProvider(spotlightQuery).notifier)
                            .retry,
                        startingPlaylist: _startingPlaylist,
                        onPlay: (playlist) =>
                            _playSpotlight(playlist, feedSource),
                      ),
                    ),
                  ),
                  SliverPadding(
                    padding: insets.copyWith(
                      top: home.sectionGap,
                      bottom: home.sectionTitleGap,
                    ),
                    sliver: SliverToBoxAdapter(
                      child: _DiscoverSectionHeader(
                        '推荐歌单',
                        trailing: _SortSegmentedPill(
                          value: _sort,
                          onChanged: (option) => setState(() => _sort = option),
                        ),
                      ),
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: PlaylistCategories(
                      key: ValueKey(feedSource),
                      source: feedSource,
                      padding: insets,
                      selected: category,
                      onSelected: (id) {
                        if (ref.read(discoverSourceProvider) != source) return;
                        setState(() {
                          _categorySource = feedSource;
                          _category = id;
                        });
                      },
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: SizedBox(height: home.sectionTitleGap),
                  ),
                  SliverToBoxAdapter(
                    child: DiscoverPlaylistRail(
                      key: ValueKey(recommendationQuery),
                      state: recommendations,
                      controller: ref.read(
                        catalogFeedProvider(recommendationQuery).notifier,
                      ),
                      source: feedSource,
                      padding: insets,
                      excludedIds: spotlightIds,
                    ),
                  ),
                  SliverPadding(
                    padding: insets.copyWith(
                      top: home.sectionGap,
                      bottom: home.sectionTitleGap,
                    ),
                    sliver: SliverToBoxAdapter(
                      child: _DiscoverSectionHeader(
                        '排行榜',
                        trailing: _DiscoverSectionAction(
                          onPressed: () => setState(
                            () => _chartsExpanded = !_chartsExpanded,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              Text(_chartsExpanded ? '收起' : '全部'),
                              SizedBox(width: space.xxs),
                              Icon(
                                _chartsExpanded
                                    ? Icons.expand_less_rounded
                                    : Icons.chevron_right_rounded,
                                size: tokens.heights.iconSm,
                                applyTextScaling: false,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  DiscoverChartsSliver(
                    key: ValueKey(chartQuery),
                    state: charts,
                    controller: ref.read(
                      catalogFeedProvider(chartQuery).notifier,
                    ),
                    expanded: _chartsExpanded,
                    source: feedSource,
                    padding: insets,
                  ),
                  const NoraFloatingDockSpacer(),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _DiscoverSectionHeader extends StatelessWidget {
  const _DiscoverSectionHeader(this.title, {required this.trailing});

  final String title;
  final Widget trailing;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraThemeTokens.of(context);
    final home = NoraHomeTokens.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      spacing: tokens.space.sm,
      children: [
        Expanded(
          child: Semantics(
            header: true,
            child: Text(title, style: home.sectionTitleStyle),
          ),
        ),
        trailing,
      ],
    );
  }
}

/// 轻量液态玻璃风格分段胶囊切换器（热门 / 最新）。
class _SortSegmentedPill extends StatelessWidget {
  const _SortSegmentedPill({required this.value, required this.onChanged});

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
                      horizontal: tokens.space.md - 1,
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

class _DiscoverSectionAction extends StatelessWidget {
  const _DiscoverSectionAction({
    required this.onPressed,
    required this.child,
  });

  final VoidCallback onPressed;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraThemeTokens.of(context);
    return TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        alignment: AlignmentDirectional.centerEnd,
        visualDensity: VisualDensity.compact,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        minimumSize: const Size(32, 30),
        padding: EdgeInsets.only(left: tokens.space.xs),
        foregroundColor: tokens.colors.textSecondary,
        textStyle: tokens.typo.caption.copyWith(fontWeight: FontWeight.w500),
      ),
      child: child,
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
  final VoidCallback onSourceTap;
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
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              button: true,
              label: '切换音源，当前为${SourceChip.nameOf(source)}',
              onTap: onSourceTap,
              child: InkWell(
                onTap: onSourceTap,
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
                              onTap: onSourceTap,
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
                            size: tokens.heights.iconMd,
                            color: tokens.colors.textPrimary,
                            applyTextScaling: false,
                          ),
                          SizedBox(width: space.xs),
                        ],
                        Expanded(
                          child: FittedBox(
                            alignment: AlignmentDirectional.centerStart,
                            fit: BoxFit.scaleDown,
                            child: Text(
                              '搜索音乐',
                              maxLines: 1,
                              textScaler: textScaler,
                              style: tokens.typo.body.copyWith(
                                color: tokens.colors.textPrimary,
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
          ],
        );
      },
    );
  }
}
