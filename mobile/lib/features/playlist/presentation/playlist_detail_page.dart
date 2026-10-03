import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/designsystem/nora_backdrop.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';
import 'package:noramusic/designsystem/glass/glass_card.dart';
import 'package:noramusic/designsystem/track_selection.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/features/catalog/application/catalog_feed.dart';
import 'package:noramusic/features/catalog/presentation/catalog_widgets.dart';
import 'package:noramusic/features/library/presentation/library_page.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';
import 'package:noramusic/routing/route_pages.dart';

class PlaylistDetailPage extends ConsumerStatefulWidget {
  const PlaylistDetailPage({super.key, required this.playlistId});
  final String playlistId;

  @override
  ConsumerState<PlaylistDetailPage> createState() => _PlaylistDetailPageState();
}

class _PlaylistDetailPageState extends ConsumerState<PlaylistDetailPage> {
  final _scrollController = ScrollController();
  bool _checkScheduled = false;
  bool _selectMode = false;
  final Set<String> _selected = {};

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_scheduleLoadMore);
  }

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
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;

    return Scaffold(
      resizeToAvoidBottomInset: false,
      body: NoraPageBackdrop(
        child: SafeArea(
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
        if (feed.playlist != null) ...[
          GlassCard(
            child: ListTile(
              title: Text(feed.playlist!.title),
              subtitle: Text('${tracks.length} 首歌曲'),
              trailing: FilledButton.icon(
                onPressed: tracks.isEmpty
                    ? null
                    : () => ref
                          .read(playerProvider.notifier)
                          .playCatalogQueue(tracks),
                icon: const Icon(Icons.play_arrow),
                label: const Text('播放全部'),
              ),
            ),
          ),
          const SizedBox(height: 12),
        ],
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
                  onDownload: () => _downloadSelected(query),
                  onCancel: _cancelSelect,
                )
              : null,
        ),
      ],
    );
  }
}

class _PressableIcon extends StatefulWidget {
  const _PressableIcon({required this.icon, required this.onTap});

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
