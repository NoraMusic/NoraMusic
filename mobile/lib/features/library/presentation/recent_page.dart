import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/designsystem/glass/glass_bottom_bar.dart';
import 'package:noramusic/designsystem/glass/nora_floating_chrome.dart';
import 'package:noramusic/designsystem/nora_anchored_menu.dart';
import 'package:noramusic/designsystem/nora_backdrop.dart';
import 'package:noramusic/designsystem/source_chip.dart';
import 'package:noramusic/designsystem/track_row.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/features/catalog/presentation/catalog_artwork.dart';
import 'package:noramusic/features/catalog/presentation/catalog_track_actions.dart';
import 'package:noramusic/features/library/application/listening_history.dart';
import 'package:noramusic/features/library/presentation/download_quality_dialog.dart';
import 'package:noramusic/features/library/presentation/library_page.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';
import 'package:noramusic/routing/route_pages.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// 最近播放页：统一浮动毛玻璃顶栏、紧凑听歌统计条、胶囊分段切换、双等宽播放操作、页内搜索与吸顶多选栏。
class RecentPage extends ConsumerStatefulWidget {
  /// 创建最近播放页。
  const RecentPage({super.key});

  @override
  ConsumerState<RecentPage> createState() => _RecentPageState();
}

/// 最近播放页状态：维护「最近/最常听」切换、页内搜索、多选集合与跨天刷新定时器。
class _RecentPageState extends ConsumerState<RecentPage> {
  final _searchController = TextEditingController();
  final Set<String> _selected = {};

  bool _frequent = false;
  bool _selectMode = false;
  bool _searchOpen = false;
  bool _scrolled = false;
  String _query = '';
  Timer? _dayRefresh;

  @override
  void initState() {
    super.initState();
    _dayRefresh = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _dayRefresh?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _setFrequent(bool value) {
    if (_frequent == value) return;
    setState(() {
      _frequent = value;
      _selected.clear();
    });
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
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return source;
    return source.where((track) {
      final title = track.title.toLowerCase();
      final artists = track.artists
          .map((artist) => artist.name.toLowerCase())
          .join(' ');
      final sourceName = SourceChip.nameOf(track.sourceLabel).toLowerCase();
      return title.contains(q) ||
          artists.contains(q) ||
          sourceName.contains(q);
    }).toList();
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
    BuildContext? anchorContext,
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

  void _favoriteSelected(List<Track> tracks) {
    final chosen = tracks
        .where((track) => _selected.contains(track.key.toString()))
        .toList();
    if (chosen.isEmpty) return;
    final added = ref.read(playerProvider.notifier).addFavoriteTracks(chosen);
    _cancelSelect();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          added == 0 ? '所选歌曲已在「我的收藏」中' : '已收藏 $added 首歌曲',
        ),
      ),
    );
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
              Icons.history_rounded,
              size: tokens.heights.iconMd,
              color: !_frequent
                  ? tokens.colors.accent
                  : tokens.colors.textPrimary,
            ),
            title: '最近播放',
            selected: !_frequent,
            trailing: !_frequent
                ? Icon(
                    Icons.check_rounded,
                    size: 18,
                    color: tokens.colors.accent,
                  )
                : null,
            onTap: () {
              Navigator.of(menuContext).pop();
              _setFrequent(false);
            },
          ),
          NoraAnchoredMenuItem(
            leading: Icon(
              Icons.local_fire_department_rounded,
              size: tokens.heights.iconMd,
              color: _frequent
                  ? tokens.colors.accent
                  : tokens.colors.textPrimary,
            ),
            title: '最常播放',
            selected: _frequent,
            trailing: _frequent
                ? Icon(
                    Icons.check_rounded,
                    size: 18,
                    color: tokens.colors.accent,
                  )
                : null,
            onTap: () {
              Navigator.of(menuContext).pop();
              _setFrequent(true);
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

    final now = DateTime.now();
    final summary = ListeningSummary(ref.watch(listeningHistoryProvider), now);
    final allTracks = _frequent ? summary.frequent : player.recentTracks;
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
      toolbar = _RecentSelectToolbar(
        selectedCount: _selected.length,
        allSelected: allSelected,
        onToggleAll: () => _toggleAll(visibleTracks),
        onDone: _cancelSelect,
      );
    } else if (_searchOpen) {
      toolbar = _RecentSearchToolbar(
        controller: _searchController,
        hintText: _frequent ? '搜索最常播放歌曲、歌手…' : '搜索最近播放歌曲、歌手…',
        onChanged: (value) => setState(() => _query = value),
        onClear: () => setState(() {
          _query = '';
          _searchController.clear();
        }),
        onClose: _closeSearch,
      );
    } else {
      toolbar = _RecentNormalToolbar(
        title: _frequent ? '最常播放' : '最近播放',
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
                        _RecentBatchActionBar(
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
                          onFavorite: () => _favoriteSelected(visibleTracks),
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
                                  child: _RecentHeader(
                                    trackCount: allTracks.length,
                                    todayLabel: listeningDuration(
                                      summary.todayMilliseconds,
                                    ),
                                    weekLabel: listeningDuration(
                                      summary.weekMilliseconds,
                                    ),
                                    topArtist: summary.topArtist ?? '暂无',
                                    onPlayAll: () => _playAll(allTracks),
                                    onShufflePlay: () =>
                                        _playAll(allTracks, shuffle: true),
                                  ),
                                ),
                              ),
                            if (allTracks.isEmpty)
                              SliverPadding(
                                padding: insets.copyWith(top: space.xl),
                                sliver: SliverToBoxAdapter(
                                  child: InlineEmpty(
                                    icon: _frequent
                                        ? Icons.local_fire_department_outlined
                                        : Icons.history_rounded,
                                    title: _frequent
                                        ? '还没有常听记录'
                                        : '还没有播放历史',
                                    description: _frequent
                                        ? '多听几首喜欢的歌，常听榜单会自动更新。'
                                        : '播放过的歌曲会自动记录在这里。',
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
                                        title: '没有找到匹配的歌曲',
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
                                      key: ValueKey(
                                        'recent-${_frequent ? 'freq' : 'hist'}-$keyStr',
                                      ),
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
                                      duration: _frequent
                                          ? '${summary.playCounts[keyStr] ?? 0} 次'
                                          : null,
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
                // 顶部无硬边渐进式毛玻璃羽化（与收藏页、发现页保持一致）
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

class _RecentNormalToolbar extends StatelessWidget {
  const _RecentNormalToolbar({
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
                tooltip: '搜索播放记录',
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

class _RecentHeader extends StatelessWidget {
  const _RecentHeader({
    required this.trackCount,
    required this.todayLabel,
    required this.weekLabel,
    required this.topArtist,
    required this.onPlayAll,
    required this.onShufflePlay,
  });

  final int trackCount;
  final String todayLabel;
  final String weekLabel;
  final String topArtist;
  final VoidCallback onPlayAll;
  final VoidCallback onShufflePlay;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraThemeTokens.of(context);
    final home = NoraHomeTokens.of(context);
    final colors = tokens.colors;
    final space = tokens.space;
    final hasTracks = trackCount > 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _ListeningStatsBar(
          todayLabel: todayLabel,
          weekLabel: weekLabel,
          topArtist: topArtist,
        ),
        SizedBox(height: space.md),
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

class _ListeningStatsBar extends StatelessWidget {
  const _ListeningStatsBar({
    required this.todayLabel,
    required this.weekLabel,
    required this.topArtist,
  });

  final String todayLabel;
  final String weekLabel;
  final String topArtist;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraThemeTokens.of(context);
    final home = NoraHomeTokens.of(context);
    final colors = tokens.colors;
    final dark = tokens.brightness == Brightness.dark;
    final dividerColor = colors.hairline;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.fromBorderSide(home.cardBorder),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: dark ? 0.22 : 0.045),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: tokens.space.sm,
          vertical: tokens.space.md,
        ),
        child: IntrinsicHeight(
          child: Row(
            children: [
              _StatCell(value: todayLabel, label: '今日听歌'),
              VerticalDivider(
                width: 1,
                thickness: 1,
                indent: 8,
                endIndent: 8,
                color: dividerColor,
              ),
              _StatCell(value: weekLabel, label: '本周听歌'),
              VerticalDivider(
                width: 1,
                thickness: 1,
                indent: 8,
                endIndent: 8,
                color: dividerColor,
              ),
              _StatCell(value: topArtist, label: '最常听歌手'),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatCell extends StatelessWidget {
  const _StatCell({
    required this.value,
    required this.label,
  });

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraThemeTokens.of(context);
    final colors = tokens.colors;
    return Expanded(
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: tokens.space.xs),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                value,
                maxLines: 1,
                softWrap: false,
                style: tokens.typo.bodyStrong.copyWith(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: colors.textPrimary,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
            SizedBox(height: tokens.space.xs),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: tokens.typo.caption.copyWith(
                fontSize: 11,
                color: colors.textTertiary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RecentSelectToolbar extends StatelessWidget {
  const _RecentSelectToolbar({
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

class _RecentSearchToolbar extends StatelessWidget {
  const _RecentSearchToolbar({
    required this.controller,
    required this.hintText,
    required this.onChanged,
    required this.onClear,
    required this.onClose,
  });

  final TextEditingController controller;
  final String hintText;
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
                        hintText: hintText,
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

class _RecentBatchActionBar extends StatelessWidget {
  const _RecentBatchActionBar({
    required this.horizontalPadding,
    required this.hasSelection,
    required this.onDownload,
    required this.onAddToPlaylist,
    required this.onFavorite,
  });

  final EdgeInsets horizontalPadding;
  final bool hasSelection;
  final ValueChanged<BuildContext> onDownload;
  final ValueChanged<BuildContext> onAddToPlaylist;
  final VoidCallback onFavorite;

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
              icon: Icons.favorite_rounded,
              label: '收藏',
              enabled: hasSelection,
              border: home.cardBorder,
              onTap: onFavorite,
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
  });

  final IconData icon;
  final String label;
  final bool enabled;
  final BorderSide border;
  final VoidCallback onTap;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraThemeTokens.of(context);
    final colors = tokens.colors;
    final bg = primary ? colors.accent : colors.surface;
    final fg = primary ? colors.textOnAccent : colors.textPrimary;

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
