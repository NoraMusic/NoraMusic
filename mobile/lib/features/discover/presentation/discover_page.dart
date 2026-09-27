import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/app/theme_mode_controller.dart';
import 'package:noramusic/designsystem/nora_backdrop.dart';
import 'package:noramusic/designsystem/nora_components.dart';
import 'package:noramusic/designsystem/nora_theme.dart';
import 'package:noramusic/designsystem/glass/glass_card.dart';
import 'package:noramusic/designsystem/animations/pressable_widget.dart';
import 'package:noramusic/designsystem/source_chip.dart';
import 'package:noramusic/designsystem/source_picker_sheet.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/features/catalog/application/catalog_feed.dart';
import 'package:noramusic/features/catalog/presentation/catalog_widgets.dart';
import 'package:noramusic/features/discover/presentation/discover_notifier.dart';
import 'package:noramusic/routing/route_ids.dart';
import 'package:noramusic/features/discover/presentation/playlist_categories.dart';

class DiscoverPage extends ConsumerStatefulWidget {
  const DiscoverPage({super.key});
  @override
  ConsumerState<DiscoverPage> createState() => _DiscoverPageState();
}

class _DiscoverPageState extends ConsumerState<DiscoverPage> {
  String _category = '';
  String? _categorySource;
  bool _expanded = false;
  bool _chartsExpanded = false;
  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    final source = ref.watch(discoverSourceProvider);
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
      source,
      CatalogSort.hot,
      category: _categorySource == source ? _category : '',
    );
    final chartQuery = chartsQuery(source);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      key: const ValueKey('route-discover'),
      body: NoraPageBackdrop(
        child: SafeArea(
          child: RefreshIndicator(
            onRefresh: () async {
              // Only existing previews rebuild; unseen charts stay unrequested.
              ref.invalidate(chartPreviewProvider);
              await Future.wait([
                ref.read(playlistCategoriesProvider(source).notifier).refresh(),
                ref.read(catalogFeedProvider(query).notifier).refresh(),
                ref.read(catalogFeedProvider(chartQuery).notifier).refresh(),
              ]);
            },
            child: CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              scrollCacheExtent: const ScrollCacheExtent.pixels(0),
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(
                    NoraSpacing.s20,
                    NoraSpacing.s8,
                    NoraSpacing.s20,
                    0,
                  ),
                  sliver: SliverList.list(
                    children: [
                      PageHead(
                        '发现',
                        sub: '来听点新鲜的',
                        trailing: PressableWidget(
                          onTap: () => ref
                              .read(themeModeProvider.notifier)
                              .toggle(Theme.of(context).brightness),
                          child: IconButton(
                            tooltip: isDark ? '切换到浅色模式' : '切换到深色模式',
                            icon: Icon(
                              isDark
                                  ? Icons.wb_sunny_outlined
                                  : Icons.dark_mode_outlined,
                            ),
                            onPressed: null,
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      // 搜索栏玻璃化
                      GlassCard(
                        intensity: GlassIntensity.light,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        child: Row(
                          children: [
                            SourceChip(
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
                            const SizedBox(width: 12),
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
                                    style: TextStyle(color: ext.textSecondary),
                                  ),
                                ),
                              ),
                            ),
                            const Icon(Icons.search, size: 20),
                          ],
                        ),
                      ),
                      const SizedBox(height: NoraSpacing.s16),
                      PlaylistCategories(
                        key: ValueKey(source),
                        source: source,
                        selected: _categorySource == source ? _category : '',
                        onSelected: (id) {
                          if (ref.read(discoverSourceProvider) != source) {
                            return;
                          }
                          setState(() {
                            _categorySource = source;
                            _category = id;
                            _expanded = false;
                          });
                        },
                      ),
                      const SizedBox(height: NoraSpacing.s20),
                      SectionTitle(
                        '推荐歌单',
                        trailing: TextButton(
                          onPressed: () =>
                              setState(() => _expanded = !_expanded),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(_expanded ? '收起' : '更多'),
                              Icon(
                                _expanded
                                    ? Icons.expand_less
                                    : Icons.chevron_right,
                                size: 18,
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: NoraSpacing.s12),
                      CatalogFeedBody(
                        query: query,
                        playlistLimit: _expanded ? null : 4,
                        showPagination: _expanded,
                      ),
                      const SizedBox(height: NoraSpacing.s24),
                      SectionTitle(
                        '排行榜',
                        trailing: TextButton(
                          onPressed: () => setState(
                            () => _chartsExpanded = !_chartsExpanded,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(_chartsExpanded ? '收起' : '全部榜单'),
                              Icon(
                                _chartsExpanded
                                    ? Icons.expand_less
                                    : Icons.chevron_right,
                                size: 18,
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: NoraSpacing.s12),
                    ],
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: NoraSpacing.s20,
                  ),
                  sliver: CatalogChartsSliver(
                    query: chartQuery,
                    limit: _chartsExpanded ? null : 3,
                    showPagination: _chartsExpanded,
                  ),
                ),
                const SliverToBoxAdapter(child: SizedBox(height: 148)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
