import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/core/platform/app_platform.dart';
import 'package:noramusic/designsystem/nora_backdrop.dart';
import 'package:noramusic/designsystem/nora_components.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';
import 'package:noramusic/designsystem/glass/glass_card.dart';
import 'package:noramusic/designsystem/source_chip.dart';
import 'package:noramusic/designsystem/source_picker_sheet.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/features/catalog/application/catalog_feed.dart';
import 'package:noramusic/features/catalog/presentation/catalog_widgets.dart';
import 'package:noramusic/features/discover/presentation/discover_notifier.dart';
import 'package:noramusic/routing/route_ids.dart';
import 'package:noramusic/features/discover/presentation/playlist_categories.dart';
import 'package:noramusic/features/settings/presentation/settings_state.dart';

/// 发现页：搜索入口、歌单分类、推荐歌单信息流与排行榜的纵向聚合页。
class DiscoverPage extends ConsumerStatefulWidget {
  const DiscoverPage({super.key});
  @override
  ConsumerState<DiscoverPage> createState() => _DiscoverPageState();
}

/// 发现页的局部 UI 状态。_category 与 _categorySource 成对保存：
/// 源切换后旧分类对新源无意义，靠 source 比对自动失效，避免用旧分类查询新源；
/// 数据源变化时在监听里一并收起展开区并清空选择。
class _DiscoverPageState extends ConsumerState<DiscoverPage> {
  String _category = '';
  String? _categorySource;
  bool _expanded = false;
  bool _chartsExpanded = false;
  @override
  Widget build(BuildContext context) {
    final tokens = NoraThemeTokens.of(context);
    if (isIOS && !iosMockCatalogEnabled) {
      return Scaffold(
        body: NoraPageBackdrop(
          child: SafeArea(
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('尚未连接在线音源', style: tokens.typo.heading),
                  TextButton(
                    onPressed: () => context.push('/library/local'),
                    child: const Text('打开本地音乐'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }
    final source = ref.watch(discoverSourceProvider);
    final defaultPlatform = ref.watch(
      settingsProvider.select((settings) => settings.defaultPlatform),
    );
    final feedSource = discoveryCatalogSource(source, defaultPlatform);
    ref.listen(discoverSourceProvider, (previous, next) {
      if (previous != next) {
        setState(() {
          _expanded = false;
          _chartsExpanded = false;
          _category = '';
          _categorySource = next;
        });
      }
    });
    final query = recommendationsQuery(
      feedSource,
      CatalogSort.hot,
      category: _categorySource == feedSource ? _category : '',
    );
    final chartQuery = chartsQuery(feedSource);
    ref.watch(playlistCategoriesProvider(feedSource).select((_) => null));
    ref.watch(catalogFeedProvider(query).select((_) => null));
    ref.watch(catalogFeedProvider(chartQuery).select((_) => null));
    return Scaffold(
      key: const ValueKey('route-discover'),
      body: NoraPageBackdrop(
        child: SafeArea(
          bottom: false,
          child: RefreshIndicator(
            onRefresh: () async {
              // 下拉刷新只重建已展示过的榜单预览；未请求过的榜单不会因此发起新请求。
              ref.invalidate(chartPreviewProvider);
              await Future.wait([
                ref
                    .read(playlistCategoriesProvider(feedSource).notifier)
                    .refresh(),
                ref.read(catalogFeedProvider(query).notifier).refresh(),
                ref.read(catalogFeedProvider(chartQuery).notifier).refresh(),
              ]);
            },
            child: CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              scrollCacheExtent: const ScrollCacheExtent.pixels(300),
              slivers: [
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(
                    tokens.space.xl,
                    tokens.space.sm,
                    tokens.space.xl,
                    0,
                  ),
                  sliver: SliverToBoxAdapter(
                    child: // 搜索栏玻璃化:胶囊形,源选择器内联裸排 + 细分隔线
                    GlassCard(
                      intensity: GlassIntensity.light,
                      borderRadius: tokens.shape.rPill,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      child: Row(
                        children: [
                          InlineSourceSelector(
                            value: source,
                            onTap: () => showSourcePickerSheet(
                              context,
                              sources: catalogSources,
                              current: source,
                              onSelect: (code) => ref
                                  .read(discoverSourceProvider.notifier)
                                  .set(code),
                            ),
                          ),
                          const SizedBox(width: 10),
                          const SourceSelectorDivider(),
                          const SizedBox(width: 10),
                          Expanded(
                            child: InkWell(
                              onTap: () => context.push(
                                RouteIds.search('', sourceCode: source),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 8,
                                ),
                                child: Text(
                                  '搜索歌曲、歌手、歌单…',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: tokens.colors.textSecondary,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          Icon(
                            Icons.search,
                            size: 20,
                            color: tokens.colors.textSecondary,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.only(top: tokens.space.md),
                    child: PlaylistCategories(
                      key: ValueKey(feedSource),
                      source: feedSource,
                      padding: EdgeInsets.symmetric(
                        horizontal: tokens.space.xl,
                      ),
                      selected: _categorySource == feedSource ? _category : '',
                      onSelected: (id) {
                        if (ref.read(discoverSourceProvider) != source) {
                          return;
                        }
                        setState(() {
                          _categorySource = feedSource;
                          _category = id;
                          _expanded = false;
                        });
                      },
                    ),
                  ),
                ),
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(
                    tokens.space.xl,
                    tokens.space.xl,
                    tokens.space.xl,
                    0,
                  ),
                  sliver: SliverToBoxAdapter(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SectionTitle(
                          '推荐歌单',
                          trailing: TextButton(
                            onPressed: () =>
                                setState(() => _expanded = !_expanded),
                            style: TextButton.styleFrom(
                              foregroundColor: tokens.colors.textSecondary,
                              textStyle: tokens.typo.caption.copyWith(
                                fontWeight: FontWeight.w500,
                              ),
                              padding: const EdgeInsets.symmetric(horizontal: 6),
                              minimumSize: const Size(44, 36),
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(_expanded ? '收起' : '更多'),
                                Icon(
                                  _expanded
                                      ? Icons.expand_less
                                      : Icons.chevron_right,
                                  size: 17,
                                ),
                              ],
                            ),
                          ),
                        ),
                        SizedBox(height: tokens.space.md),
                        CatalogFeedBody(
                          query: query,
                          playlistLimit: _expanded ? null : 4,
                          showPagination: _expanded,
                          onCollapse: _expanded
                              ? () => setState(() => _expanded = false)
                              : null,
                        ),
                        SizedBox(height: tokens.space.lg),
                        SectionTitle(
                          '排行榜',
                          trailing: TextButton(
                            onPressed: () => setState(
                              () => _chartsExpanded = !_chartsExpanded,
                            ),
                            style: TextButton.styleFrom(
                              foregroundColor: tokens.colors.textSecondary,
                              textStyle: tokens.typo.caption.copyWith(
                                fontWeight: FontWeight.w500,
                              ),
                              padding: const EdgeInsets.symmetric(horizontal: 6),
                              minimumSize: const Size(44, 36),
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(_chartsExpanded ? '收起' : '全部榜单'),
                                Icon(
                                  _chartsExpanded
                                      ? Icons.expand_less
                                      : Icons.chevron_right,
                                  size: 17,
                                ),
                              ],
                            ),
                          ),
                        ),
                        SizedBox(height: tokens.space.md),
                      ],
                    ),
                  ),
                ),
                SliverPadding(
                  padding: EdgeInsets.symmetric(horizontal: tokens.space.xl),
                  sliver: CatalogChartsSliver(
                    query: chartQuery,
                    limit: _chartsExpanded ? null : 3,
                    showPagination: _chartsExpanded,
                    onCollapse: _chartsExpanded
                        ? () => setState(() => _chartsExpanded = false)
                        : null,
                  ),
                ),
                SliverToBoxAdapter(
                  child: SizedBox(
                    height: MediaQuery.paddingOf(context).bottom + tokens.space.lg,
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
