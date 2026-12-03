import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/designsystem/cover_image.dart';
import 'package:noramusic/designsystem/glass/glass_bottom_bar.dart';
import 'package:noramusic/designsystem/glass/nora_floating_chrome.dart';
import 'package:noramusic/designsystem/nora_anchored_menu.dart';
import 'package:noramusic/designsystem/nora_backdrop.dart';
import 'package:noramusic/designsystem/nora_sheet.dart';
import 'package:noramusic/designsystem/source_chip.dart';
import 'package:noramusic/designsystem/track_row.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/features/catalog/presentation/catalog_artwork.dart';
import 'package:noramusic/features/catalog/presentation/catalog_track_actions.dart';
import 'package:noramusic/features/library/presentation/download_quality_dialog.dart';
import 'package:noramusic/features/library/presentation/library_page.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';
import 'package:noramusic/routing/route_pages.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

enum _FavoriteSort { recent, title }

/// 收藏页：紧凑封面拼贴 Hero、播放/随机双等宽操作、页内搜索、锚点排序管理与吸顶多选栏。
class FavoritesPage extends ConsumerStatefulWidget {
  const FavoritesPage({super.key});

  @override
  ConsumerState<FavoritesPage> createState() => _FavoritesPageState();
}

class _FavoritesPageState extends ConsumerState<FavoritesPage> {
  final _searchController = TextEditingController();
  final Set<String> _selected = {};

  bool _selectMode = false;
  bool _searchOpen = false;
  bool _scrolled = false;
  String _query = '';
  _FavoriteSort _sort = _FavoriteSort.recent;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _enterSelect([String? initialKey]) => setState(() {
    _searchOpen = false;
    _selectMode = true;
    if (initialKey != null) _selected.add(initialKey);
  });

  void _toggleSelect(String key) => setState(() {
    if (!_selected.remove(key)) _selected.add(key);
  });

  void _cancelSelect() => setState(() {
    _selectMode = false;
    _selected.clear();
  });

  void _toggleAll(List<Track> tracks) => setState(() {
    final keys = tracks.map((track) => track.key.toString()).toSet();
    if (_selected.length == keys.length && keys.isNotEmpty) {
      _selected.clear();
    } else {
      _selected
        ..clear()
        ..addAll(keys);
    }
  });

  void _openSearch() => setState(() {
    _selectMode = false;
    _selected.clear();
    _searchOpen = true;
  });

  void _closeSearch() => setState(() {
    _searchOpen = false;
    _query = '';
    _searchController.clear();
  });

  bool _handleScroll(ScrollNotification notification) {
    if (notification.depth == 0 && notification.metrics.axis == Axis.vertical) {
      final scrolled = notification.metrics.pixels > 8.0;
      if (scrolled != _scrolled) {
        setState(() => _scrolled = scrolled);
      }
    }
    return false;
  }

  List<Track> _visibleTracks(List<Track> source) {
    Iterable<Track> list = source;
    final q = _query.trim().toLowerCase();
    if (q.isNotEmpty) {
      list = list.where((track) {
        final title = track.title.toLowerCase();
        final artists = track.artists
            .map((a) => a.name.toLowerCase())
            .join(' ');
        final sourceName = SourceChip.nameOf(track.sourceLabel).toLowerCase();
        return title.contains(q) ||
            artists.contains(q) ||
            sourceName.contains(q);
      });
    }
    final result = list.toList();
    if (_sort == _FavoriteSort.title) {
      result.sort(
        (a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()),
      );
    }
    return result;
  }

  void _playAll(List<Track> tracks, {bool shuffle = false}) {
    if (tracks.isEmpty) return;
    final queue = List<Track>.of(tracks);
    if (shuffle && queue.length > 1) {
      queue.shuffle(math.Random());
    }
    unawaited(ref.read(playerProvider.notifier).playCatalogQueue(queue));
  }

  Future<void> _downloadSelected(
    List<Track> tracks, {
    required BuildContext anchorContext,
  }) async {
    final chosen = tracks
        .where((track) => _selected.contains(track.key.toString()))
        .toList();
    if (chosen.isEmpty) return;
    final choice = await chooseDownloadQuality(
      context,
      chosen,
      anchorContext: anchorContext,
      horizontalAlign: Alignment.centerLeft,
    );
    if (!mounted || choice == null) return;
    final result = ref
        .read(libraryProvider.notifier)
        .createDownloadTasks(chosen, quality: choice.quality);
    _cancelSelect();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          result.created == 0 ? '所选歌曲已在下载任务中' : '已加入 ${result.created} 首下载任务',
        ),
      ),
    );
  }

  Future<void> _addSelectedToPlaylist(
    List<Track> tracks, {
    required BuildContext anchorContext,
  }) async {
    final chosen = tracks
        .where((track) => _selected.contains(track.key.toString()))
        .toList();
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
    for (final track in chosen) {
      if (library.addTrack(target.id, track)) added += 1;
    }
    _cancelSelect();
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

  Future<void> _removeSelectedFavorites() async {
    if (_selected.isEmpty) return;
    final count = _selected.length;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => NoraGlassDialog(
        equalWidthActions: true,
        title: const Text('取消收藏？'),
        content: Text('将从「我的收藏」中移除已选的 $count 首歌曲。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('移除'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    final removed = ref
        .read(playerProvider.notifier)
        .removeFavoriteIds(_selected);
    _cancelSelect();
    if (removed > 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('已取消收藏 $removed 首歌曲')),
      );
    }
  }

  Future<void> _openMoreMenu(
    BuildContext anchorContext,
    bool hasTracks,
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
          if (hasTracks)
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
              Icons.schedule_rounded,
              size: tokens.heights.iconMd,
              color: _sort == _FavoriteSort.recent
                  ? tokens.colors.accent
                  : tokens.colors.textPrimary,
            ),
            title: '最近收藏',
            selected: _sort == _FavoriteSort.recent,
            trailing: _sort == _FavoriteSort.recent
                ? Icon(
                    Icons.check_rounded,
                    size: 18,
                    color: tokens.colors.accent,
                  )
                : null,
            onTap: () {
              Navigator.of(menuContext).pop();
              setState(() => _sort = _FavoriteSort.recent);
            },
          ),
          NoraAnchoredMenuItem(
            leading: Icon(
              Icons.sort_by_alpha_rounded,
              size: tokens.heights.iconMd,
              color: _sort == _FavoriteSort.title
                  ? tokens.colors.accent
                  : tokens.colors.textPrimary,
            ),
            title: '按歌名排序',
            selected: _sort == _FavoriteSort.title,
            trailing: _sort == _FavoriteSort.title
                ? Icon(
                    Icons.check_rounded,
                    size: 18,
                    color: tokens.colors.accent,
                  )
                : null,
            onTap: () {
              Navigator.of(menuContext).pop();
              setState(() => _sort = _FavoriteSort.title);
            },
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = NoraThemeTokens.of(context);
    final space = tokens.space;
    final dark = tokens.brightness == Brightness.dark;
    final player = ref.watch(playerProvider);
    ref.watch(libraryProvider);
    final library = ref.read(libraryProvider.notifier);

    final allTracks = [
      for (final id in player.favorites) ?player.favoriteCatalogTracks[id],
    ];
    final visibleTracks = _visibleTracks(allTracks);
    final currentTrackId = player.catalogTrack?.key.toString();
    final allSelected =
        visibleTracks.isNotEmpty && _selected.length == visibleTracks.length;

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
      toolbar = _FavoritesSelectToolbar(
        selectedCount: _selected.length,
        allSelected: allSelected,
        onToggleAll: () => _toggleAll(visibleTracks),
        onDone: _cancelSelect,
      );
    } else if (_searchOpen) {
      toolbar = _FavoritesSearchToolbar(
        controller: _searchController,
        onChanged: (value) => setState(() => _query = value),
        onClear: () => setState(() {
          _query = '';
          _searchController.clear();
        }),
        onClose: _closeSearch,
      );
    } else {
      toolbar = _FavoritesNormalToolbar(
        hasTracks: allTracks.isNotEmpty,
        enableBlur: enableBlur,
        height: headerHeight,
        onBack: () => routeBack(context, '/library'),
        onSearch: _openSearch,
        onMore: (moreContext) => _openMoreMenu(moreContext, allTracks.isNotEmpty),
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
                        _BatchActionBar(
                          horizontalPadding: insets,
                          hasSelection: _selected.isNotEmpty,
                          onDownload: (anchorContext) => unawaited(
                            _downloadSelected(
                              visibleTracks,
                              anchorContext: anchorContext,
                            ),
                          ),
                          onAddToPlaylist: (anchorContext) => unawaited(
                            _addSelectedToPlaylist(
                              visibleTracks,
                              anchorContext: anchorContext,
                            ),
                          ),
                          onRemoveFavorites: () =>
                              unawaited(_removeSelectedFavorites()),
                        ),
                      ],
                      Expanded(
                        child: CustomScrollView(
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
                                  bottom: space.md + 2,
                                ),
                                sliver: SliverToBoxAdapter(
                                  child: _FavoritesHero(
                                    tracks: allTracks,
                                    sort: _sort,
                                    onPlayAll: () => _playAll(allTracks),
                                    onShufflePlay: () =>
                                        _playAll(allTracks, shuffle: true),
                                  ),
                                ),
                              ),
                            if (allTracks.isEmpty)
                              SliverPadding(
                                padding: insets.copyWith(top: space.xl),
                                sliver: const SliverToBoxAdapter(
                                  child: InlineEmpty(
                                    icon: Icons.favorite_border_rounded,
                                    title: '还没有收藏歌曲',
                                    description: '在播放器或歌曲列表中点击心形按钮收藏歌曲。',
                                  ),
                                ),
                              )
                            else if (visibleTracks.isEmpty)
                              SliverPadding(
                                padding: insets.copyWith(top: space.xl),
                                sliver: SliverToBoxAdapter(
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const InlineEmpty(
                                        icon: Icons.search_off_rounded,
                                        title: '没有找到匹配的收藏',
                                        description: '试试更换歌名、歌手或平台关键词。',
                                      ),
                                      SizedBox(height: space.sm),
                                      TextButton(
                                        onPressed: _closeSearch,
                                        child: const Text('清空搜索'),
                                      ),
                                    ],
                                  ),
                                ),
                              )
                            else
                              SliverPadding(
                                padding: insets,
                                sliver: SliverList.builder(
                                  itemCount: visibleTracks.length,
                                  itemBuilder: (context, index) {
                                    final track = visibleTracks[index];
                                    final keyStr = track.key.toString();
                                    return TrackRow(
                                      key: ValueKey('favorite-$keyStr'),
                                      layout: TrackRowLayout.libraryPlaylist,
                                      rank: index + 1,
                                      title: track.title,
                                      artist: track.artists
                                          .map((artist) => artist.name)
                                          .join(' / '),
                                      album: track.album?.title,
                                      source: track.sourceLabel,
                                      cover: catalogTrackCover(ref, track),
                                      isPlaying: currentTrackId == keyStr,
                                      isDownloaded: library.isDownloaded(track),
                                      selectMode: _selectMode,
                                      selected: _selected.contains(keyStr),
                                      onLongPress: () => _enterSelect(keyStr),
                                      onSelectToggle: () =>
                                          _toggleSelect(keyStr),
                                      onTap: () => ref
                                          .read(playerProvider.notifier)
                                          .playCatalogTrack(track),
                                      onMoreWithContext: (anchorContext) =>
                                          showCatalogTrackActions(
                                            context,
                                            track,
                                            anchorContext: anchorContext,
                                          ),
                                    );
                                  },
                                ),
                              ),
                            const NoraFloatingDockSpacer(),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                // 顶部无硬边渐进式毛玻璃羽化（与发现页一致，无水平分割线）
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
                      duration:
                          reduceMotion ? Duration.zero : tokens.motion.normal,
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

class _FavoritesNormalToolbar extends StatelessWidget {
  const _FavoritesNormalToolbar({
    required this.hasTracks,
    required this.enableBlur,
    required this.height,
    required this.onBack,
    required this.onSearch,
    required this.onMore,
  });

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
                tooltip: '搜索收藏',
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
              '我的收藏',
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

class _FavoritesHero extends ConsumerWidget {
  const _FavoritesHero({
    required this.tracks,
    required this.sort,
    required this.onPlayAll,
    required this.onShufflePlay,
  });

  final List<Track> tracks;
  final _FavoriteSort sort;
  final VoidCallback onPlayAll;
  final VoidCallback onShufflePlay;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = NoraThemeTokens.of(context);
    final home = NoraHomeTokens.of(context);
    final colors = tokens.colors;
    final space = tokens.space;
    final hasTracks = tracks.isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            _FavoritesCoverCollage(tracks: tracks),
            SizedBox(width: space.lg),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '共收藏 ${tracks.length} 首',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: tokens.typo.title.copyWith(
                      fontSize: 19,
                      color: colors.textPrimary,
                      letterSpacing: -0.2,
                    ),
                  ),
                  SizedBox(height: space.sm),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        sort == _FavoriteSort.recent
                            ? Icons.schedule_rounded
                            : Icons.sort_by_alpha_rounded,
                        size: 14,
                        color: colors.accent,
                        applyTextScaling: false,
                      ),
                      SizedBox(width: space.xs),
                      Text(
                        sort == _FavoriteSort.recent ? '按最近收藏排序' : '按歌名排序',
                        style: tokens.typo.caption.copyWith(
                          color: colors.textSecondary,
                          fontWeight: FontWeight.w500,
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
                onPressed: hasTracks ? onPlayAll : null,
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
                label: Text(
                  '播放全部',
                  style: tokens.typo.bodyStrong.copyWith(
                    color: colors.textOnAccent,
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
                  onTap: hasTracks ? onShufflePlay : null,
                  child: SizedBox(
                    height: 44,
                    child: Opacity(
                      opacity: hasTracks ? 1.0 : 0.45,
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
                          Text(
                            '随机播放',
                            style: tokens.typo.bodyStrong.copyWith(
                              color: colors.textPrimary,
                            ),
                          ),
                        ],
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

class _FavoritesCoverCollage extends ConsumerWidget {
  const _FavoritesCoverCollage({required this.tracks});

  final List<Track> tracks;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = NoraThemeTokens.of(context);
    final home = NoraHomeTokens.of(context);
    final colors = tokens.colors;
    final dark = tokens.brightness == Brightness.dark;
    const size = 92.0;
    final radius = BorderRadius.circular(18);
    final covers = [
      for (final track in tracks) ?catalogTrackCover(ref, track),
    ].take(4).toList();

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
        semanticLabel: '我的收藏封面',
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
            Icons.favorite_rounded,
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
                        Icons.favorite_rounded,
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

class _FavoritesSelectToolbar extends StatelessWidget {
  const _FavoritesSelectToolbar({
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

class _FavoritesSearchToolbar extends StatelessWidget {
  const _FavoritesSearchToolbar({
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
                        hintText: '搜索收藏歌曲、歌手…',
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

class _BatchActionBar extends StatelessWidget {
  const _BatchActionBar({
    required this.horizontalPadding,
    required this.hasSelection,
    required this.onDownload,
    required this.onAddToPlaylist,
    required this.onRemoveFavorites,
  });

  final EdgeInsets horizontalPadding;
  final bool hasSelection;
  final ValueChanged<BuildContext> onDownload;
  final ValueChanged<BuildContext> onAddToPlaylist;
  final VoidCallback onRemoveFavorites;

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
              builder: (downloadContext) => _BatchActionChip(
                icon: Icons.download_rounded,
                label: '下载',
                enabled: hasSelection,
                primary: true,
                border: home.cardBorder,
                onTap: () => onDownload(downloadContext),
              ),
            ),
          ),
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
              icon: Icons.favorite_border_rounded,
              label: '取消收藏',
              enabled: hasSelection,
              destructive: true,
              border: home.cardBorder,
              onTap: onRemoveFavorites,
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
    this.primary = false,
    this.destructive = false,
  });

  final IconData icon;
  final String label;
  final bool enabled;
  final BorderSide border;
  final VoidCallback onTap;
  final bool primary;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraThemeTokens.of(context);
    final colors = tokens.colors;
    final bg = primary ? colors.accent : colors.surface;
    final fg = primary
        ? colors.textOnAccent
        : (destructive ? colors.danger : colors.textPrimary);

    return Opacity(
      opacity: enabled ? 1.0 : 0.42,
      child: Material(
        color: bg,
        shape: StadiumBorder(side: primary ? BorderSide.none : border),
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
