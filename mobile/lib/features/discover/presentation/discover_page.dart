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
import 'package:noramusic/features/player/presentation/player_notifier.dart';
import 'package:noramusic/features/settings/presentation/settings_state.dart';
import 'package:noramusic/routing/route_ids.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

class DiscoverPage extends ConsumerStatefulWidget {
  const DiscoverPage({super.key});

  @override
  ConsumerState<DiscoverPage> createState() => _DiscoverPageState();
}

class _DiscoverPageState extends ConsumerState<DiscoverPage> {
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
    final source = ref.watch(discoverSourceProvider);
    final defaultPlatform = ref.watch(
      settingsProvider.select((settings) => settings.defaultPlatform),
    );
    final feedSource = discoveryCatalogSource(source, defaultPlatform);
    final spotlightQuery = recommendationsQuery(
      feedSource,
      CatalogSort.hot,
      maxPages: 3,
    );
    final chartQuery = chartsQuery(feedSource);
    // Keep the feed queries live while their sections move offscreen.
    final spotlight = ref.watch(catalogFeedProvider(spotlightQuery));
    final charts = ref.watch(catalogFeedProvider(chartQuery));
    final home = NoraHomeTokens.of(context);
    final spotlightIds = {
      for (final item in spotlight.playlists.take(3)) item.id,
    };

    Future<void> refresh() async {
      ref.invalidate(chartPreviewProvider);
      await Future.wait([
        for (final query in {spotlightQuery, chartQuery})
          ref.read(catalogFeedProvider(query).notifier).refresh(),
      ]);
    }

    return Scaffold(
      key: const ValueKey('route-discover'),
      backgroundColor: tokens.colors.canvas,
      body: NoraFloatingHeader(
        leading: _DiscoverSearch(
          source: source,
          onSourceTap: (anchorContext) => showSourcePickerSheet(
            context,
            anchorContext: anchorContext,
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
            tooltip: 'AI 音乐助手',
            onPressed: () => context.push('/agent'),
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
                        source: feedSource,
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
                            color: tokens.colors.textTertiary,
                            applyTextScaling: false,
                          ),
                          SizedBox(width: space.xs + space.xxs),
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
                                fontSize: 14,
                                fontWeight: FontWeight.w400,
                                color: tokens.colors.textTertiary,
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
