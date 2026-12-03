import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/core/platform/app_platform.dart';
import 'package:noramusic/designsystem/cover_image.dart';
import 'package:noramusic/designsystem/glass/glass_bottom_bar.dart';
import 'package:noramusic/designsystem/glass/nora_floating_chrome.dart';
import 'package:noramusic/designsystem/nora_anchored_menu.dart';
import 'package:noramusic/designsystem/nora_backdrop.dart';
import 'package:noramusic/designsystem/nora_sheet.dart';
import 'package:noramusic/designsystem/skeleton/nora_skeleton.dart';
import 'package:noramusic/designsystem/track_row.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/features/catalog/presentation/catalog_artwork.dart';
import 'package:noramusic/features/catalog/presentation/catalog_track_actions.dart';
import 'package:noramusic/features/library/application/local_music.dart';
import 'package:noramusic/features/library/application/offline_library.dart';
import 'package:noramusic/features/library/presentation/library_page.dart'
    show
        InlineEmpty,
        LibraryPlaylist,
        libraryProvider,
        showCreatePlaylistDialog;
import 'package:noramusic/features/player/presentation/player_notifier.dart';
import 'package:noramusic/routing/route_pages.dart';
import 'package:noramusic/theme/tokens/playlist_detail_tokens.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

enum _OfflineFilter {
  all('全部'),
  downloaded('已下载'),
  cached('缓存');

  const _OfflineFilter(this.label);

  final String label;

  bool includes(OfflineTrack entry) => switch (this) {
    all => true,
    downloaded => entry.hasLocalFile,
    cached => !entry.hasLocalFile,
  };
}

enum _OfflineSort { title, downloadedFirst }

/// 下载和播放缓存的浏览、搜索与管理页面。
///
/// 采用与「我的收藏」统一的浮动毛玻璃顶栏、紧凑封面拼贴 Hero、双等宽播放操作、
/// 分类胶囊筛选、锚点管理菜单、页内搜索与吸顶多选栏。
class OfflinePage extends ConsumerStatefulWidget {
  const OfflinePage({super.key});

  @override
  ConsumerState<OfflinePage> createState() => _OfflinePageState();
}

class _OfflinePageState extends ConsumerState<OfflinePage> {
  static const _title = '离线与本地';

  final _searchController = TextEditingController();
  final _scroll = ScrollController();
  final _selected = <SongKey>{};

  _OfflineFilter _filter = _OfflineFilter.all;
  _OfflineSort _sort = _OfflineSort.title;
  bool _searchOpen = false;
  bool _selectMode = false;
  bool _scrolled = false;
  bool _removing = false;
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _resultsChanged([VoidCallback? update]) {
    setState(() {
      update?.call();
      _selected.clear();
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  void _enterSelect([SongKey? initialKey]) => setState(() {
    _searchOpen = false;
    _selectMode = true;
    if (initialKey != null) _selected.add(initialKey);
  });

  void _toggleSelect(SongKey key) => setState(() {
    if (!_selected.remove(key)) _selected.add(key);
  });

  void _cancelSelection() => setState(() {
    _selectMode = false;
    _selected.clear();
  });

  void _openSearch() => setState(() {
    _selectMode = false;
    _selected.clear();
    _searchOpen = true;
  });

  void _closeSearch() {
    _searchController.clear();
    _resultsChanged(() {
      _searchOpen = false;
      _query = '';
    });
  }

  bool _handleScroll(ScrollNotification notification) {
    if (notification.depth == 0 && notification.metrics.axis == Axis.vertical) {
      final scrolled = notification.metrics.pixels > 8.0;
      if (scrolled != _scrolled) {
        setState(() => _scrolled = scrolled);
      }
    }
    return false;
  }

  void _toggleAll(List<OfflineTrack> entries, bool allSelected) {
    setState(() {
      _selected.clear();
      if (!allSelected) {
        _selected.addAll(entries.map((entry) => entry.track.key));
      }
    });
  }

  List<OfflineTrack> _visibleEntries(List<OfflineTrack> source) {
    final q = _query.trim().toLowerCase();
    final filtered = source.where((entry) {
      if (!_filter.includes(entry)) return false;
      if (q.isEmpty) return true;
      final track = entry.track;
      return track.title.toLowerCase().contains(q) ||
          track.artists.any((artist) => artist.name.toLowerCase().contains(q));
    }).toList();

    if (_sort == _OfflineSort.downloadedFirst) {
      filtered.sort((a, b) {
        if (a.hasLocalFile != b.hasLocalFile) {
          return a.hasLocalFile ? -1 : 1;
        }
        return a.track.title.toLowerCase().compareTo(
          b.track.title.toLowerCase(),
        );
      });
    }
    return filtered;
  }

  Future<void> _play(
    List<OfflineTrack> entries, {
    bool shuffle = false,
    Track? start,
  }) {
    if (entries.isEmpty) return Future.value();
    final queue = [for (final entry in entries) entry.track];
    if (shuffle && queue.length > 1) {
      queue.shuffle(math.Random());
    }
    return ref
        .read(playerProvider.notifier)
        .playCatalogQueue(queue, startTrack: start, offlineOnly: true);
  }

  Future<void> _openMoreMenu(
    BuildContext anchorContext,
    bool hasVisibleTracks,
  ) async {
    final tokens = NoraThemeTokens.of(context);
    await showNoraAnchoredMenu<void>(
      context,
      anchorContext: anchorContext,
      width: 176,
      horizontalAlign: Alignment.centerRight,
      builder: (menuContext) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (hasVisibleTracks)
            NoraAnchoredMenuItem(
              leading: Icon(
                Icons.checklist_rounded,
                size: tokens.heights.iconMd,
                color: tokens.colors.textPrimary,
              ),
              title: '批量管理',
              onTap: () {
                Navigator.of(menuContext).pop();
                _enterSelect();
              },
            ),
          NoraAnchoredMenuItem(
            leading: Icon(
              Icons.sort_by_alpha_rounded,
              size: tokens.heights.iconMd,
              color: _sort == _OfflineSort.title
                  ? tokens.colors.accent
                  : tokens.colors.textPrimary,
            ),
            title: '按歌名排序',
            selected: _sort == _OfflineSort.title,
            trailing: _sort == _OfflineSort.title
                ? Icon(
                    Icons.check_rounded,
                    size: 18,
                    color: tokens.colors.accent,
                  )
                : null,
            onTap: () {
              Navigator.of(menuContext).pop();
              setState(() => _sort = _OfflineSort.title);
            },
          ),
          NoraAnchoredMenuItem(
            leading: Icon(
              Icons.download_done_rounded,
              size: tokens.heights.iconMd,
              color: _sort == _OfflineSort.downloadedFirst
                  ? tokens.colors.accent
                  : tokens.colors.textPrimary,
            ),
            title: '已下载优先',
            selected: _sort == _OfflineSort.downloadedFirst,
            trailing: _sort == _OfflineSort.downloadedFirst
                ? Icon(
                    Icons.check_rounded,
                    size: 18,
                    color: tokens.colors.accent,
                  )
                : null,
            onTap: () {
              Navigator.of(menuContext).pop();
              setState(() => _sort = _OfflineSort.downloadedFirst);
            },
          ),
        ],
      ),
    );
  }

  Future<void> _showTrackActions(
    OfflineTrack entry, {
    required BuildContext anchorContext,
  }) async {
    final track = entry.track;
    final tokens = NoraThemeTokens.of(context);
    final action = await showNoraAnchoredMenu<String>(
      context,
      anchorContext: anchorContext,
      width: 188,
      horizontalAlign: Alignment.centerRight,
      builder: (menuContext) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          NoraAnchoredMenuItem(
            leading: Icon(
              Icons.playlist_add_rounded,
              size: tokens.heights.iconMd,
              color: tokens.colors.textPrimary,
            ),
            title: '加入歌单',
            onTap: () => Navigator.of(menuContext).pop('playlist'),
          ),
          NoraAnchoredMenuItem(
            leading: Icon(
              Icons.delete_outline_rounded,
              size: tokens.heights.iconMd,
              color: tokens.colors.danger,
            ),
            title: entry.hasLocalFile ? '删除离线文件' : '删除播放缓存',
            destructive: true,
            onTap: () => Navigator.of(menuContext).pop('remove'),
          ),
        ],
      ),
    );
    if (!mounted || action == null) return;
    if (action == 'playlist') {
      await CatalogTrackActions.choosePlaylist(context, ref, track);
    } else if (action == 'remove') {
      await _confirmRemoval([entry]);
    }
  }

  Future<void> _addSelectedToPlaylist(
    List<OfflineTrack> chosen, {
    required BuildContext anchorContext,
  }) async {
    if (chosen.isEmpty) return;
    final library = ref.read(libraryProvider.notifier);
    final playlists = library.playlists;
    if (playlists.isEmpty) {
      await showCreatePlaylistDialog(context, ref);
      return;
    }
    final target = await showNoraAnchoredMenu<LibraryPlaylist>(
      context,
      anchorContext: anchorContext,
      width: 212,
      horizontalAlign: Alignment.centerLeft,
      builder: (menuContext) {
        final tokens = NoraThemeTokens.of(menuContext);
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final playlist in playlists)
              NoraAnchoredMenuItem(
                leading: Icon(
                  Icons.queue_music_rounded,
                  size: tokens.heights.iconMd,
                  color: tokens.colors.textPrimary,
                ),
                title: playlist.title,
                trailing: Text(
                  '${playlist.tracks.length} 首',
                  style: tokens.typo.caption.copyWith(
                    color: tokens.colors.textTertiary,
                  ),
                ),
                onTap: () => Navigator.of(menuContext).pop(playlist),
              ),
          ],
        );
      },
    );
    if (!mounted || target == null) return;
    var added = 0;
    for (final entry in chosen) {
      if (library.addTrack(target.id, entry.track)) added += 1;
    }
    _cancelSelection();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          added == 0
              ? '所选歌曲已在「${target.title}」中'
              : '已将 $added 首歌曲加入「${target.title}」',
        ),
      ),
    );
  }

  Future<void> _confirmRemoval(List<OfflineTrack> entries) async {
    if (entries.isEmpty || _removing) return;
    final tokens = NoraThemeTokens.of(context);
    final single = entries.length == 1 ? entries.single : null;
    final description = single == null
        ? '将移除 ${entries.length} 首歌曲的所选离线副本。'
        : '将删除「${single.track.title}」的${single.hasLocalFile ? '本地文件' : '播放缓存'}。';
    final confirmed = await showNoraDialog<bool>(
      context: context,
      builder: (dialogContext) => NoraGlassDialog(
        equalWidthActions: true,
        title: const Text('移除离线歌曲？'),
        content: Text(description),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: FilledButton.styleFrom(
              backgroundColor: tokens.colors.danger,
              foregroundColor: tokens.colors.textOnAccent,
            ),
            child: const Text('移除'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true || _removing) return;

    setState(() => _removing = true);
    int failures;
    try {
      failures = await ref.read(offlineTrackRemovalProvider)(entries);
    } catch (_) {
      failures = entries.length;
    }
    if (!mounted) return;
    setState(() => _removing = false);
    if (failures == 0) _cancelSelection();
    final removed = entries.length - failures;
    final feedback = switch (failures) {
      0 => '已移除 $removed 首离线歌曲',
      _ when removed == 0 => '移除失败，请稍后重试',
      _ => '已移除 $removed 首，$failures 首移除失败',
    };
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(feedback)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = NoraThemeTokens.of(context);
    final space = tokens.space;
    final dark = tokens.brightness == Brightness.dark;
    final offline = ref.watch(offlineInventoryProvider);
    final tracks = offline.value ?? const <OfflineTrack>[];
    final downloadedCount = tracks.where((entry) => entry.hasLocalFile).length;
    final cachedCount = tracks.length - downloadedCount;
    final filtered = _visibleEntries(tracks);
    final chosen = filtered
        .where((entry) => _selected.contains(entry.track.key))
        .toList();
    final allSelected = filtered.isNotEmpty && chosen.length == filtered.length;
    final playingKey = ref.watch(
      playerProvider.select((state) => state.catalogTrack?.key),
    );

    final safeTop = math.max(
      MediaQuery.viewPaddingOf(context).top,
      MediaQuery.paddingOf(context).top,
    );
    final headerTop = safeTop + space.sm;
    const headerHeight = 42.0;
    final contentTopInset = headerTop + headerHeight + space.md;
    final enableBlur = NoraFloatingGlass.blurEnabledOf(context);
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final fadeHeight = headerTop + headerHeight * 0.72;

    final Widget toolbar;
    if (_selectMode) {
      toolbar = _OfflineSelectToolbar(
        selectedCount: chosen.length,
        allSelected: allSelected,
        onToggleAll: () => _toggleAll(filtered, allSelected),
        onDone: _cancelSelection,
      );
    } else if (_searchOpen) {
      toolbar = _OfflineSearchToolbar(
        controller: _searchController,
        onChanged: (value) => _resultsChanged(() => _query = value),
        onClear: () {
          _searchController.clear();
          _resultsChanged(() => _query = '');
        },
        onClose: _closeSearch,
      );
    } else {
      toolbar = _OfflineNormalToolbar(
        title: _title,
        hasTracks: tracks.isNotEmpty,
        enableBlur: enableBlur,
        height: headerHeight,
        onBack: () => routeBack(context, '/library'),
        onSearch: _openSearch,
        onMore: (moreContext) =>
            _openMoreMenu(moreContext, filtered.isNotEmpty),
      );
    }

    return Scaffold(
      body: NoraPageBackdrop(
        showGlow: false,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final insets = NoraFloatingHeader.contentInsetsOf(
              context,
              viewportWidth: constraints.maxWidth,
            );
            return Stack(
              fit: StackFit.expand,
              children: [
                NotificationListener<ScrollNotification>(
                  onNotification: _handleScroll,
                  child: Column(
                    children: [
                      if (_selectMode) ...[
                        SizedBox(height: contentTopInset),
                        _OfflineBatchActionBar(
                          horizontalPadding: insets,
                          hasSelection: chosen.isNotEmpty && !_removing,
                          onAddToPlaylist: (anchorContext) => unawaited(
                            _addSelectedToPlaylist(
                              chosen,
                              anchorContext: anchorContext,
                            ),
                          ),
                          onRemove: () => unawaited(_confirmRemoval(chosen)),
                        ),
                      ],
                      Expanded(
                        child: CustomScrollView(
                          controller: _scroll,
                          physics: const AlwaysScrollableScrollPhysics(),
                          slivers: [
                            if (!_selectMode)
                              SliverToBoxAdapter(
                                child: SizedBox(height: contentTopInset),
                              ),
                            if (!_selectMode && !_searchOpen)
                              SliverPadding(
                                padding: insets.copyWith(
                                  top: space.xs,
                                  bottom: space.md,
                                ),
                                sliver: SliverToBoxAdapter(
                                  child: _OfflineHero(
                                    entries: tracks,
                                    loaded: offline.hasValue,
                                    canPlay: filtered.isNotEmpty,
                                    sort: _sort,
                                    onPlayAll: () => unawaited(_play(filtered)),
                                    onShufflePlay: () => unawaited(
                                      _play(filtered, shuffle: true),
                                    ),
                                  ),
                                ),
                              ),
                            if (!_selectMode)
                              SliverPadding(
                                padding: insets.copyWith(bottom: space.sm + 2),
                                sliver: SliverToBoxAdapter(
                                  child: _OfflineFilterBar(
                                    filter: _filter,
                                    counts: offline.hasValue
                                        ? {
                                            _OfflineFilter.all: tracks.length,
                                            _OfflineFilter.downloaded:
                                                downloadedCount,
                                            _OfflineFilter.cached: cachedCount,
                                          }
                                        : null,
                                    onChanged: (filter) {
                                      if (filter == _filter) return;
                                      _resultsChanged(() => _filter = filter);
                                    },
                                  ),
                                ),
                              ),
                            if (_removing)
                              SliverPadding(
                                padding: insets.copyWith(bottom: space.xs),
                                sliver: const SliverToBoxAdapter(
                                  child: LinearProgressIndicator(),
                                ),
                              ),
                            NoraSkeletonTransition.sliver(
                              loading: offline.isLoading && !offline.hasValue,
                              skeleton: SliverPadding(
                                padding: insets,
                                sliver: const SliverToBoxAdapter(
                                  child: TrackListSkeleton(
                                    ranked: true,
                                    layout: TrackSkeletonLayout.libraryPlaylist,
                                  ),
                                ),
                              ),
                              child: offline.hasError && tracks.isEmpty
                                  ? SliverPadding(
                                      padding: insets.copyWith(top: space.xl),
                                      sliver: SliverToBoxAdapter(
                                        child: Center(
                                          child: TextButton(
                                            onPressed: () => ref.invalidate(
                                              offlineInventoryProvider,
                                            ),
                                            child: const Text('离线歌曲读取失败，点击重试'),
                                          ),
                                        ),
                                      ),
                                    )
                                  : filtered.isEmpty
                                  ? SliverPadding(
                                      padding: insets.copyWith(top: space.xl),
                                      sliver: SliverToBoxAdapter(
                                        child: Column(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            InlineEmpty(
                                              icon: _query.trim().isNotEmpty
                                                  ? Icons.search_off_rounded
                                                  : Icons.library_music_outlined,
                                              title: _query.trim().isNotEmpty
                                                  ? '没有匹配的歌曲'
                                                  : switch (_filter) {
                                                      _OfflineFilter.all =>
                                                        '暂无离线歌曲',
                                                      _OfflineFilter
                                                          .downloaded =>
                                                        '暂无已下载歌曲',
                                                      _OfflineFilter.cached =>
                                                        '暂无播放缓存',
                                                    },
                                              description:
                                                  _query.trim().isNotEmpty
                                                  ? '试试其他关键词。'
                                                  : switch (_filter) {
                                                      _OfflineFilter.all =>
                                                        '下载或已完整缓存的歌曲会出现在这里。',
                                                      _OfflineFilter
                                                          .downloaded =>
                                                        '可从歌曲的更多菜单下载。',
                                                      _OfflineFilter.cached =>
                                                        '开启自动缓存后，缓存完整的歌曲可供离线收听。',
                                                    },
                                            ),
                                            if (_query.trim().isNotEmpty) ...[
                                              SizedBox(height: space.sm),
                                              TextButton(
                                                onPressed: _closeSearch,
                                                child: const Text('清空搜索'),
                                              ),
                                            ],
                                          ],
                                        ),
                                      ),
                                    )
                                  : SliverPadding(
                                      padding: insets,
                                      sliver: SliverList.builder(
                                        itemCount: filtered.length,
                                        itemBuilder: (context, index) {
                                          final entry = filtered[index];
                                          final key = entry.track.key;
                                          return _OfflineTrackRow(
                                            key: ValueKey('offline-$key'),
                                            entry: entry,
                                            rank: index + 1,
                                            isPlaying: playingKey == key,
                                            selecting: _selectMode,
                                            selected: _selected.contains(key),
                                            onTap: () => unawaited(
                                              _play(
                                                filtered,
                                                start: entry.track,
                                              ),
                                            ),
                                            onMoreWithContext:
                                                (anchorContext) => unawaited(
                                                  _showTrackActions(
                                                    entry,
                                                    anchorContext:
                                                        anchorContext,
                                                  ),
                                                ),
                                            onSelect: () => _toggleSelect(key),
                                            onLongPress: () =>
                                                _enterSelect(key),
                                          );
                                        },
                                      ),
                                    ),
                            ),
                            const NoraFloatingDockSpacer(),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                // 顶部无硬边渐进式毛玻璃羽化（与收藏页一致，无水平分割线）
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  height: fadeHeight,
                  child: IgnorePointer(
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(
                        end: (_scrolled || _selectMode || _searchOpen)
                            ? 1.0
                            : 0.0,
                      ),
                      duration: reduceMotion
                          ? Duration.zero
                          : tokens.motion.normal,
                      curve: Curves.easeOutCubic,
                      builder: (context, t, _) {
                        if (t <= 0.001) return const SizedBox.shrink();
                        final canvas = tokens.colors.canvas;
                        final gradientScrim = DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                canvas.withValues(
                                  alpha: (dark ? 0.56 : 0.42) * t,
                                ),
                                canvas.withValues(
                                  alpha: (dark ? 0.24 : 0.16) * t,
                                ),
                                canvas.withValues(alpha: 0),
                              ],
                              stops: const [0.0, 0.58, 1.0],
                            ),
                          ),
                          child: const SizedBox.expand(),
                        );
                        if (!enableBlur) return gradientScrim;
                        final bands = [
                          (headerTop + space.sm, 1.8 * t),
                          (headerTop * 0.88, 3.2 * t),
                          (headerTop * 0.62, 5.0 * t),
                        ];
                        return Stack(
                          fit: StackFit.expand,
                          children: [
                            for (final (bandHeight, sigma) in bands)
                              Positioned(
                                top: 0,
                                left: 0,
                                right: 0,
                                height: bandHeight,
                                child: ClipRect(
                                  child: BackdropFilter(
                                    filter: ImageFilter.blur(
                                      sigmaX: sigma,
                                      sigmaY: sigma,
                                    ),
                                    child: const SizedBox.expand(),
                                  ),
                                ),
                              ),
                            gradientScrim,
                          ],
                        );
                      },
                    ),
                  ),
                ),
                Positioned(
                  top: headerTop,
                  left: insets.left,
                  right: insets.right,
                  height: headerHeight,
                  child: toolbar,
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

ImageProvider<Object>? _resolveOfflineCover(WidgetRef ref, OfflineTrack entry) {
  final track = entry.track;
  final file = entry.file;
  final tags = file == null
      ? null
      : ref.watch(localAudioTagsProvider(file)).value ?? file.tags;
  final coverTrack = isIOS ? file?.sourceTrack ?? track : track;
  return localCover(tags?.artwork) ??
      (coverTrack.key.sourceCode == SourceCode.local &&
              (!isIOS || coverTrack.coverUrl == null)
          ? null
          : catalogTrackCover(ref, coverTrack));
}

class _OfflineNormalToolbar extends StatelessWidget {
  const _OfflineNormalToolbar({
    required this.title,
    required this.hasTracks,
    required this.enableBlur,
    required this.height,
    required this.onBack,
    required this.onSearch,
    required this.onMore,
  });

  final String title;
  final bool hasTracks;
  final bool enableBlur;
  final double height;
  final VoidCallback onBack;
  final VoidCallback onSearch;
  final ValueChanged<BuildContext> onMore;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraThemeTokens.of(context);
    return Stack(
      alignment: Alignment.center,
      children: [
        Row(
          children: [
            _HeaderGlassCircleButton(
              icon: Icons.chevron_left_rounded,
              iconSize: tokens.heights.iconLg,
              tooltip: '返回',
              height: height,
              enableBlur: enableBlur,
              onTap: onBack,
            ),
            const Spacer(),
            if (hasTracks) ...[
              _HeaderGlassCircleButton(
                icon: Icons.search_rounded,
                iconSize: tokens.heights.iconMd,
                tooltip: '搜索离线歌曲',
                height: height,
                enableBlur: enableBlur,
                onTap: onSearch,
              ),
              SizedBox(width: tokens.space.sm),
            ],
            Builder(
              builder: (moreContext) => _HeaderGlassCircleButton(
                icon: Icons.more_horiz_rounded,
                iconSize: tokens.heights.iconMd,
                tooltip: '更多管理',
                height: height,
                enableBlur: enableBlur,
                onTap: () => onMore(moreContext),
              ),
            ),
          ],
        ),
        IgnorePointer(
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: height * 2 + 24),
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: tokens.typo.toolbarTitle.copyWith(
                color: tokens.colors.textPrimary,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _HeaderGlassCircleButton extends StatelessWidget {
  const _HeaderGlassCircleButton({
    required this.icon,
    required this.iconSize,
    required this.tooltip,
    required this.height,
    required this.enableBlur,
    required this.onTap,
  });

  final IconData icon;
  final double iconSize;
  final String tooltip;
  final double height;
  final bool enableBlur;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraThemeTokens.of(context);
    return SizedBox.square(
      dimension: height,
      child: NoraFloatingGlass(
        enableBlur: enableBlur,
        height: height,
        child: Tooltip(
          message: tooltip,
          child: InkWell(
            onTap: onTap,
            child: Center(
              child: Icon(
                icon,
                size: iconSize,
                color: tokens.colors.textPrimary,
                applyTextScaling: false,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _OfflineHero extends ConsumerWidget {
  const _OfflineHero({
    required this.entries,
    required this.loaded,
    required this.canPlay,
    required this.sort,
    required this.onPlayAll,
    required this.onShufflePlay,
  });

  final List<OfflineTrack> entries;
  final bool loaded;
  final bool canPlay;
  final _OfflineSort sort;
  final VoidCallback onPlayAll;
  final VoidCallback onShufflePlay;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = NoraThemeTokens.of(context);
    final home = NoraHomeTokens.of(context);
    final colors = tokens.colors;
    final space = tokens.space;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            _OfflineCoverCollage(entries: entries),
            SizedBox(width: space.lg),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(
                      loaded ? '共 ${entries.length} 首离线歌曲' : '离线与本地',
                      maxLines: 1,
                      style: tokens.typo.title.copyWith(
                        fontSize: 19,
                        color: colors.textPrimary,
                        letterSpacing: -0.2,
                      ),
                    ),
                  ),
                  SizedBox(height: space.xs + 2),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      DecoratedBox(
                        decoration: BoxDecoration(
                          color: colors.success,
                          shape: BoxShape.circle,
                        ),
                        child: const SizedBox.square(
                          dimension:
                              NoraPlaylistDetailTokens.librarySyncDotSize,
                        ),
                      ),
                      SizedBox(width: space.xs + 2),
                      Flexible(
                        child: Text(
                          '离线播放不耗流量',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: tokens.typo.caption.copyWith(
                            color: colors.textSecondary,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: space.xs),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        sort == _OfflineSort.title
                            ? Icons.sort_by_alpha_rounded
                            : Icons.download_done_rounded,
                        size: 14,
                        color: colors.accent,
                        applyTextScaling: false,
                      ),
                      SizedBox(width: space.xs),
                      Flexible(
                        child: Text(
                          sort == _OfflineSort.title ? '按歌名排序' : '已下载优先',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: tokens.typo.caption.copyWith(
                            color: colors.textTertiary,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
        SizedBox(height: space.lg),
        Row(
          spacing: space.sm + 2,
          children: [
            Expanded(
              child: FilledButton.icon(
                onPressed: canPlay ? onPlayAll : null,
                style: FilledButton.styleFrom(
                  backgroundColor: colors.accent,
                  foregroundColor: colors.textOnAccent,
                  disabledBackgroundColor: colors.accent.withValues(
                    alpha: 0.36,
                  ),
                  disabledForegroundColor: colors.textOnAccent.withValues(
                    alpha: 0.78,
                  ),
                  minimumSize: const Size(0, 44),
                  shape: const StadiumBorder(),
                  elevation: 0,
                ),
                icon: const Icon(Icons.play_arrow_rounded, size: 22),
                label: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    '播放全部',
                    maxLines: 1,
                    style: tokens.typo.bodyStrong.copyWith(
                      color: colors.textOnAccent,
                    ),
                  ),
                ),
              ),
            ),
            Expanded(
              child: Material(
                color: colors.surface,
                shape: StadiumBorder(side: home.cardBorder),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: canPlay ? onShufflePlay : null,
                  child: SizedBox(
                    height: 44,
                    child: Opacity(
                      opacity: canPlay ? 1.0 : 0.45,
                      child: Padding(
                        padding: EdgeInsets.symmetric(horizontal: space.sm),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.shuffle_rounded,
                              size: 19,
                              color: colors.accent,
                              applyTextScaling: false,
                            ),
                            SizedBox(width: space.xs + 2),
                            Flexible(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  '随机播放',
                                  maxLines: 1,
                                  style: tokens.typo.bodyStrong.copyWith(
                                    color: colors.textPrimary,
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
            ),
          ],
        ),
      ],
    );
  }
}

class _OfflineCoverCollage extends ConsumerWidget {
  const _OfflineCoverCollage({required this.entries});

  final List<OfflineTrack> entries;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = NoraThemeTokens.of(context);
    final home = NoraHomeTokens.of(context);
    final colors = tokens.colors;
    final dark = tokens.brightness == Brightness.dark;
    const size = 92.0;
    final radius = BorderRadius.circular(18);
    final covers = <ImageProvider<Object>>[];
    for (final entry in entries) {
      if (covers.length >= 4) break;
      final cover = _resolveOfflineCover(ref, entry);
      if (cover != null) covers.add(cover);
    }

    Widget artwork;
    if (covers.length >= 4) {
      const cell = size / 2;
      artwork = Column(
        children: [
          Row(
            children: [
              CoverImage(
                semanticLabel: '',
                size: cell,
                borderRadius: BorderRadius.zero,
                image: covers[0],
              ),
              CoverImage(
                semanticLabel: '',
                size: cell,
                borderRadius: BorderRadius.zero,
                image: covers[1],
              ),
            ],
          ),
          Row(
            children: [
              CoverImage(
                semanticLabel: '',
                size: cell,
                borderRadius: BorderRadius.zero,
                image: covers[2],
              ),
              CoverImage(
                semanticLabel: '',
                size: cell,
                borderRadius: BorderRadius.zero,
                image: covers[3],
              ),
            ],
          ),
        ],
      );
    } else if (covers.isNotEmpty) {
      artwork = CoverImage(
        semanticLabel: '离线与本地封面',
        size: size,
        borderRadius: BorderRadius.zero,
        image: covers.first,
      );
    } else {
      artwork = DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              colors.accent.withValues(alpha: 0.90),
              colors.accentPress,
            ],
          ),
        ),
        child: Center(
          child: Icon(
            Icons.offline_pin_rounded,
            size: 38,
            color: colors.textOnAccent,
          ),
        ),
      );
    }

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: dark ? 0.30 : 0.10),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          borderRadius: radius,
          border: Border.fromBorderSide(home.cardBorder),
        ),
        child: ClipRRect(
          borderRadius: radius,
          child: Stack(
            fit: StackFit.expand,
            children: [
              artwork,
              if (covers.isNotEmpty)
                PositionedDirectional(
                  end: 6,
                  bottom: 6,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: colors.accent.withValues(alpha: 0.92),
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.22),
                          blurRadius: 6,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: SizedBox.square(
                      dimension: 24,
                      child: Icon(
                        Icons.offline_pin_rounded,
                        size: 13,
                        color: colors.textOnAccent,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _OfflineFilterBar extends StatelessWidget {
  const _OfflineFilterBar({
    required this.filter,
    required this.counts,
    required this.onChanged,
  });

  final _OfflineFilter filter;
  final Map<_OfflineFilter, int>? counts;
  final ValueChanged<_OfflineFilter> onChanged;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraThemeTokens.of(context);
    final home = NoraHomeTokens.of(context);
    final colors = tokens.colors;
    final isDark = tokens.brightness == Brightness.dark;
    final accent = isDark ? colors.accent : colors.accentPress;
    const height = 42.0;
    const selectedShadow = NoraPlaylistDetailTokens.librarySelectionShadow;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: isDark ? colors.surfaceVariant : colors.surfaceSunken,
        borderRadius: tokens.shape.rPill,
        border: Border.fromBorderSide(home.cardBorder),
      ),
      child: Padding(
        padding: EdgeInsets.all(tokens.space.xs),
        child: Row(
          children: [
            for (final item in _OfflineFilter.values)
              Expanded(
                child: Semantics(
                  selected: item == filter,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: tokens.shape.rPill,
                      boxShadow: item == filter ? const [selectedShadow] : null,
                    ),
                    child: TextButton(
                      onPressed: () => onChanged(item),
                      style: TextButton.styleFrom(
                        foregroundColor: item == filter
                            ? accent
                            : colors.textSecondary,
                        backgroundColor: item == filter
                            ? colors.surface
                            : Colors.transparent,
                        textStyle: tokens.typo.caption.copyWith(
                          fontWeight: item == filter
                              ? FontWeight.w700
                              : FontWeight.w500,
                        ),
                        padding: EdgeInsets.symmetric(
                          horizontal: tokens.space.xs,
                          vertical: tokens.space.xxs,
                        ),
                        minimumSize: Size(0, height - tokens.space.xs * 2),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        visualDensity: VisualDensity.standard,
                        shape: const StadiumBorder(),
                      ),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          counts == null
                              ? item.label
                              : '${item.label} ${counts![item] ?? 0}',
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _OfflineSelectToolbar extends StatelessWidget {
  const _OfflineSelectToolbar({
    required this.selectedCount,
    required this.allSelected,
    required this.onToggleAll,
    required this.onDone,
  });

  final int selectedCount;
  final bool allSelected;
  final VoidCallback onToggleAll;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraThemeTokens.of(context);
    final colors = tokens.colors;
    return SizedBox(
      height: 44,
      child: Row(
        children: [
          TextButton(
            onPressed: onToggleAll,
            style: TextButton.styleFrom(
              foregroundColor: colors.textPrimary,
              padding: EdgeInsets.symmetric(horizontal: tokens.space.sm),
              minimumSize: const Size(44, 40),
            ),
            child: Text(
              allSelected ? '取消全选' : '全选',
              style: tokens.typo.body.copyWith(color: colors.textPrimary),
            ),
          ),
          Expanded(
            child: Text(
              '已选 $selectedCount 首',
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: tokens.typo.bodyStrong.copyWith(
                color: colors.textPrimary,
              ),
            ),
          ),
          TextButton(
            onPressed: onDone,
            style: TextButton.styleFrom(
              foregroundColor: colors.accent,
              padding: EdgeInsets.symmetric(horizontal: tokens.space.sm),
              minimumSize: const Size(44, 40),
            ),
            child: Text(
              '完成',
              style: tokens.typo.bodyStrong.copyWith(color: colors.accent),
            ),
          ),
        ],
      ),
    );
  }
}

class _OfflineSearchToolbar extends StatelessWidget {
  const _OfflineSearchToolbar({
    required this.controller,
    required this.onChanged,
    required this.onClear,
    required this.onClose,
  });

  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraThemeTokens.of(context);
    final colors = tokens.colors;
    return Row(
      spacing: tokens.space.sm,
      children: [
        Expanded(
          child: NoraFloatingGlass(
            enableBlur: NoraFloatingGlass.blurEnabledOf(context),
            height: 42,
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: tokens.space.md),
              child: Row(
                children: [
                  Icon(
                    Icons.search_rounded,
                    size: 18,
                    color: colors.textTertiary,
                    applyTextScaling: false,
                  ),
                  SizedBox(width: tokens.space.sm),
                  Expanded(
                    child: Semantics(
                      label: '搜索离线歌曲',
                      child: TextField(
                        controller: controller,
                        autofocus: true,
                        onChanged: onChanged,
                        textInputAction: TextInputAction.search,
                        textAlignVertical: TextAlignVertical.center,
                        style: tokens.typo.body.copyWith(
                          fontSize: 14,
                          color: colors.textPrimary,
                        ),
                        decoration: InputDecoration(
                          hintText: '搜索离线歌曲、歌手…',
                          hintStyle: tokens.typo.body.copyWith(
                            fontSize: 14,
                            fontWeight: FontWeight.w400,
                            color: colors.textTertiary,
                          ),
                          filled: false,
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          disabledBorder: InputBorder.none,
                          errorBorder: InputBorder.none,
                          focusedErrorBorder: InputBorder.none,
                          isCollapsed: true,
                          contentPadding: EdgeInsets.zero,
                        ),
                      ),
                    ),
                  ),
                  if (controller.text.isNotEmpty)
                    GestureDetector(
                      onTap: onClear,
                      behavior: HitTestBehavior.opaque,
                      child: Padding(
                        padding: EdgeInsets.only(left: tokens.space.xs),
                        child: Icon(
                          Icons.cancel_rounded,
                          size: 18,
                          color: colors.textTertiary,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        TextButton(
          onPressed: onClose,
          style: TextButton.styleFrom(
            foregroundColor: colors.textSecondary,
            padding: EdgeInsets.symmetric(horizontal: tokens.space.sm),
            minimumSize: const Size(44, 42),
          ),
          child: const Text('取消'),
        ),
      ],
    );
  }
}

class _OfflineBatchActionBar extends StatelessWidget {
  const _OfflineBatchActionBar({
    required this.horizontalPadding,
    required this.hasSelection,
    required this.onAddToPlaylist,
    required this.onRemove,
  });

  final EdgeInsets horizontalPadding;
  final bool hasSelection;
  final ValueChanged<BuildContext> onAddToPlaylist;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraThemeTokens.of(context);
    final home = NoraHomeTokens.of(context);
    return Padding(
      padding: horizontalPadding.copyWith(top: 4, bottom: 10),
      child: Row(
        spacing: tokens.space.sm,
        children: [
          Expanded(
            child: Builder(
              builder: (addContext) => _BatchActionChip(
                icon: Icons.playlist_add_rounded,
                label: '加入歌单',
                enabled: hasSelection,
                border: home.cardBorder,
                onTap: () => onAddToPlaylist(addContext),
              ),
            ),
          ),
          Expanded(
            child: _BatchActionChip(
              icon: Icons.delete_outline_rounded,
              label: '移除离线',
              enabled: hasSelection,
              destructive: true,
              border: home.cardBorder,
              onTap: onRemove,
            ),
          ),
        ],
      ),
    );
  }
}

class _BatchActionChip extends StatelessWidget {
  const _BatchActionChip({
    required this.icon,
    required this.label,
    required this.enabled,
    required this.border,
    required this.onTap,
    this.destructive = false,
  });

  final IconData icon;
  final String label;
  final bool enabled;
  final BorderSide border;
  final VoidCallback onTap;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraThemeTokens.of(context);
    final colors = tokens.colors;
    final fg = destructive ? colors.danger : colors.textPrimary;

    return Opacity(
      opacity: enabled ? 1.0 : 0.42,
      child: Material(
        color: colors.surface,
        shape: StadiumBorder(side: border),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: enabled ? onTap : null,
          child: SizedBox(
            height: 40,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 17, color: fg, applyTextScaling: false),
                SizedBox(width: tokens.space.xs),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: tokens.typo.caption.copyWith(
                      fontWeight: FontWeight.w600,
                      color: fg,
                    ),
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

class _OfflineTrackRow extends ConsumerWidget {
  const _OfflineTrackRow({
    super.key,
    required this.entry,
    required this.rank,
    required this.isPlaying,
    required this.selecting,
    required this.selected,
    required this.onTap,
    required this.onMoreWithContext,
    required this.onSelect,
    required this.onLongPress,
  });

  final OfflineTrack entry;
  final int rank;
  final bool isPlaying;
  final bool selecting;
  final bool selected;
  final VoidCallback onTap;
  final ValueChanged<BuildContext> onMoreWithContext;
  final VoidCallback onSelect;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final track = entry.track;
    final cover = _resolveOfflineCover(ref, entry);
    return TrackRow(
      title: track.title,
      artist: track.artists.map((artist) => artist.name).join(' / '),
      source: entry.hasLocalFile ? '已下载' : '缓存',
      sourceTagSuccess: entry.hasLocalFile,
      reserveSourceSpace: true,
      cover: cover,
      coverSize: NoraPlaylistDetailTokens.trackCoverSize,
      coverRadius: NoraPlaylistDetailTokens.libraryTrackCoverRadius,
      layout: TrackRowLayout.libraryPlaylist,
      rank: rank,
      isPlaying: isPlaying,
      selectMode: selecting,
      selected: selected,
      onTap: onTap,
      onMoreWithContext: onMoreWithContext,
      onSelectToggle: onSelect,
      onLongPress: onLongPress,
    );
  }
}
