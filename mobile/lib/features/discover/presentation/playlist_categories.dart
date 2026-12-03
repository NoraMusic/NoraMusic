import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/data/catalog/catalog_providers.dart';
import 'package:noramusic/designsystem/glass/nora_floating_chrome.dart';
import 'package:noramusic/designsystem/glass/nora_liquid_glass.dart';
import 'package:noramusic/designsystem/nora_buttons.dart';
import 'package:noramusic/designsystem/nora_sheet.dart';
import 'package:noramusic/designsystem/skeleton/nora_skeleton.dart';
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

/// 发现页分类胶囊栏。保留源顺序，优先展示已标记为热门的分类。
class PlaylistCategories extends ConsumerWidget {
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

  static const _chipHeight = 34.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = NoraThemeTokens.of(context);
    final home = NoraHomeTokens.of(context);
    final touchTarget = math.max(44.0, tokens.heights.touchTarget);
    final state = ref.watch(playlistCategoriesProvider(source));
    final unique = <String, PlaylistCategory>{};
    for (final category in state.categories) {
      final previous = unique[category.id];
      unique[category.id] = PlaylistCategory(
        id: category.id,
        name: category.name,
        group: category.group.isEmpty ? previous?.group ?? '' : category.group,
        hot: category.hot || (previous?.hot ?? false),
      );
    }
    final hot = unique.values.where((item) => item.hot).toList();
    final visible = (hot.isEmpty ? unique.values : hot)
        .where((item) => item.id.isNotEmpty)
        .take(8);

    final resolvedPadding = padding.resolve(Directionality.of(context));

    return NoraSkeletonTransition(
      loading: state.loading && state.categories.isEmpty,
      skeleton: Padding(
        padding: padding,
        child: const ChipRowSkeleton(label: '加载歌单分类'),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: NoraHorizontalFadeEdge(
                  fadeWidth: tokens.space.lg,
                  showFade: state.categories.isNotEmpty,
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    padding: EdgeInsets.only(
                      left: resolvedPadding.left,
                      right: state.categories.isNotEmpty
                          ? tokens.space.lg
                          : resolvedPadding.right,
                    ),
                    child: NoraGlassEffectsScope(
                      enabled: false,
                      child: Row(
                        children: [
                          _pill(context, '', '推荐'),
                          for (final item in visible)
                            _pill(context, item.id, item.name),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              if (state.categories.isNotEmpty)
                Padding(
                  padding: EdgeInsets.only(
                    left: tokens.space.xs,
                    right: resolvedPadding.right,
                  ),
                  child: IconButton(
                    icon: Ink(
                      width: _chipHeight,
                      height: _chipHeight,
                      decoration: ShapeDecoration(
                        color: tokens.colors.surface,
                        shape: CircleBorder(side: home.cardBorder),
                      ),
                      child: Icon(
                        Icons.grid_view_rounded,
                        size: tokens.heights.iconMd - 2,
                      ),
                    ),
                    color: tokens.colors.textPrimary,
                    tooltip: '全部分类',
                    style: IconButton.styleFrom(
                      alignment: AlignmentDirectional.centerEnd,
                      minimumSize: Size(
                        _chipHeight,
                        touchTarget,
                      ),
                      visualDensity: VisualDensity.standard,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      padding: EdgeInsets.zero,
                    ),
                    onPressed: () async {
                      HapticFeedback.lightImpact();
                      final result = await _showPlaylistCategorySheet(
                        context,
                        categories: unique.values.toList(),
                        selected: selected,
                      );
                      if (result != null && context.mounted) onSelected(result);
                    },
                  ),
                ),
            ],
          ),
          if (state.error?.retryable == true)
            Padding(
              padding: padding,
              child: TextButton.icon(
                icon: Icon(Icons.refresh_rounded, size: tokens.heights.iconSm),
                label: const Text('分类加载失败，重试'),
                onPressed: () => ref
                    .read(playlistCategoriesProvider(source).notifier)
                    .refresh(),
              ),
            ),
        ],
      ),
    );
  }

  Widget _pill(BuildContext context, String id, String name) {
    final theme = Theme.of(context);
    final tokens = NoraThemeTokens.of(context);
    final touchTarget = math.max(44.0, tokens.heights.touchTarget);
    final caption = tokens.typo.caption;
    final active = selected == id;
    final fontHeight =
        MediaQuery.textScalerOf(context).scale(caption.fontSize!) *
        (caption.height ?? 1.4);
    void select() {
      HapticFeedback.lightImpact();
      onSelected(id);
    }

    final pill = NoraGlassPillButton(
      label: name,
      selected: active,
      lite: true,
      enableBlur: false,
      padding: EdgeInsets.symmetric(
        horizontal: tokens.space.md,
        vertical: tokens.space.xs,
      ),
      height: math.max(_chipHeight, fontHeight + tokens.space.sm),
      textStyle: caption.copyWith(
        fontWeight: active ? FontWeight.w700 : FontWeight.w500,
      ),
      onTap: () => onSelected(id),
    );
    final visual = active
        ? Theme(
            // The shared pill uses accent for its selected surface. Map it
            // to the same neutral foreground/background pair as the sheet.
            data: theme.copyWith(
              extensions: [
                for (final extension in theme.extensions.values)
                  if (extension is! NoraThemeTokens) extension,
                tokens.copyWith(
                  colors: tokens.colors.copyWith(
                    accent: tokens.colors.textPrimary,
                    textOnAccent: tokens.colors.canvas,
                  ),
                ),
              ],
            ),
            child: pill,
          )
        : pill;
    return Padding(
      padding: EdgeInsetsDirectional.only(end: tokens.space.sm),
      child: Semantics(
        button: true,
        selected: active,
        label: name,
        onTap: select,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          onTap: select,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minWidth: touchTarget,
              minHeight: touchTarget,
            ),
            // A shrink-wrapped alignment keeps the minimum touch area
            // separate from the size of the visible pill.
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              widthFactor: 1,
              heightFactor: 1,
              child: ExcludeSemantics(child: visual),
            ),
          ),
        ),
      ),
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
    useSafeArea: true,
    backgroundColor: tokens.colors.surface,
    barrierColor: noraGlassBarrierColor(tokens),
    sheetAnimationStyle: noraSheetAnimationStyle(context),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(
        top: Radius.circular(tokens.shape.lg),
      ),
    ),
    clipBehavior: Clip.antiAlias,
    builder: (_) =>
        _PlaylistCategorySheet(categories: categories, selected: selected),
  );
}

typedef _CategoryGroup = ({
  String key,
  String title,
  List<PlaylistCategory> items,
});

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
  String? _activeGroupKey;

  @override
  void initState() {
    super.initState();
    final grouped = <String, List<PlaylistCategory>>{};
    for (final item in widget.categories) {
      grouped.putIfAbsent(item.group, () => []).add(item);
    }
    final hotItems = grouped.remove('');
    _groups = [
      if (hotItems != null) (key: '', title: '热门标签', items: hotItems),
      for (final entry in grouped.entries)
        (key: entry.key, title: entry.key, items: entry.value),
    ];
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _selectGroup(String? key) {
    if (_activeGroupKey == key) return;
    HapticFeedback.selectionClick();
    setState(() => _activeGroupKey = key);
    if (_scrollController.hasClients) _scrollController.jumpTo(0);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = NoraThemeTokens.of(context);
    final home = NoraHomeTokens.of(context);
    final space = tokens.space;
    final colors = tokens.colors;
    final sheetHorizontal = EdgeInsets.symmetric(horizontal: home.pageHorizontal);
    final visibleGroups = _activeGroupKey == null
        ? _groups
        : _groups.where((group) => group.key == _activeGroupKey);
    final selectedName = widget.categories
        .where((category) => category.id == widget.selected)
        .firstOrNull
        ?.name;
    final caption = tokens.typo.caption;
    final labelHeight =
        MediaQuery.textScalerOf(context).scale(caption.fontSize ?? 13) *
        (caption.height ?? 1.38);
    final filterPillHeight = math.max(34.0, labelHeight + space.md);
    final tileHeight = math.max(40.0, labelHeight + space.lg + 2);
    return FractionallySizedBox(
      heightFactor: 0.76,
      child: Column(
        children: [
          Padding(
            padding: EdgeInsets.only(top: space.sm + 2, bottom: space.xs),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: colors.textTertiary.withValues(alpha: 0.35),
                borderRadius: home.pillRadius,
              ),
              child: const SizedBox(width: 36, height: 4),
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(
              home.pageHorizontal,
              space.xs,
              home.pageHorizontal,
              space.sm + 2,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Text('歌单分类', style: home.sectionTitleStyle),
                if (selectedName != null) ...[
                  SizedBox(width: space.sm),
                  Flexible(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: colors.surfaceVariant,
                        borderRadius: home.pillRadius,
                        border: Border.fromBorderSide(home.cardBorder),
                      ),
                      child: Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: space.sm + 2,
                          vertical: space.xxs + 1,
                        ),
                        child: Text(
                          '当前：$selectedName',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: tokens.typo.label.copyWith(
                            color: colors.textSecondary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ),
                ] else
                  const Spacer(),
                if (selectedName != null) const Spacer(),
                SizedBox(width: space.sm),
                Tooltip(
                  message: '关闭',
                  child: Material(
                    color: colors.surfaceVariant,
                    shape: CircleBorder(side: home.cardBorder),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () => Navigator.pop(context),
                      child: SizedBox.square(
                        dimension: 32,
                        child: Icon(
                          Icons.close_rounded,
                          size: tokens.heights.iconSm + 2,
                          color: colors.textSecondary,
                          applyTextScaling: false,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (_groups.length > 1) ...[
            SizedBox(
              height: filterPillHeight,
              child: ListView(
                padding: sheetHorizontal,
                primary: false,
                scrollDirection: Axis.horizontal,
                children: [
                  for (final (id, label) in [
                    (null, '全部'),
                    for (final group in _groups) (group.key, group.title),
                  ])
                    Padding(
                      padding: EdgeInsets.only(right: space.sm),
                      child: _SheetGroupPill(
                        label: label,
                        selected: _activeGroupKey == id,
                        onTap: () => _selectGroup(id),
                      ),
                    ),
                ],
              ),
            ),
            SizedBox(height: space.md),
            Divider(height: 0.5, thickness: 0.5, color: colors.hairline),
          ],
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final scaledCellWidth = (labelHeight * 4.8).clamp(98.0, 180.0);
                final columns = (constraints.maxWidth / scaledCellWidth)
                    .floor()
                    .clamp(2, 5);
                return CustomScrollView(
                  controller: _scrollController,
                  slivers: [
                    for (final group in visibleGroups) ...[
                      SliverPadding(
                        padding: sheetHorizontal.copyWith(
                          top: space.lg + 2,
                          bottom: space.sm + 2,
                        ),
                        sliver: SliverToBoxAdapter(
                          child: Text(
                            group.title,
                            style: tokens.typo.caption.copyWith(
                              fontWeight: FontWeight.w600,
                              color: colors.textSecondary,
                            ),
                          ),
                        ),
                      ),
                      SliverPadding(
                        padding: sheetHorizontal,
                        sliver: SliverGrid.builder(
                          gridDelegate:
                              SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: columns,
                                mainAxisSpacing: space.sm + 2,
                                crossAxisSpacing: space.sm + 2,
                                mainAxisExtent: tileHeight,
                              ),
                          itemCount: group.items.length,
                          itemBuilder: (context, index) {
                            final item = group.items[index];
                            return _SheetCategoryTile(
                              key: ValueKey('cat-${group.key}-${item.id}'),
                              label: item.name,
                              selected: item.id == widget.selected,
                              onTap: () {
                                HapticFeedback.lightImpact();
                                Navigator.pop(context, item.id);
                              },
                            );
                          },
                        ),
                      ),
                    ],
                    SliverToBoxAdapter(
                      child: SizedBox(
                        height:
                            space.xl + MediaQuery.viewPaddingOf(context).bottom,
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _SheetGroupPill extends StatelessWidget {
  const _SheetGroupPill({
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
    final home = NoraHomeTokens.of(context);
    final colors = tokens.colors;
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? colors.textPrimary : colors.surfaceVariant,
        shape: StadiumBorder(
          side: selected ? BorderSide.none : home.cardBorder,
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: tokens.space.md + 2),
            child: Center(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: tokens.typo.caption.copyWith(
                  color: selected ? colors.canvas : colors.textPrimary,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SheetCategoryTile extends StatelessWidget {
  const _SheetCategoryTile({
    super.key,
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
    final home = NoraHomeTokens.of(context);
    final colors = tokens.colors;
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? colors.textPrimary : colors.surfaceVariant,
        shape: RoundedRectangleBorder(
          borderRadius: home.innerRadius,
          side: selected ? BorderSide.none : home.cardBorder,
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: tokens.space.sm + 2),
            child: Center(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: tokens.typo.caption.copyWith(
                  color: selected ? colors.canvas : colors.textPrimary,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
