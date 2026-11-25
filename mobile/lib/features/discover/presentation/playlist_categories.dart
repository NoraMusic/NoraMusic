import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/data/catalog/catalog_providers.dart';
import 'package:noramusic/designsystem/animations/animated_list_item.dart';
import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/models/playlist_category.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/services/platform_request_scheduler.dart';
import 'package:noramusic/features/catalog/application/catalog_feed.dart'
    show catalogError;
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// 按数据源缓存歌单分类的 autoDispose family provider。
final playlistCategoriesProvider = NotifierProvider.autoDispose
    .family<PlaylistCategoriesController, PlaylistCategoriesState, String>(
      PlaylistCategoriesController.new,
    );

/// 分类加载状态：分类列表、加载中标志与错误；加载失败时保留旧列表供降级展示。
class PlaylistCategoriesState {
  /// 默认处于加载中、列表为空、无错误。
  const PlaylistCategoriesState({
    this.categories = const [],
    this.loading = true,
    this.error,
  });
  final List<PlaylistCategory> categories;
  final bool loading;
  final AppError? error;
}

/// 拉取指定数据源歌单分类的控制器；用 generation 代数加取消信号丢弃过期结果。
class PlaylistCategoriesController extends Notifier<PlaylistCategoriesState> {
  /// family 参数 source：目标数据源代码。
  PlaylistCategoriesController(this.source);
  final String source;
  CancellationSignal? _cancel;
  int _generation = 0;

  /// watch 目录仓库以便音源配置变化时自动重建；
  /// 用 microtask 把首次加载推迟到 build 返回之后，避免在 build 中同步改 state。
  @override
  PlaylistCategoriesState build() {
    ref.watch(musicCatalogRepositoryProvider);
    ref.onDispose(() {
      _generation++;
      _cancel?.cancel();
    });
    final generation = _generation;
    scheduleMicrotask(() {
      if (ref.mounted && generation == _generation) _load(false);
    });
    return const PlaylistCategoriesState();
  }

  /// 强制刷新分类列表（下拉刷新与失败重试共用）。
  Future<void> refresh() => _load(true);

  /// 加载分类：递增 generation 并取消上一次请求，保证只有最后一次的结果能写入 state；
  /// 失败时保留旧分类、只更新错误信息；15 秒 deadline 防止请求悬挂。
  Future<void> _load(bool forceRefresh) async {
    if (!ref.mounted) return;
    final generation = ++_generation;
    _cancel?.cancel();
    final cancel = _cancel = CancellationSignal();
    final previous = state;
    final scope = RequestScope(
      requestId: 'playlist-categories-$source',
      generation: generation,
      cancellation: cancel,
      forceRefresh: forceRefresh,
      deadline: DateTime.now().toUtc().add(const Duration(seconds: 15)),
    );
    state = PlaylistCategoriesState(categories: previous.categories);
    try {
      final result = await RequestLifetime(scope).wait(
        ref
            .read(musicCatalogRepositoryProvider)
            .playlistCategories(SourceCode(source), scope: scope),
      );
      if (ref.mounted && generation == _generation) {
        state = PlaylistCategoriesState(categories: result, loading: false);
      }
    } catch (error) {
      if (ref.mounted && generation == _generation) {
        state = PlaylistCategoriesState(
          categories: previous.categories,
          loading: false,
          error: catalogError(error),
        );
      }
    } finally {
      cancel.cancel();
    }
  }
}

/// 横向滚动的分类胶囊栏。按 id 去重合并分组与热门标签信息；
/// 有热门分类时只展示热门（上限 8 个），当前选中项不在可见列表时插到最前保持可见。
class PlaylistCategories extends ConsumerStatefulWidget {
  /// selected 为当前分类 id（空串表示"推荐"），onSelected 回传用户的选中结果。
  const PlaylistCategories({
    super.key,
    required this.source,
    required this.selected,
    required this.onSelected,
    this.padding = EdgeInsets.zero,
  });
  final String source;
  final String selected;
  final ValueChanged<String> onSelected;
  final EdgeInsetsGeometry padding;

  @override
  ConsumerState<PlaylistCategories> createState() => _PlaylistCategoriesState();
}

class _PlaylistCategoriesState extends ConsumerState<PlaylistCategories> {
  final ScrollController _scrollController = ScrollController();
  bool _showLeftFade = false;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_syncEdgeFade);
  }

  @override
  void dispose() {
    _scrollController.removeListener(_syncEdgeFade);
    _scrollController.dispose();
    super.dispose();
  }

  void _syncEdgeFade() {
    if (!_scrollController.hasClients) return;
    final shouldShowLeft = _scrollController.offset > 4.0;
    if (shouldShowLeft != _showLeftFade) {
      setState(() => _showLeftFade = shouldShowLeft);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = NoraThemeTokens.of(context);
    final isDark = tokens.brightness == Brightness.dark;
    final state = ref.watch(playlistCategoriesProvider(widget.source));
    final categories = state.categories;
    final unique = <String, PlaylistCategory>{};
    for (final category in categories) {
      final previous = unique[category.id];
      unique[category.id] = PlaylistCategory(
        id: category.id,
        name: category.name,
        group: category.group.isEmpty ? previous?.group ?? '' : category.group,
        hot: category.hot || (previous?.hot ?? false),
      );
    }
    final hot = unique.values.where((item) => item.hot).toList();
    final visible = (hot.isEmpty ? unique.values : hot).take(8).toList();
    final chosen = unique[widget.selected];
    if (chosen != null && !visible.any((item) => item.id == widget.selected)) {
      visible.insert(0, chosen);
    }

    final resolvedPadding = widget.padding.resolve(Directionality.of(context));

    Widget chip(String id, String name, int index) => AnimatedListItem(
      index: index,
      staggerDelay: const Duration(milliseconds: 40),
      child: Padding(
        padding: EdgeInsets.only(right: tokens.space.sm),
        child: _CategoryPill(
          name: name,
          selected: widget.selected == id,
          onTap: () {
            HapticFeedback.lightImpact();
            widget.onSelected(id);
          },
        ),
      ),
    );

    return Row(
      children: [
        Expanded(
          child: ShaderMask(
            blendMode: BlendMode.dstIn,
            shaderCallback: (rect) => LinearGradient(
              colors: [
                _showLeftFade ? Colors.transparent : Colors.white,
                Colors.white,
                Colors.white,
                Colors.transparent,
              ],
              stops: [
                0.0,
                _showLeftFade ? 0.07 : 0.0,
                0.84,
                1.0,
              ],
            ).createShader(rect),
            child: SingleChildScrollView(
              controller: _scrollController,
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              padding: EdgeInsets.only(
                left: resolvedPadding.left,
                top: resolvedPadding.top,
                bottom: resolvedPadding.bottom,
                right: categories.isEmpty
                    ? resolvedPadding.right
                    : tokens.space.lg,
              ),
              child: Row(
                children: [
                  chip('', '推荐', 0),
                  if (state.loading)
                    Padding(
                      padding: EdgeInsets.symmetric(horizontal: tokens.space.md),
                      child: const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    ),
                  if (state.error != null)
                    TextButton.icon(
                      icon: const Icon(Icons.refresh, size: 18),
                      label: const Text('分类加载失败，重试'),
                      onPressed: () => ref
                          .read(
                            playlistCategoriesProvider(widget.source).notifier,
                          )
                          .refresh(),
                    ),
                  for (var i = 0; i < visible.length; i++)
                    chip(visible[i].id, visible[i].name, i + 1),
                ],
              ),
            ),
          ),
        ),
        if (categories.isNotEmpty)
          Padding(
            padding: EdgeInsets.only(
              left: tokens.space.xs,
              right: resolvedPadding.right,
            ),
            child: Tooltip(
              message: '全部分类',
              child: Semantics(
                button: true,
                label: '全部分类',
                child: InkWell(
                  borderRadius: tokens.shape.rPill,
                  onTap: () async {
                    HapticFeedback.lightImpact();
                    final result = await _showPlaylistCategorySheet(
                      context,
                      categories: unique.values.toList(),
                      selected: widget.selected,
                    );
                    if (result != null && context.mounted) {
                      widget.onSelected(result);
                    }
                  },
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      minWidth: 44,
                      minHeight: 44,
                    ),
                    child: Center(
                      child: Container(
                        width: 40,
                        height: 36,
                        decoration: BoxDecoration(
                          color: isDark
                              ? tokens.colors.surfaceVariant.withValues(
                                  alpha: 0.72,
                                )
                              : Colors.white.withValues(alpha: 0.88),
                          borderRadius: tokens.shape.rPill,
                          border: Border.all(
                            color: isDark
                                ? Colors.white.withValues(alpha: 0.08)
                                : tokens.colors.hairline,
                            width: 0.7,
                          ),
                        ),
                        child: Icon(
                          Icons.grid_view_rounded,
                          size: 18,
                          color: tokens.colors.textPrimary,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

Future<String?> _showPlaylistCategorySheet(
  BuildContext context, {
  required List<PlaylistCategory> categories,
  required String selected,
}) {
  final tokens = NoraThemeTokens.of(context);
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    useRootNavigator: true,
    backgroundColor: Colors.transparent,
    barrierColor: tokens.colors.scrim,
    builder: (_) => _PlaylistCategorySheet(
      categories: categories,
      selected: selected,
    ),
  );
}

typedef _CategoryGroup = ({
  String key,
  String title,
  List<PlaylistCategory> items,
});

/// 歌单全部分类底部弹层：固定顶栏 + 分组快捷筛选条 + 响应式网格。
class _PlaylistCategorySheet extends StatefulWidget {
  const _PlaylistCategorySheet({
    required this.categories,
    required this.selected,
  });

  final List<PlaylistCategory> categories;
  final String selected;

  @override
  State<_PlaylistCategorySheet> createState() => _PlaylistCategorySheetState();
}

class _PlaylistCategorySheetState extends State<_PlaylistCategorySheet> {
  final ScrollController _scrollController = ScrollController();
  late final List<_CategoryGroup> _groups;
  late final String? _selectedName;
  String? _activeGroupKey;

  @override
  void initState() {
    super.initState();
    _groups = _buildGroups(widget.categories);
    String? match;
    if (widget.selected.isNotEmpty) {
      for (final item in widget.categories) {
        if (item.id == widget.selected) {
          match = item.name;
          break;
        }
      }
    }
    _selectedName = match;
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  List<_CategoryGroup> _buildGroups(List<PlaylistCategory> categories) {
    final grouped = <String, List<PlaylistCategory>>{};
    for (final item in categories) {
      grouped.putIfAbsent(item.group, () => []).add(item);
    }
    final result = <_CategoryGroup>[];
    final hotItems = grouped.remove('');
    if (hotItems != null && hotItems.isNotEmpty) {
      result.add((key: '', title: '热门标签', items: hotItems));
    }
    for (final entry in grouped.entries) {
      result.add((key: entry.key, title: entry.key, items: entry.value));
    }
    return result;
  }

  void _selectGroup(String? key) {
    if (_activeGroupKey == key) return;
    HapticFeedback.selectionClick();
    setState(() => _activeGroupKey = key);
    if (_scrollController.hasClients) {
      _scrollController.jumpTo(0);
    }
  }

  void _selectCategory(String id) {
    HapticFeedback.lightImpact();
    Navigator.pop(context, id);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = NoraThemeTokens.of(context);
    final isDark = tokens.brightness == Brightness.dark;
    final sheetRadius = BorderRadius.vertical(
      top: Radius.circular(tokens.shape.lg + 4),
    );
    final sheetColor = isDark
        ? Color.lerp(tokens.colors.canvasElevated, tokens.colors.surface, 0.55)!
        : tokens.colors.surface;
    final visibleGroups = _activeGroupKey == null
        ? _groups
        : _groups.where((g) => g.key == _activeGroupKey).toList();
    final textScale = MediaQuery.textScalerOf(context).scale(1.0).clamp(1.0, 1.6);
    final tileHeight = (44.0 * textScale).clamp(44.0, 66.0);

    return FractionallySizedBox(
      heightFactor: 0.82,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: sheetColor,
          borderRadius: sheetRadius,
          border: Border(
            top: BorderSide(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.10)
                  : tokens.colors.hairline,
              width: 0.8,
            ),
          ),
        ),
        child: ClipRRect(
          borderRadius: sheetRadius,
          child: Column(
            children: [
              // 顶部抓手
              Padding(
                padding: EdgeInsets.only(
                  top: tokens.space.sm + 2,
                  bottom: tokens.space.xs,
                ),
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: tokens.colors.textTertiary.withValues(alpha: 0.38),
                    borderRadius: tokens.shape.rPill,
                  ),
                ),
              ),
              // 固定顶栏：标题 + 当前选中胶囊 + 关闭按钮
              Padding(
                padding: EdgeInsets.fromLTRB(
                  tokens.space.xl,
                  tokens.space.xs,
                  tokens.space.md,
                  tokens.space.sm,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Row(
                        children: [
                          Text(
                            '歌单分类',
                            style: tokens.typo.title.copyWith(
                              color: tokens.colors.textPrimary,
                            ),
                          ),
                          SizedBox(width: tokens.space.sm),
                          Flexible(
                            child: Container(
                              padding: EdgeInsets.symmetric(
                                horizontal: tokens.space.sm + 2,
                                vertical: tokens.space.xs,
                              ),
                              decoration: BoxDecoration(
                                color: tokens.colors.accentSubtle,
                                borderRadius: tokens.shape.rPill,
                              ),
                              child: Text(
                                '当前：${_selectedName ?? '推荐'}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: tokens.typo.label.copyWith(
                                  color: tokens.colors.accent,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: '关闭',
                      constraints: const BoxConstraints.tightFor(
                        width: 44,
                        height: 44,
                      ),
                      style: IconButton.styleFrom(
                        backgroundColor: isDark
                            ? Colors.white.withValues(alpha: 0.06)
                            : tokens.colors.surfaceVariant,
                      ),
                      onPressed: () => Navigator.pop(context),
                      icon: Icon(
                        Icons.close_rounded,
                        size: tokens.heights.iconMd,
                        color: tokens.colors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              // 分组快捷筛选条
              if (_groups.length > 1)
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: EdgeInsets.fromLTRB(
                    tokens.space.xl,
                    0,
                    tokens.space.xl,
                    tokens.space.md,
                  ),
                  child: Row(
                    children: [
                      _GroupFilterTab(
                        label: '全部',
                        selected: _activeGroupKey == null,
                        onTap: () => _selectGroup(null),
                      ),
                      for (final group in _groups)
                        _GroupFilterTab(
                          label: group.title,
                          selected: _activeGroupKey == group.key,
                          onTap: () => _selectGroup(group.key),
                        ),
                    ],
                  ),
                ),
              Divider(
                height: 1,
                thickness: 0.6,
                color: tokens.colors.hairline,
              ),
              // 响应式分类网格列表
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final crossAxisCount = constraints.maxWidth >= 680
                        ? 5
                        : (constraints.maxWidth >= 460 ? 4 : 3);
                    return CustomScrollView(
                      controller: _scrollController,
                      slivers: [
                        if (_activeGroupKey == null)
                          SliverPadding(
                            padding: EdgeInsets.fromLTRB(
                              tokens.space.xl,
                              tokens.space.lg,
                              tokens.space.xl,
                              0,
                            ),
                            sliver: SliverToBoxAdapter(
                              child: _DefaultRecommendBar(
                                key: const ValueKey('category-default-recommend'),
                                height: tileHeight,
                                selected: widget.selected.isEmpty,
                                onTap: () => _selectCategory(''),
                              ),
                            ),
                          ),
                        for (final group in visibleGroups) ...[
                          SliverToBoxAdapter(
                            child: Padding(
                              padding: EdgeInsets.fromLTRB(
                                tokens.space.xl,
                                tokens.space.xl,
                                tokens.space.xl,
                                tokens.space.md,
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    width: 3.5,
                                    height: 15,
                                    decoration: BoxDecoration(
                                      color: tokens.colors.accent,
                                      borderRadius: tokens.shape.rPill,
                                    ),
                                  ),
                                  SizedBox(width: tokens.space.sm),
                                  Flexible(
                                    child: Text(
                                      group.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: tokens.typo.bodyStrong.copyWith(
                                        color: tokens.colors.textPrimary,
                                      ),
                                    ),
                                  ),
                                  SizedBox(width: tokens.space.xs + 2),
                                  Text(
                                    '${group.items.length}',
                                    style: tokens.typo.numeric.copyWith(
                                      color: tokens.colors.textTertiary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          SliverPadding(
                            padding: EdgeInsets.symmetric(
                              horizontal: tokens.space.xl,
                            ),
                            sliver: SliverGrid(
                              gridDelegate:
                                  SliverGridDelegateWithFixedCrossAxisCount(
                                    crossAxisCount: crossAxisCount,
                                    mainAxisSpacing: 10,
                                    crossAxisSpacing: 10,
                                    mainAxisExtent: tileHeight,
                                  ),
                              delegate: SliverChildBuilderDelegate(
                                (context, index) {
                                  final item = group.items[index];
                                  return _CategoryGridTile(
                                    key: ValueKey(
                                      'cat-${group.key}-${item.id}',
                                    ),
                                    name: item.name,
                                    selected: item.id == widget.selected,
                                    hot: item.hot,
                                    onTap: () => _selectCategory(item.id),
                                  );
                                },
                                childCount: group.items.length,
                              ),
                            ),
                          ),
                        ],
                        SliverToBoxAdapter(
                          child: SizedBox(
                            height:
                                MediaQuery.paddingOf(context).bottom +
                                tokens.space.xxl,
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 分组快捷筛选标签。
class _GroupFilterTab extends StatelessWidget {
  const _GroupFilterTab({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraThemeTokens.of(context);
    final isDark = tokens.brightness == Brightness.dark;
    return Padding(
      padding: EdgeInsets.only(right: tokens.space.sm),
      child: Semantics(
        button: true,
        selected: selected,
        label: label,
        child: InkWell(
          borderRadius: tokens.shape.rPill,
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 36),
            padding: EdgeInsets.symmetric(
              horizontal: tokens.space.md + 2,
              vertical: tokens.space.sm,
            ),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: selected ? tokens.colors.accentSubtle : Colors.transparent,
              borderRadius: tokens.shape.rPill,
              border: Border.all(
                color: selected
                    ? tokens.colors.accent.withValues(alpha: 0.35)
                    : (isDark
                          ? Colors.white.withValues(alpha: 0.08)
                          : tokens.colors.hairline),
                width: selected ? 0.8 : 0.6,
              ),
            ),
            child: Text(
              label,
              style: tokens.typo.caption.copyWith(
                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                color: selected
                    ? tokens.colors.accent
                    : tokens.colors.textSecondary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 顶部的“全部推荐歌单”快速重置入口。
class _DefaultRecommendBar extends StatelessWidget {
  const _DefaultRecommendBar({
    super.key,
    required this.height,
    required this.selected,
    required this.onTap,
  });

  final double height;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraThemeTokens.of(context);
    final isDark = tokens.brightness == Brightness.dark;

    return Semantics(
      button: true,
      selected: selected,
      label: '全部推荐歌单',
      child: InkWell(
        borderRadius: tokens.shape.rSm,
        onTap: onTap,
        child: Container(
          height: height,
          padding: EdgeInsets.symmetric(horizontal: tokens.space.md),
          decoration: BoxDecoration(
            gradient: selected
                ? LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [tokens.colors.accent, tokens.colors.accentPress],
                  )
                : null,
            color: selected
                ? null
                : (isDark
                      ? Colors.white.withValues(alpha: 0.055)
                      : tokens.colors.surfaceVariant.withValues(alpha: 0.72)),
            borderRadius: tokens.shape.rSm,
            border: Border.all(
              color: selected
                  ? Colors.white.withValues(alpha: 0.20)
                  : (isDark
                        ? Colors.white.withValues(alpha: 0.08)
                        : tokens.colors.hairline),
              width: selected ? 0.8 : 0.7,
            ),
          ),
          child: Row(
            children: [
              Icon(
                Icons.auto_awesome_rounded,
                size: 16,
                color: selected
                    ? tokens.colors.textOnAccent
                    : tokens.colors.accent,
              ),
              SizedBox(width: tokens.space.sm),
              Expanded(
                child: Text(
                  '全部推荐歌单',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: tokens.typo.caption.copyWith(
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                    color: selected
                        ? tokens.colors.textOnAccent
                        : tokens.colors.textPrimary,
                  ),
                ),
              ),
              if (selected)
                Icon(
                  Icons.check_rounded,
                  size: 16,
                  color: tokens.colors.textOnAccent,
                )
              else
                Text(
                  '默认',
                  style: tokens.typo.label.copyWith(
                    color: tokens.colors.textTertiary,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 弹层网格中的单个分类卡片。
class _CategoryGridTile extends StatefulWidget {
  const _CategoryGridTile({
    super.key,
    required this.name,
    required this.selected,
    required this.hot,
    required this.onTap,
  });

  final String name;
  final bool selected;
  final bool hot;
  final VoidCallback onTap;

  @override
  State<_CategoryGridTile> createState() => _CategoryGridTileState();
}

class _CategoryGridTileState extends State<_CategoryGridTile>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _scaleAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 120),
    );
    _scaleAnimation = Tween<double>(begin: 1.0, end: 0.96).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = NoraThemeTokens.of(context);
    final isDark = tokens.brightness == Brightness.dark;
    final disableMotion = MediaQuery.disableAnimationsOf(context);

    final tile = DecoratedBox(
      decoration: BoxDecoration(
        gradient: widget.selected
            ? LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [tokens.colors.accent, tokens.colors.accentPress],
              )
            : null,
        color: widget.selected
            ? null
            : (isDark
                  ? Colors.white.withValues(alpha: 0.055)
                  : tokens.colors.surfaceVariant.withValues(alpha: 0.72)),
        borderRadius: tokens.shape.rSm,
        border: Border.all(
          color: widget.selected
              ? Colors.white.withValues(alpha: 0.20)
              : (isDark
                    ? Colors.white.withValues(alpha: 0.08)
                    : tokens.colors.hairline),
          width: widget.selected ? 0.8 : 0.7,
        ),
      ),
      child: Center(
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: tokens.space.sm),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (widget.hot && !widget.selected) ...[
                Icon(
                  Icons.local_fire_department_rounded,
                  size: 13,
                  color: tokens.colors.accent.withValues(alpha: 0.88),
                ),
                const SizedBox(width: 3),
              ],
              Flexible(
                child: Text(
                  widget.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: tokens.typo.caption.copyWith(
                    fontWeight:
                        widget.selected ? FontWeight.w700 : FontWeight.w500,
                    color: widget.selected
                        ? tokens.colors.textOnAccent
                        : tokens.colors.textPrimary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    return Semantics(
      button: true,
      selected: widget.selected,
      label: widget.name,
      child: GestureDetector(
        onTapDown: disableMotion ? null : (_) => _controller.forward(),
        onTapUp: (_) {
          if (!disableMotion) _controller.reverse();
          widget.onTap();
        },
        onTapCancel: disableMotion ? null : () => _controller.reverse(),
        child: disableMotion
            ? tile
            : ScaleTransition(scale: _scaleAnimation, child: tile),
      ),
    );
  }
}

/// 单个分类胶囊；按下时播放缩放动效，提供触感与视觉反馈。
class _CategoryPill extends StatefulWidget {
  const _CategoryPill({
    required this.name,
    required this.selected,
    required this.onTap,
  });

  final String name;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_CategoryPill> createState() => _CategoryPillState();
}

/// 管理分类胶囊按下/抬起的缩放动画生命周期。
class _CategoryPillState extends State<_CategoryPill>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _scaleAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 150),
    );
    _scaleAnimation = Tween<double>(begin: 1.0, end: 0.95).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = NoraThemeTokens.of(context);
    final isDark = tokens.brightness == Brightness.dark;
    final disableMotion = MediaQuery.disableAnimationsOf(context);

    final pill = AnimatedContainer(
      duration: disableMotion
          ? Duration.zero
          : const Duration(milliseconds: 200),
      curve: Curves.easeOutCubic,
      padding: EdgeInsets.symmetric(
        horizontal: tokens.space.lg + 2,
        vertical: tokens.space.sm + 2,
      ),
      decoration: BoxDecoration(
        gradient: widget.selected
            ? LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  tokens.colors.accent,
                  tokens.colors.accentPress,
                ],
              )
            : null,
        color: widget.selected
            ? null
            : (isDark
                  ? tokens.colors.surfaceVariant.withValues(alpha: 0.6)
                  : Colors.white.withValues(alpha: 0.88)),
        border: widget.selected
            ? null
            : Border.all(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.08)
                    : tokens.colors.hairline,
                width: 0.7,
              ),
        borderRadius: tokens.shape.rPill,
      ),
      child: Text(
        widget.name,
        style: tokens.typo.caption.copyWith(
          fontWeight: widget.selected ? FontWeight.w600 : FontWeight.w500,
          color: widget.selected
              ? tokens.colors.textOnAccent
              : tokens.colors.textPrimary,
        ),
      ),
    );

    return GestureDetector(
      onTapDown: disableMotion ? null : (_) => _controller.forward(),
      onTapUp: (_) {
        if (!disableMotion) _controller.reverse();
        widget.onTap();
      },
      onTapCancel: disableMotion ? null : () => _controller.reverse(),
      child: disableMotion
          ? pill
          : ScaleTransition(scale: _scaleAnimation, child: pill),
    );
  }
}
