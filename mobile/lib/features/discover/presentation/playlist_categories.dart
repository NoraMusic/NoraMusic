import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/data/catalog/catalog_providers.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';
import 'package:noramusic/designsystem/animations/animated_list_item.dart';
import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/models/playlist_category.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/services/platform_request_scheduler.dart';
import 'package:noramusic/features/catalog/application/catalog_feed.dart'
    show catalogError;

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
class PlaylistCategories extends ConsumerWidget {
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
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(playlistCategoriesProvider(source));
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
    final chosen = unique[selected];
    if (chosen != null && !visible.any((item) => item.id == selected)) {
      visible.insert(0, chosen);
    }
    Widget chip(String id, String name, int index) => AnimatedListItem(
      index: index,
      staggerDelay: const Duration(milliseconds: 40),
      child: Padding(
        padding: const EdgeInsets.only(right: 8),
        child: _CategoryPill(
          name: name,
          selected: selected == id,
          onTap: () {
            HapticFeedback.lightImpact();
            onSelected(id);
          },
        ),
      ),
    );
    return ShaderMask(
      blendMode: BlendMode.dstIn,
      shaderCallback: (rect) => const LinearGradient(
        colors: [Colors.white, Colors.white, Colors.transparent],
        stops: [0.0, 0.92, 1.0],
      ).createShader(rect),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        padding: padding,
        child: Row(
        children: [
          chip('', '推荐', 0),
          if (state.loading)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 12),
              child: SizedBox(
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
                  .read(playlistCategoriesProvider(source).notifier)
                  .refresh(),
            ),
          for (var i = 0; i < visible.length; i++)
            chip(visible[i].id, visible[i].name, i + 1),
          if (categories.isNotEmpty)
            IconButton(
              tooltip: '全部分类',
              icon: const Icon(Icons.category_outlined),
              onPressed: () async {
                final result = await showModalBottomSheet<String>(
                  context: context,
                  isScrollControlled: true,
                  useRootNavigator: true,
                  builder: (context) => SafeArea(
                    child: FractionallySizedBox(
                      heightFactor: 0.75,
                      child: ListView(
                        padding: const EdgeInsets.all(20),
                        children: [
                          Row(
                            children: [
                              const Expanded(
                                child: Text(
                                  '歌单分类',
                                  style: TextStyle(
                                    fontSize: 20,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              IconButton(
                                tooltip: '关闭',
                                onPressed: () => Navigator.pop(context),
                                icon: const Icon(Icons.close),
                              ),
                            ],
                          ),
                          for (final group
                              in unique.values
                                  .map((item) => item.group)
                                  .toSet()) ...[
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              child: Text(group.isEmpty ? '热门标签' : group),
                            ),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                for (final item in unique.values.where(
                                  (item) => item.group == group,
                                ))
                                  _CategoryPill(
                                    name: item.name,
                                    selected: item.id == selected,
                                    onTap: () =>
                                        Navigator.pop(context, item.id),
                                  ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                );
                if (result != null && context.mounted) onSelected(result);
              },
            ),
        ],
      ),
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
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return GestureDetector(
      onTapDown: (_) => _controller.forward(),
      onTapUp: (_) {
        _controller.reverse();
        widget.onTap();
      },
      onTapCancel: () => _controller.reverse(),
      child: ScaleTransition(
        scale: _scaleAnimation,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
          decoration: BoxDecoration(
            gradient: widget.selected
                ? LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      tokens.colors.accent,
                      tokens.colors.accent,
                    ],
                  )
                : null,
            color: widget.selected
                ? null
                : tokens.colors.surfaceVariant.withValues(alpha: isDark ? 0.6 : 0.5),
            border: widget.selected
                ? null
                : Border.all(
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.08)
                        : tokens.colors.hairline,
                    width: 0.6,
                  ),
            borderRadius: tokens.shape.rPill,
          ),
          child: Text(
            widget.name,
            style: TextStyle(
              fontSize: 13,
              fontWeight: widget.selected ? FontWeight.w600 : FontWeight.w500,
              color: widget.selected ? Colors.white : tokens.colors.textPrimary,
            ),
          ),
        ),
      ),
    );
  }
}
