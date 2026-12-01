import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/core/platform/app_platform.dart';
import 'package:noramusic/designsystem/glass/nora_glass_app_bar.dart';
import 'package:noramusic/designsystem/nora_buttons.dart';
import 'package:noramusic/designsystem/nora_sheet.dart';
import 'package:noramusic/designsystem/playlist_playback_actions.dart';
import 'package:noramusic/designsystem/skeleton/nora_skeleton.dart';
import 'package:noramusic/designsystem/track_row.dart';
import 'package:noramusic/designsystem/track_selection.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/features/catalog/presentation/catalog_artwork.dart';
import 'package:noramusic/features/catalog/presentation/catalog_track_actions.dart';
import 'package:noramusic/features/library/application/local_music.dart';
import 'package:noramusic/features/library/application/offline_library.dart';
import 'package:noramusic/features/library/presentation/library_page.dart'
    show InlineEmpty, LibraryScaffold;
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

/// 下载和播放缓存的浏览、搜索与管理页面。
class OfflinePage extends ConsumerStatefulWidget {
  const OfflinePage({super.key});

  @override
  ConsumerState<OfflinePage> createState() => _OfflinePageState();
}

class _OfflinePageState extends ConsumerState<OfflinePage> {
  static const _title = '离线与本地';
  final _search = TextEditingController();
  final _searchFocus = FocusNode();
  final _scroll = ScrollController();
  final _selected = <SongKey>{};
  var _filter = _OfflineFilter.all;
  var _searching = false;
  var _selecting = false;
  var _removing = false;

  @override
  void dispose() {
    _search.dispose();
    _searchFocus.dispose();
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

  void _closeSearch() {
    _searchFocus.unfocus();
    _search.clear();
    _resultsChanged(() => _searching = false);
  }

  void _cancelSelection() => setState(() {
    _selecting = false;
    _selected.clear();
  });

  void _back() {
    if (_searching) {
      _closeSearch();
    } else if (_selecting) {
      _cancelSelection();
    } else {
      routeBack(context, '/library');
    }
  }

  void _toggleAll(List<OfflineTrack> entries, bool allSelected) {
    setState(() {
      _selected.clear();
      if (!allSelected) {
        _selected.addAll(entries.map((entry) => entry.track.key));
      }
    });
  }

  Future<void> _play(
    List<OfflineTrack> entries, {
    bool shuffle = false,
    Track? start,
  }) {
    final queue = [for (final entry in entries) entry.track];
    if (shuffle) queue.shuffle();
    return ref
        .read(playerProvider.notifier)
        .playCatalogQueue(queue, startTrack: start, offlineOnly: true);
  }

  Future<void> _showTrackActions(OfflineTrack entry) async {
    final track = entry.track;
    final danger = NoraTokens.of(context).colors.danger;
    final remove = await showNoraSheet<bool>(
      context,
      title: track.title,
      child: Builder(
        builder: (sheetContext) => Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.playlist_add_rounded),
              title: const Text('加入歌单'),
              onTap: () => unawaited(
                CatalogTrackActions.choosePlaylist(sheetContext, ref, track),
              ),
            ),
            ListTile(
              leading: Icon(Icons.delete_outline_rounded, color: danger),
              title: Text(
                entry.hasLocalFile ? '删除离线文件' : '删除播放缓存',
                style: TextStyle(color: danger),
              ),
              onTap: () => Navigator.pop(sheetContext, true),
            ),
          ],
        ),
      ),
    );
    if (mounted && remove == true) await _confirmRemoval([entry]);
  }

  Future<void> _confirmRemoval(List<OfflineTrack> entries) async {
    if (entries.isEmpty || _removing) return;
    final tokens = NoraTokens.of(context);
    final single = entries.length == 1 ? entries.single : null;
    final description = single == null
        ? '将移除 ${entries.length} 首歌曲的所选离线副本。'
        : '将删除「${single.track.title}」的${single.hasLocalFile ? '本地文件' : '播放缓存'}。';
    final confirmed = await showNoraDialog<bool>(
      context: context,
      builder: (dialogContext) => NoraGlassDialog(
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
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(feedback)));
  }

  Widget _buildToolbar(NoraTokens tokens, int? count, Duration duration) {
    final colors = tokens.colors;
    return NavigationToolbar(
      middleSpacing: tokens.space.sm,
      leading: Center(
        widthFactor: 1,
        child: NoraGlassIconButton(
          tooltip: '返回',
          icon: Icons.arrow_back_ios_new_rounded,
          minTapSize: tokens.heights.touchTarget,
          tint: colors.surface,
          onTap: _back,
        ),
      ),
      middle: AnimatedSwitcher(
        duration: duration,
        switchInCurve: MotionCurves.contentFade,
        reverseDuration: Duration.zero,
        layoutBuilder: (current, _) => current ?? const SizedBox.shrink(),
        child: _searching
            ? Semantics(
                label: '搜索离线歌曲',
                child: TextField(
                  controller: _search,
                  focusNode: _searchFocus,
                  autofocus: true,
                  textInputAction: TextInputAction.search,
                  style: tokens.typo.body.copyWith(color: colors.textPrimary),
                  onChanged: (_) => _resultsChanged(),
                  decoration: InputDecoration(
                    hintText: '歌名或歌手',
                    isDense: true,
                    filled: true,
                    fillColor: colors.surface,
                    contentPadding: EdgeInsetsDirectional.fromSTEB(
                      0,
                      tokens.space.sm,
                      tokens.space.md,
                      tokens.space.sm,
                    ),
                    prefixIcon: Icon(
                      Icons.search_rounded,
                      size: tokens.heights.iconMd,
                    ),
                    prefixIconConstraints: BoxConstraints(
                      minWidth: tokens.heights.appBarCompact,
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: tokens.shape.rPill,
                      borderSide: BorderSide(color: colors.hairline),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: tokens.shape.rPill,
                      borderSide: BorderSide(color: colors.accent),
                    ),
                  ),
                ),
              )
            : Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: NoraGlassTitle(_title, style: tokens.typo.title),
                  ),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      spacing: tokens.space.xs,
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
                        Text(
                          count == null ? '离线播放不耗流量' : '离线播放不耗流量 · $count首',
                          style: tokens.typo.caption.copyWith(
                            color: colors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
      ),
      trailing: _searching
          ? SizedBox.square(
              dimension: tokens.heights.touchTarget,
              child: TextButton(
                onPressed: _closeSearch,
                style: TextButton.styleFrom(
                  padding: EdgeInsets.zero,
                  foregroundColor: colors.textPrimary,
                ),
                child: const FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text('取消'),
                ),
              ),
            )
          : Center(
              widthFactor: 1,
              child: NoraGlassIconButton(
                tooltip: '搜索离线歌曲',
                icon: Icons.search_rounded,
                minTapSize: tokens.heights.touchTarget,
                tint: colors.surface,
                onTap: () => setState(() => _searching = true),
              ),
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = NoraTokens.of(context);
    final offline = ref.watch(offlineInventoryProvider);
    final tracks = offline.value ?? const <OfflineTrack>[];
    final query = _search.text.trim().toLowerCase();
    final filtered = tracks.where((entry) {
      if (!_filter.includes(entry)) return false;
      final track = entry.track;
      return query.isEmpty ||
          track.title.toLowerCase().contains(query) ||
          track.artists.any(
            (artist) => artist.name.toLowerCase().contains(query),
          );
    }).toList();
    final chosen = filtered
        .where((entry) => _selected.contains(entry.track.key))
        .toList();
    final allSelected = filtered.isNotEmpty && chosen.length == filtered.length;
    final playingKey = ref.watch(
      playerProvider.select((state) => state.catalogTrack?.key),
    );
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : tokens.motion.fast;
    final gutters = tokens.space.pageInsets;

    return LibraryScaffold(
      title: _title,
      toolbar: _buildToolbar(
        tokens,
        offline.hasValue ? tracks.length : null,
        duration,
      ),
      toolbarHeight: NoraGlassToolbar.heightOf(context, hasSubtitle: true),
      toolbarInsets: gutters,
      bodyBuilder: (topPadding) => CustomScrollView(
        controller: _scroll,
        slivers: [
          SliverPadding(
            padding: gutters.copyWith(
              top: topPadding,
              bottom: MediaQuery.paddingOf(context).bottom + tokens.space.sm,
            ),
            sliver: SliverMainAxisGroup(
              slivers: [
                SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: tokens.space.md,
                    children: [
                      _OfflineFilterBar(
                        filter: _filter,
                        onChanged: (filter) {
                          if (filter == _filter) return;
                          _resultsChanged(() => _filter = filter);
                        },
                      ),
                      AnimatedSwitcher(
                        duration: duration,
                        reverseDuration: Duration.zero,
                        child: _selecting
                            ? TrackSelectionBar(
                                selectedCount: chosen.length,
                                allSelected: allSelected,
                                onToggleAll: () =>
                                    _toggleAll(filtered, allSelected),
                                onDelete: () =>
                                    unawaited(_confirmRemoval(chosen)),
                                onCancel: _cancelSelection,
                                usePlaylistGrid: true,
                                margin: EdgeInsets.zero,
                              )
                            : PlaylistPlaybackActions(
                                onPlayAll: filtered.isEmpty
                                    ? null
                                    : () => unawaited(_play(filtered)),
                                onShuffle: filtered.isEmpty
                                    ? null
                                    : () => unawaited(
                                        _play(filtered, shuffle: true),
                                      ),
                                onManage: filtered.isEmpty
                                    ? null
                                    : () => setState(() => _selecting = true),
                              ),
                      ),
                      if (_removing) const LinearProgressIndicator(),
                      SizedBox(height: tokens.space.xxs),
                    ],
                  ),
                ),
                NoraSkeletonTransition.sliver(
                  loading: offline.isLoading && !offline.hasValue,
                  skeleton: const SliverToBoxAdapter(
                    child: TrackListSkeleton(
                      ranked: true,
                      layout: TrackSkeletonLayout.libraryPlaylist,
                    ),
                  ),
                  child: offline.hasError && tracks.isEmpty
                      ? SliverToBoxAdapter(
                          child: Center(
                            child: TextButton(
                              onPressed: () =>
                                  ref.invalidate(offlineInventoryProvider),
                              child: const Text('离线歌曲读取失败，点击重试'),
                            ),
                          ),
                        )
                      : filtered.isEmpty
                      ? SliverToBoxAdapter(
                          child: InlineEmpty(
                            icon: Icons.library_music_outlined,
                            title: query.isNotEmpty
                                ? '没有匹配的歌曲'
                                : switch (_filter) {
                                    _OfflineFilter.all => '暂无离线歌曲',
                                    _OfflineFilter.downloaded => '暂无已下载歌曲',
                                    _OfflineFilter.cached => '暂无播放缓存',
                                  },
                            description: query.isNotEmpty
                                ? '试试其他关键词。'
                                : switch (_filter) {
                                    _OfflineFilter.all => '下载或已完整缓存的歌曲会出现在这里。',
                                    _OfflineFilter.downloaded => '可从歌曲的更多菜单下载。',
                                    _OfflineFilter.cached =>
                                      '开启自动缓存后，缓存完整的歌曲可供离线收听。',
                                  },
                          ),
                        )
                      : SliverList.builder(
                          itemCount: filtered.length,
                          itemBuilder: (context, index) {
                            final entry = filtered[index];
                            final key = entry.track.key;
                            return _OfflineTrackRow(
                              key: ValueKey('offline-$key'),
                              entry: entry,
                              rank: index + 1,
                              isPlaying: playingKey == key,
                              selecting: _selecting,
                              selected: _selected.contains(key),
                              onTap: () => unawaited(
                                _play(filtered, start: entry.track),
                              ),
                              onMore: () => unawaited(_showTrackActions(entry)),
                              onSelect: () => setState(() {
                                if (!_selected.remove(key)) _selected.add(key);
                              }),
                              onLongPress: () => setState(() {
                                _selecting = true;
                                _selected.add(key);
                              }),
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _OfflineFilterBar extends StatelessWidget {
  const _OfflineFilterBar({required this.filter, required this.onChanged});

  final _OfflineFilter filter;
  final ValueChanged<_OfflineFilter> onChanged;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraTokens.of(context);
    final colors = tokens.colors;
    final isDark = tokens.brightness == Brightness.dark;
    final accent = isDark ? colors.accent : colors.accentPress;
    const height = 40.0;
    const selectedShadow = NoraPlaylistDetailTokens.librarySelectionShadow;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: isDark ? colors.surfaceVariant : colors.surfaceSunken,
        borderRadius: tokens.shape.rPill,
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
                              : FontWeight.w400,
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
                        child: Text(item.label),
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

class _OfflineTrackRow extends ConsumerWidget {
  const _OfflineTrackRow({
    super.key,
    required this.entry,
    required this.rank,
    required this.isPlaying,
    required this.selecting,
    required this.selected,
    required this.onTap,
    required this.onMore,
    required this.onSelect,
    required this.onLongPress,
  });

  final OfflineTrack entry;
  final int rank;
  final bool isPlaying;
  final bool selecting;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback onMore;
  final VoidCallback onSelect;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final track = entry.track;
    final file = entry.file;
    final tags = file == null
        ? null
        : ref.watch(localAudioTagsProvider(file)).value ?? file.tags;
    final coverTrack = isIOS ? file?.sourceTrack ?? track : track;
    final cover =
        localCover(tags?.artwork) ??
        (coverTrack.key.sourceCode == SourceCode.local &&
                (!isIOS || coverTrack.coverUrl == null)
            ? null
            : catalogTrackCover(ref, coverTrack));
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
      onMore: onMore,
      onSelectToggle: onSelect,
      onLongPress: onLongPress,
    );
  }
}
