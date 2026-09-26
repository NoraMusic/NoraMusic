import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/app/theme_mode_controller.dart';
import 'package:noramusic/designsystem/nora_components.dart';
import 'package:noramusic/designsystem/nora_theme.dart';
import 'package:noramusic/designsystem/source_chip.dart';
import 'package:noramusic/designsystem/source_picker_sheet.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/features/catalog/application/catalog_feed.dart';
import 'package:noramusic/features/catalog/presentation/catalog_widgets.dart';
import 'package:noramusic/features/discover/presentation/discover_notifier.dart';
import 'package:noramusic/routing/route_ids.dart';

class DiscoverPage extends ConsumerStatefulWidget {
  const DiscoverPage({super.key});
  @override
  ConsumerState<DiscoverPage> createState() => _DiscoverPageState();
}

class _DiscoverPageState extends ConsumerState<DiscoverPage> {
  String _category = '热门';
  bool _expanded = false;
  bool _chartsExpanded = false;
  static const _categories = ['热门', '流行', '摇滚', '电子', '民谣', '说唱', '古风', '轻音乐'];
  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    final source = ref.watch(discoverSourceProvider);
    ref.listen(discoverSourceProvider, (previous, next) {
      if (previous != next) {
        setState(() {
          _expanded = false;
          _chartsExpanded = false;
          _category = '热门';
        });
      }
    });
    final query = recommendationsQuery(
      source,
      CatalogSort.hot,
      category: _category == '热门' ? '' : _category,
    );
    final chartQuery = chartsQuery(source);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      key: const ValueKey('route-discover'),
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: ext.backgroundGradient,
          ),
        ),
        child: Stack(
          children: [
            SafeArea(
              child: RefreshIndicator(
                onRefresh: () async {
                  await Future.wait([
                    ref.read(catalogFeedProvider(query).notifier).refresh(),
                    ref
                        .read(catalogFeedProvider(chartQuery).notifier)
                        .refresh(),
                  ]);
                },
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(18, 8, 18, 148),
                  children: [
                    PageHead(
                      '发现',
                      sub: '来听点新鲜的',
                      trailing: IconButton(
                        tooltip: isDark ? '切换到浅色模式' : '切换到深色模式',
                        icon: Icon(
                          isDark
                              ? Icons.wb_sunny_outlined
                              : Icons.dark_mode_outlined,
                        ),
                        onPressed: () => ref
                            .read(themeModeProvider.notifier)
                            .toggle(Theme.of(context).brightness),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: ext.surface,
                        borderRadius: NoraRadii.full,
                        border: Border.all(color: ext.border),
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
                    const SizedBox(height: 16),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          for (final category in _categories)
                            Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: ChoiceChip(
                                label: Text(category),
                                selected: category == _category,
                                showCheckmark: false,
                                onSelected: (_) => setState(() {
                                  _category = category;
                                  _expanded = false;
                                }),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                    SectionTitle(
                      '推荐歌单',
                      trailing: TextButton(
                        onPressed: () => setState(() => _expanded = !_expanded),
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
                    const SizedBox(height: 12),
                    CatalogFeedBody(
                      query: query,
                      playlistLimit: _expanded ? null : 4,
                      showPagination: _expanded,
                    ),
                    const SizedBox(height: 24),
                    SectionTitle(
                      '排行榜',
                      trailing: TextButton(
                        onPressed: () =>
                            setState(() => _chartsExpanded = !_chartsExpanded),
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
                    const SizedBox(height: 12),
                    CatalogFeedBody(
                      query: chartQuery,
                      playlistLimit: _chartsExpanded ? null : 3,
                      showPagination: _chartsExpanded,
                      chartLayout: true,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
