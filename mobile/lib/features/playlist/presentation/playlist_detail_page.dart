import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/core/services/service_support.dart';
import 'package:noramusic/data/services/system_repository.dart';
import 'package:noramusic/designsystem/nora_backdrop.dart';
import 'package:noramusic/designsystem/nora_theme.dart';
import 'package:noramusic/designsystem/view_states.dart';
import 'package:noramusic/designsystem/glass/glass_card.dart';
import 'package:noramusic/designsystem/track_selection.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/features/catalog/application/catalog_feed.dart';
import 'package:noramusic/features/catalog/presentation/catalog_widgets.dart';
import 'package:noramusic/features/library/presentation/library_page.dart';
import 'package:noramusic/routing/route_pages.dart';

class PlaylistDetailPage extends ConsumerStatefulWidget {
  const PlaylistDetailPage({super.key, required this.playlistId});
  final String playlistId;

  @override
  ConsumerState<PlaylistDetailPage> createState() => _PlaylistDetailPageState();
}

class _PlaylistDetailPageState extends ConsumerState<PlaylistDetailPage>
    with SingleTickerProviderStateMixin {
  final _scrollController = ScrollController();
  bool _checkScheduled = false;
  late AnimationController _headerController;
  late Animation<double> _headerAnimation;
  bool _selectMode = false;
  final Set<String> _selected = {};

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_scheduleLoadMore);
    _headerController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
    );
    _headerAnimation = CurvedAnimation(
      parent: _headerController,
      curve: Curves.easeOutCubic,
    );
    _headerController.forward();
  }

  @override
  void didUpdateWidget(covariant PlaylistDetailPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.playlistId != widget.playlistId &&
        _scrollController.hasClients) {
      _scrollController.jumpTo(0);
      _headerController.reset();
      _headerController.forward();
      _selectMode = false;
      _selected.clear();
    }
  }

  void _enterSelect(Track track) => setState(() {
    _selectMode = true;
    _selected.add(track.key.toString());
  });

  void _toggleSelect(Track track) => setState(() {
    final key = track.key.toString();
    if (!_selected.remove(key)) _selected.add(key);
  });

  void _cancelSelect() => setState(() {
    _selectMode = false;
    _selected.clear();
  });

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

  void _downloadSelected(CatalogFeedQuery query) {
    final chosen = ref
        .read(catalogFeedProvider(query))
        .tracks
        .where((track) => _selected.contains(track.key.toString()))
        .toList();
    final result = ref
        .read(libraryProvider.notifier)
        .createDownloadTasks(chosen);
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
    _headerController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    CatalogFeedQuery? query;
    try {
      query = playlistQuery(widget.playlistId);
    } on FormatException {
      // Local playlist IDs belong to the library, not a platform.
    }
    final selected = query;
    if (selected != null) {
      ref.watch(catalogFeedProvider(selected));
      _scheduleLoadMore();
    }
    final ext = NoraThemeExtension.of(context);

    return Scaffold(
      resizeToAvoidBottomInset: false,
      body: NoraPageBackdrop(
        child: SafeArea(
          child: Column(
            children: [
              // 玻璃态头部
              _buildHeader(context, ext),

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
                      ? _buildLocalPlaylistView(ext)
                      : _buildCatalogPlaylistView(selected, ext),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context, NoraThemeExtension ext) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: GlassCard(
        intensity: GlassIntensity.medium,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            children: [
              _PressableIcon(
                icon: Icons.arrow_back,
                onTap: () => routeBack(context, '/discover'),
              ),
              Expanded(
                child: Text(
                  '歌单',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: ext.textPrimary,
                  ),
                ),
              ),
              _PressableIcon(
                icon: Icons.share,
                onTap: () => _share(context),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLocalPlaylistView(NoraThemeExtension ext) {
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
                  colors: [ext.accent, ext.accentSecondary],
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
                color: ext.textPrimary,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              '请从音乐库打开本地歌单',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                color: ext.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCatalogPlaylistView(
    CatalogFeedQuery query,
    NoraThemeExtension ext,
  ) {
    final tracks = ref.watch(catalogFeedProvider(query)).tracks;
    return ListView(
      controller: _scrollController,
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 120),
      children: [
        if (_selectMode && tracks.isNotEmpty)
          TrackSelectionBar(
            selectedCount: _selected.length,
            allSelected: _selected.length == tracks.length,
            onToggleAll: () => _toggleAll(query),
            onDownload: () => _downloadSelected(query),
            onCancel: _cancelSelect,
          ),
        // 歌曲列表
        CatalogFeedBody(
          query: query,
          selectMode: _selectMode,
          selectedKeys: _selected,
          onTrackLongPress: _enterSelect,
          onTrackSelectToggle: _toggleSelect,
        ),
      ],
    );
  }

  Widget _buildPlaylistInfo(CatalogFeedQuery query, NoraThemeExtension ext) {
    return GlassCard(
      intensity: GlassIntensity.medium,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            // 歌单封面占位
            Container(
              width: 140,
              height: 140,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [ext.accent, ext.accentSecondary],
                ),
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                    color: ext.accent.withValues(alpha: 0.3),
                    blurRadius: 20,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: Center(
                child: Icon(
                  Icons.queue_music,
                  size: 48,
                  color: Colors.white.withValues(alpha: 0.9),
                ),
              ),
            ),
            const SizedBox(height: 16),

            // 歌单标题
            Text(
              _getPlaylistTitle(query),
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w900,
                color: ext.textPrimary,
              ),
            ),
            const SizedBox(height: 6),

            // 来源信息
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              decoration: BoxDecoration(
                color: ext.surfaceVariant.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                query.source,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: ext.textSecondary,
                ),
              ),
            ),
            const SizedBox(height: 20),

            // 操作按钮
            Row(
              children: [
                Expanded(
                  child: _ActionButton(
                    icon: Icons.bookmark_border,
                    label: '收藏',
                    primary: false,
                    onTap: () {
                      HapticFeedback.mediumImpact();
                      // TODO: 实现收藏功能
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('收藏功能开发中')),
                      );
                    },
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _ActionButton(
                    icon: Icons.play_arrow,
                    label: '播放',
                    primary: true,
                    onTap: () {
                      HapticFeedback.mediumImpact();
                      // TODO: 播放歌单所有歌曲
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('开始播放歌单')),
                      );
                    },
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  String _getPlaylistTitle(CatalogFeedQuery query) {
    // 从query中提取歌单标题，如果没有则使用默认值
    return query.value.isNotEmpty ? query.value : '歌单详情';
  }

  Future<void> _share(BuildContext context) async {
    HapticFeedback.lightImpact();
    final call = ServiceCall();
    try {
      await const SystemRepository().shareText(
        'NoraMusic 歌单\n${widget.playlistId}',
        call,
      );
    } catch (_) {
      call.cancel();
    }
  }
}

class _PressableIcon extends StatefulWidget {
  const _PressableIcon({
    required this.icon,
    required this.onTap,
  });

  final IconData icon;
  final VoidCallback onTap;

  @override
  State<_PressableIcon> createState() => _PressableIconState();
}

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
    _scaleAnimation = Tween<double>(begin: 1.0, end: 0.92).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeOut),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;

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
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: isDark
                ? ext.surfaceVariant.withValues(alpha: 0.8)
                : ext.surfaceVariant.withValues(alpha: 0.5),
            shape: BoxShape.circle,
            border: isDark
                ? Border.all(
                    color: ext.border.withValues(alpha: 0.3),
                    width: 1,
                  )
                : null,
          ),
          child: Icon(
            widget.icon,
            size: 20,
            color: ext.textPrimary,
          ),
        ),
      ),
    );
  }
}

class _ActionButton extends StatefulWidget {
  const _ActionButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.primary = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool primary;

  @override
  State<_ActionButton> createState() => _ActionButtonState();
}

class _ActionButtonState extends State<_ActionButton>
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
    _scaleAnimation = Tween<double>(begin: 1.0, end: 0.96).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeOut),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);

    return GestureDetector(
      onTapDown: (_) => _controller.forward(),
      onTapUp: (_) => _controller.reverse(),
      onTapCancel: () => _controller.reverse(),
      onTap: widget.onTap,
      child: ScaleTransition(
        scale: _scaleAnimation,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 14),
          decoration: BoxDecoration(
            gradient: widget.primary
                ? LinearGradient(
                    colors: [ext.accent, ext.accentSecondary],
                  )
                : null,
            color: widget.primary ? null : ext.surfaceVariant.withValues(alpha: 0.5),
            borderRadius: BorderRadius.circular(12),
            boxShadow: widget.primary
                ? [
                    BoxShadow(
                      color: ext.accent.withValues(alpha: 0.3),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ]
                : null,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                widget.icon,
                size: 18,
                color: widget.primary ? Colors.white : ext.textPrimary,
              ),
              const SizedBox(width: 6),
              Text(
                widget.label,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: widget.primary ? Colors.white : ext.textPrimary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
