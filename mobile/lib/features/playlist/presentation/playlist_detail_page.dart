import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/designsystem/nora_backdrop.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';
import 'package:noramusic/designsystem/track_selection.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/features/catalog/application/catalog_feed.dart';
import 'package:noramusic/features/catalog/presentation/catalog_widgets.dart';
import 'package:noramusic/features/library/presentation/library_page.dart';
import 'package:noramusic/features/library/presentation/download_quality_dialog.dart';
import 'package:noramusic/routing/route_pages.dart';

/// 歌单详情页：平台歌单走目录 feed 展示，本地歌单 ID 无法解析时降级为引导视图。
class PlaylistDetailPage extends ConsumerStatefulWidget {
  /// 构造歌单详情页；playlistId 为歌单唯一标识。
  const PlaylistDetailPage({super.key, required this.playlistId});
  /// 歌单标识：平台歌单为 SongKey 格式，本地歌单属于音乐库自有 ID。
  final String playlistId;

  @override
  ConsumerState<PlaylistDetailPage> createState() => _PlaylistDetailPageState();
}

/// 歌单详情页状态：管理滚动分页加载、多选模式与批量下载。
class _PlaylistDetailPageState extends ConsumerState<PlaylistDetailPage> {
  final _scrollController = ScrollController();
  // 分页检查已排入帧回调的标记，避免滚动监听重复触发。
  bool _checkScheduled = false;
  bool _selectMode = false;
  final Set<String> _selected = {};

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_scheduleLoadMore);
  }

  /// 歌单 ID 变化时回到顶部并退出多选，避免残留上一歌单的滚动与选中状态。
  @override
  void didUpdateWidget(covariant PlaylistDetailPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.playlistId != widget.playlistId &&
        _scrollController.hasClients) {
      _scrollController.jumpTo(0);
      _selectMode = false;
      _selected.clear();
    }
  }

  /// 长按进入多选模式并选中触发的那首歌。
  void _enterSelect(Track track) => setState(() {
    _selectMode = true;
    _selected.add(track.key.toString());
  });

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
  Future<void> _downloadSelected(CatalogFeedQuery query) async {
    final chosen = ref
        .read(catalogFeedProvider(query))
        .tracks
        .where((track) => _selected.contains(track.key.toString()))
        .toList();
    final choice = await chooseDownloadQuality(context, chosen);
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
    if (selected != null) {
      ref.watch(catalogFeedProvider(selected));
      _scheduleLoadMore();
    }
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;

    return Scaffold(
      resizeToAvoidBottomInset: false,
      body: NoraPageBackdrop(
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              // 玻璃态头部
              _buildHeader(context),

              // 歌单内容
              Expanded(
                child: RefreshIndicator(
                  onRefresh: () async {
                    HapticFeedback.mediumImpact();
                    if (selected != null) {
                      await ref
                          .read(catalogFeedProvider(selected).notifier)
                          .refresh();
                    }
                  },
                  child: selected == null
                      ? _buildLocalPlaylistView(tokens)
                      : _buildCatalogPlaylistView(selected, tokens),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// 页首返回按钮区。
  Widget _buildHeader(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      child: Align(
        alignment: Alignment.centerLeft,
        child: _PressableIcon(
          icon: Icons.arrow_back,
          onTap: () => routeBack(context, '/discover'),
        ),
      ),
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
                  colors: [tokens.colors.accent, tokens.colors.accent],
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
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: tokens.colors.textPrimary,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              '请从音乐库打开本地歌单',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                color: tokens.colors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 平台歌单列表视图：复用目录 feed，支持长按多选、批量下载与滚动分页加载。
  Widget _buildCatalogPlaylistView(
    CatalogFeedQuery query,
    NoraThemeTokens tokens,
  ) {
    final feed = ref.watch(catalogFeedProvider(query));
    final tracks = feed.tracks;
    return ListView(
      controller: _scrollController,
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 120),
      children: [
        // 歌曲列表
        CatalogFeedBody(
          query: query,
          selectMode: _selectMode,
          selectedKeys: _selected,
          onTrackLongPress: _enterSelect,
          onTrackSelectToggle: _toggleSelect,
          selectionBar: _selectMode && tracks.isNotEmpty
              ? TrackSelectionBar(
                  selectedCount: _selected.length,
                  allSelected: _selected.length == tracks.length,
                  onToggleAll: () => _toggleAll(query),
                  onDownload: () => unawaited(_downloadSelected(query)),
                  onCancel: _cancelSelect,
                )
              : null,
        ),
      ],
    );
  }
}

/// 带按下缩放动效与轻触反馈的图标按钮。
class _PressableIcon extends StatefulWidget {
  const _PressableIcon({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback onTap;

  @override
  State<_PressableIcon> createState() => _PressableIconState();
}

/// 管理 _PressableIcon 的按下/回弹缩放动画。
class _PressableIconState extends State<_PressableIcon>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _scaleAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 100),
    );
    _scaleAnimation = Tween<double>(
      begin: 1.0,
      end: 0.92,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOut));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;

    return GestureDetector(
      onTapDown: (_) {
        HapticFeedback.lightImpact();
        _controller.forward();
      },
      onTapUp: (_) => _controller.reverse(),
      onTapCancel: () => _controller.reverse(),
      onTap: widget.onTap,
      child: ScaleTransition(
        scale: _scaleAnimation,
        child: Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: tokens.colors.surface,
            borderRadius: BorderRadius.circular(tokens.shape.sm),
            border: Border.all(color: tokens.colors.hairline),
          ),
          child: Icon(widget.icon, size: 18, color: tokens.colors.textPrimary),
        ),
      ),
    );
  }
}
