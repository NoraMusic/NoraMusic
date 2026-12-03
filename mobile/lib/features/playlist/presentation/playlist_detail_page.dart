import 'dart:async';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/designsystem/glass/nora_glass_app_bar.dart';
import 'package:noramusic/designsystem/glass/nora_liquid_glass.dart';
import 'package:noramusic/designsystem/nora_backdrop.dart';
import 'package:noramusic/designsystem/nora_buttons.dart';
import 'package:noramusic/designsystem/track_selection.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/features/catalog/application/catalog_feed.dart';
import 'package:noramusic/features/catalog/presentation/catalog_widgets.dart';
import 'package:noramusic/features/library/presentation/download_quality_dialog.dart';
import 'package:noramusic/features/library/presentation/library_page.dart';
import 'package:noramusic/routing/route_pages.dart';
import 'package:noramusic/theme/tokens/playlist_detail_tokens.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// 歌单详情页：平台歌单走目录 feed 展示，本地歌单 ID 无法解析时降级为引导视图。
class PlaylistDetailPage extends ConsumerStatefulWidget {
  /// 构造歌单详情页；playlistId 为歌单唯一标识。
  const PlaylistDetailPage({super.key, required this.playlistId});

  /// 歌单标识：平台歌单为 SongKey 格式，本地歌单属于音乐库自有 ID。
  final String playlistId;

  @override
  ConsumerState<PlaylistDetailPage> createState() => _PlaylistDetailPageState();
}

/// 歌单详情页状态：管理滚动分页加载、顶栏标题显隐、多选模式与批量下载。
class _PlaylistDetailPageState extends ConsumerState<PlaylistDetailPage> {
  final _scrollController = ScrollController();
  // 分页检查已排入帧回调的标记，避免滚动监听重复触发。
  bool _checkScheduled = false;
  bool _selectMode = false;
  bool _heroCollapsed = false;
  final Set<String> _selected = {};

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
  }

  /// 歌单 ID 变化时回到顶部并退出多选，避免残留上一歌单的滚动与选中状态。
  @override
  void didUpdateWidget(covariant PlaylistDetailPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.playlistId != widget.playlistId) {
      if (_scrollController.hasClients) {
        _scrollController.jumpTo(0);
      }
      _heroCollapsed = false;
      _selectMode = false;
      _selected.clear();
    }
  }

  void _onScroll() {
    final collapsed =
        _scrollController.hasClients && _scrollController.offset > 180;
    if (collapsed != _heroCollapsed) {
      setState(() => _heroCollapsed = collapsed);
    }
    _scheduleLoadMore();
  }

  /// 长按进入多选模式并选中触发的那首歌。
  void _enterSelect(Track track) => setState(() {
    _selectMode = true;
    _selected.add(track.key.toString());
  });

  /// 切换多选模式（供顶部栏与 Hero 按钮调用）。
  void _toggleSelectMode() {
    if (_selectMode) {
      _cancelSelect();
    } else {
      setState(() => _selectMode = true);
    }
  }

  /// 切换单首歌的选中状态（按歌曲 key 去重）。
  void _toggleSelect(Track track) => setState(() {
    final key = track.key.toString();
    if (!_selected.remove(key)) _selected.add(key);
  });

  /// 退出多选模式并清空已选集合。
  void _cancelSelect() => setState(() {
    _selectMode = false;
    _selected.clear();
  });

  /// 全选/反选：当前已加载歌曲全部选中时清空，否则全选。
  void _toggleAll(CatalogFeedQuery query) => setState(() {
    final keys = ref
        .read(catalogFeedProvider(query))
        .tracks
        .map((track) => track.key.toString())
        .toSet();
    if (keys.isNotEmpty && _selected.length == keys.length) {
      _selected.clear();
    } else {
      _selected
        ..clear()
        ..addAll(keys);
    }
  });

  /// 批量下载选中歌曲：先弹音质选择，再创建下载任务并用 SnackBar 汇报新建/跳过数量。
  Future<void> _downloadSelected(
    CatalogFeedQuery query, {
    BuildContext? anchorContext,
  }) async {
    final chosen = ref
        .read(catalogFeedProvider(query))
        .tracks
        .where((track) => _selected.contains(track.key.toString()))
        .toList();
    final choice = await chooseDownloadQuality(
      context,
      chosen,
      anchorContext: anchorContext,
      horizontalAlign: Alignment.centerRight,
    );
    if (!mounted || choice == null) return;
    final result = ref
        .read(libraryProvider.notifier)
        .createDownloadTasks(chosen, quality: choice.quality);
    _cancelSelect();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          result.skipped == 0
              ? '已加入 ${result.created} 首下载任务'
              : '已加入 ${result.created} 首下载任务，${result.skipped} 首已在下载或已完成',
        ),
      ),
    );
  }

  /// 接近列表底部（剩余滚动距离 ≤320px）时触发下一页加载；用帧后回调 + 标记避免在构建期间重复调度。
  void _scheduleLoadMore() {
    if (_checkScheduled) return;
    _checkScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkScheduled = false;
      if (!mounted || !_scrollController.hasClients) return;
      if (_scrollController.position.extentAfter > 320) return;
      CatalogFeedQuery query;
      try {
        query = playlistQuery(widget.playlistId);
      } on FormatException {
        return;
      }
      ref.read(catalogFeedProvider(query).notifier).loadMore();
    });
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    CatalogFeedQuery? query;
    try {
      query = playlistQuery(widget.playlistId);
    } on FormatException {
      // 本地歌单 ID 属于音乐库而非任何平台，解析失败时按本地歌单处理。
    }
    final selected = query;
    CatalogFeedState? feed;
    if (selected != null) {
      feed = ref.watch(catalogFeedProvider(selected));
      _scheduleLoadMore();
    }
    final tokens = NoraTokens.of(context);
    final isDark = tokens.brightness == Brightness.dark;
    final coverUrl = feed?.playlist?.coverUrl;

    return PopScope(
      canPop: !_selectMode,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _selectMode) {
          _cancelSelect();
        }
      },
      child: Scaffold(
        resizeToAvoidBottomInset: false,
        body: NoraPageBackdrop(
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (coverUrl != null && feed?.playlist != null)
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  height: 340,
                  child: IgnorePointer(
                    child: ClipRect(
                      child: ShaderMask(
                        blendMode: BlendMode.dstIn,
                        shaderCallback: (rect) => const LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Colors.white,
                            Colors.white,
                            Colors.transparent,
                          ],
                          stops: [0.0, 0.32, 1.0],
                        ).createShader(rect),
                        child: Opacity(
                          opacity: isDark ? 0.32 : 0.18,
                          child: ImageFiltered(
                            imageFilter: ImageFilter.blur(
                              sigmaX: 54,
                              sigmaY: 54,
                            ),
                            child: Image(
                              image: catalogCover(
                                ref,
                                coverUrl,
                                feed!.playlist!.sourceCode,
                              ),
                              fit: BoxFit.cover,
                              errorBuilder: (_, _, _) =>
                                  const SizedBox.shrink(),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ImmersiveGlassAppBar(
                toolbarInsets: NoraPlaylistDetailTokens.pageInsets,
                header: _buildHeader(
                  context,
                  tokens,
                  query: selected,
                  playlistTitle: feed?.playlist?.title,
                  hasTracks: feed?.tracks.isNotEmpty ?? false,
                ),
                bodyBuilder: (topPadding) => RefreshIndicator(
                  edgeOffset: topPadding,
                  onRefresh: () async {
                    HapticFeedback.mediumImpact();
                    if (selected != null) {
                      await ref
                          .read(catalogFeedProvider(selected).notifier)
                          .refresh();
                    }
                  },
                  child: selected == null
                      ? Padding(
                          padding: EdgeInsets.only(top: topPadding),
                          child: _buildLocalPlaylistView(tokens),
                        )
                      : _buildCatalogPlaylistView(selected, tokens, topPadding),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// 页首返回按钮区：仅在滚过 Hero（及其下方的多选栏）后渐显标题与快捷操作，避免与页面卡片下方重复。
  Widget _buildHeader(
    BuildContext context,
    NoraThemeTokens tokens, {
    required CatalogFeedQuery? query,
    String? playlistTitle,
    required bool hasTracks,
  }) {
    final headerTitle = _selectMode
        ? (_selected.isEmpty ? '批量选择' : '已选 ${_selected.length} 首')
        : playlistTitle;

    return NoraGlassToolbar(
      backButtonSize: NoraPlaylistDetailTokens.actionHeight,
      title: _heroCollapsed ? headerTitle : '',
      showTitle: _heroCollapsed,
      onBack: () => routeBack(context, '/discover'),
      trailing: _heroCollapsed && hasTracks
          ? Row(
              mainAxisSize: MainAxisSize.min,
              spacing: tokens.space.xs,
              children: [
                if (_selectMode && _selected.isNotEmpty && query != null)
                  NoraGlassPillButton(
                    label: '下载',
                    height: kMinInteractiveDimension,
                    selected: true,
                    padding: EdgeInsets.symmetric(horizontal: tokens.space.md),
                    onTap: () => unawaited(_downloadSelected(query)),
                  ),
                NoraGlassPillButton(
                  label: _selectMode ? '取消' : '多选',
                  height: kMinInteractiveDimension,
                  padding: EdgeInsets.symmetric(horizontal: tokens.space.md),
                  onTap: _toggleSelectMode,
                ),
              ],
            )
          : null,
    );
  }

  /// 本地歌单降级视图：本页只承载平台歌单，提示从音乐库打开。
  Widget _buildLocalPlaylistView(NoraThemeTokens tokens) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(40),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [tokens.colors.accent, tokens.colors.accentPress],
                ),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.queue_music,
                size: 40,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 20),
            Text(
              '本地歌单',
              style: tokens.typo.heading.copyWith(
                color: tokens.colors.textPrimary,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              '请从音乐库打开本地歌单',
              textAlign: TextAlign.center,
              style: tokens.typo.body.copyWith(
                color: tokens.colors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 平台歌单列表视图：使用 CustomScrollView 懒加载曲目，支持长按/按钮多选、批量下载与滚动分页加载。
  Widget _buildCatalogPlaylistView(
    CatalogFeedQuery query,
    NoraThemeTokens tokens,
    double topPadding,
  ) {
    final feed = ref.watch(catalogFeedProvider(query));
    final tracks = feed.tracks;
    return CustomScrollView(
      controller: _scrollController,
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: [
        SliverToBoxAdapter(child: SizedBox(height: topPadding)),
        CatalogPlaylistSliverGroup(
          query: query,
          selectMode: _selectMode,
          selectedKeys: _selected,
          onToggleSelectMode: _toggleSelectMode,
          onTrackLongPress: _enterSelect,
          onTrackSelectToggle: _toggleSelect,
          bottomPadding:
              MediaQuery.paddingOf(context).bottom + tokens.space.xxl,
          selectionBar: _selectMode && tracks.isNotEmpty
              ? _PlaylistSelectionBar(
                  selectedCount: _selected.length,
                  allSelected: _selected.length == tracks.length,
                  onToggleAll: () => _toggleAll(query),
                  onDownload: (downloadContext) => unawaited(
                    _downloadSelected(query, anchorContext: downloadContext),
                  ),
                  onCancel: _cancelSelect,
                )
              : null,
        ),
      ],
    );
  }
}

class _PlaylistSelectionBar extends StatelessWidget {
  const _PlaylistSelectionBar({
    required this.selectedCount,
    required this.allSelected,
    required this.onToggleAll,
    required this.onDownload,
    required this.onCancel,
  });

  final int selectedCount;
  final bool allSelected;
  final VoidCallback onToggleAll;
  final ValueChanged<BuildContext> onDownload;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraTokens.of(context);
    final colors = tokens.colors;
    final hasSelection = selectedCount > 0;
    final actionStyle = TextButton.styleFrom(
      fixedSize: const Size.fromHeight(
        NoraPlaylistDetailTokens.compactControlSize,
      ),
      minimumSize: const Size(kMinInteractiveDimension, 0),
      tapTargetSize: MaterialTapTargetSize.padded,
      visualDensity: VisualDensity.standard,
      padding: const EdgeInsets.symmetric(
        horizontal: NoraPlaylistDetailTokens.gap,
      ),
      shape: const StadiumBorder(),
      textStyle: tokens.typo.label.merge(
        NoraPlaylistDetailTokens.batchActionStyle,
      ),
    );
    final labels = Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: tokens.space.sm,
      runSpacing: tokens.space.xxs,
      children: [
        Text(
          '全选',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: tokens.typo.caption
              .merge(NoraPlaylistDetailTokens.selectAllStyle)
              .copyWith(color: colors.textPrimary),
        ),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: hasSelection
                  ? NoraPlaylistDetailTokens.accent.withValues(alpha: 0.12)
                  : colors.surfaceVariant,
              borderRadius: tokens.shape.rPill,
            ),
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: tokens.space.sm,
                vertical: tokens.space.xxs,
              ),
              child: Text(
                hasSelection ? '已选 $selectedCount 首' : '未选择',
                style: tokens.typo.label.copyWith(
                  color: hasSelection
                      ? NoraPlaylistDetailTokens.accent
                      : colors.textSecondary,
                ),
              ),
            ),
          ),
        ),
      ],
    );

    return NoraLiquidGlassSurface(
      isPill: true,
      floatingShadow: true,
      height: NoraPlaylistDetailTokens.actionHeight,
      padding: const EdgeInsets.symmetric(
        horizontal: NoraPlaylistDetailTokens.selectionInset,
      ),
      child: Row(
        spacing: tokens.space.xs,
        children: [
          Expanded(
            child: SizedBox(
              height: NoraPlaylistDetailTokens.actionHeight,
              child: Semantics(
                checked: allSelected,
                child: Material(
                  type: MaterialType.transparency,
                  child: InkWell(
                    onTap: onToggleAll,
                    borderRadius: tokens.shape.rPill,
                    child: Row(
                      spacing: tokens.space.sm,
                      children: [
                        TrackSelectionCircle(selected: allSelected),
                        Expanded(
                          child: LayoutBuilder(
                            builder: (context, constraints) => FittedBox(
                              alignment: Alignment.centerLeft,
                              fit: BoxFit.scaleDown,
                              child: SizedBox(
                                width: constraints.maxWidth,
                                child: labels,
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
          ),
          Builder(
            builder: (downloadContext) => FilledButton(
              onPressed: hasSelection ? () => onDownload(downloadContext) : null,
              style: actionStyle.merge(
                FilledButton.styleFrom(
                  backgroundColor: NoraPlaylistDetailTokens.accent,
                  foregroundColor: colors.textOnAccent,
                  disabledBackgroundColor: colors.surfaceVariant,
                  disabledForegroundColor: colors.textTertiary,
                ),
              ),
              child: const Text('下载'),
            ),
          ),
          TextButton(
            onPressed: onCancel,
            style: actionStyle.copyWith(
              foregroundColor: WidgetStatePropertyAll(colors.textSecondary),
            ),
            child: const Text('取消'),
          ),
        ],
      ),
    );
  }
}
