import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/designsystem/cover_image.dart';
import 'package:noramusic/designsystem/nora_buttons.dart';
import 'package:noramusic/designsystem/nora_components.dart';
import 'package:noramusic/designsystem/nora_sheet.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';
import 'package:noramusic/designsystem/source_chip.dart';
import 'package:noramusic/designsystem/track_row.dart';
import 'package:noramusic/designsystem/view_states.dart';
import 'package:noramusic/designsystem/animations/animated_list_item.dart';
import 'package:noramusic/designsystem/glass/glass_card.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/features/catalog/application/catalog_feed.dart';
import 'package:noramusic/features/catalog/application/catalog_search.dart';
import 'package:noramusic/features/catalog/presentation/catalog_track_actions.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';
import 'package:noramusic/features/library/presentation/library_page.dart';
import 'package:noramusic/features/catalog/presentation/catalog_artwork.dart';
import 'package:noramusic/routing/route_ids.dart';

export 'package:noramusic/features/catalog/presentation/catalog_artwork.dart';

const catalogSources = catalogSearchSources;

class CatalogFeedBody extends ConsumerWidget {
  const CatalogFeedBody({
    super.key,
    required this.query,
    this.playlistLimit,
    this.showPagination = true,
    this.chartLayout = false,
    this.selectMode = false,
    this.selectedKeys = const {},
    this.onTrackLongPress,
    this.onTrackSelectToggle,
    this.selectionBar,
  });
  final CatalogFeedQuery query;
  final int? playlistLimit;
  final bool showPagination;
  final bool chartLayout;

  /// 多选模式（默认关闭，仅歌单详情页启用，不影响发现首页/搜索/榜单）。
  final bool selectMode;
  final Set<String> selectedKeys;
  final void Function(Track track)? onTrackLongPress;
  final void Function(Track track)? onTrackSelectToggle;

  /// 多选操作栏，显示在歌单信息下方
  final Widget? selectionBar;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(catalogFeedProvider(query));
    final controller = ref.read(catalogFeedProvider(query).notifier);
    final playlists = playlistLimit == null
        ? state.playlists
        : state.playlists.take(playlistLimit!).toList();
    if (!state.hasContent) {
      if (state.loading) return const LoadingState();
      final error = state.error;
      if (error != null) {
        return ErrorState(
          title: error.code == 'CatalogUnsupported' ? '暂未接入' : '加载失败',
          description: error.message,
          actionLabel: error.retryable ? '重试' : null,
          onAction: error.retryable ? controller.retry : null,
        );
      }
      return Column(
        children: [
          const EmptyState(title: '暂无结果', description: '当前平台未返回匹配内容'),
          if (showPagination && state.pageInfo?.hasMore == true)
            NoraSecondaryButton(
              label: '加载更多',
              fullWidth: true,
              onPressed: controller.loadMore,
            ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (state.playlist case final playlist?)
          _PlaylistHero(
            playlist: playlist,
            source: query.source,
            tracks: state.tracks,
            total: state.pageInfo?.total,
          ),
        ?selectionBar,
        if (state.stale)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Text('当前显示缓存内容，刷新未成功'),
          ),
        for (final warning in state.warnings)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(warning.message),
          ),
        if (chartLayout)
          for (var i = 0; i < playlists.length; i++) _ChartCard(playlists[i])
        else if (playlists.isNotEmpty)
          LayoutBuilder(
            builder: (context, constraints) {
              final count = constraints.maxWidth >= 700 ? 4 : 2;
              final width = (constraints.maxWidth - 12 * (count - 1)) / count;
              return GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: count,
                  mainAxisSpacing: 16,
                  crossAxisSpacing: 12,
                  mainAxisExtent: playlistTileMainAxisExtent(context, width),
                ),
                itemCount: playlists.length,
                itemBuilder: (context, index) => AnimatedGridItem(
                  index: index,
                  staggerDelay: const Duration(milliseconds: 40),
                  child: _PlaylistTile(playlists[index]),
                ),
              );
            },
          ),
        for (final artist in state.artists)
          ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 4),
            leading: const CircleAvatar(child: Icon(Icons.person_outline)),
            title: Text(artist.name),
            subtitle: Text(
              '${catalogSearchSources.where((source) => source.$1 == artist.sourceCode?.value).map((source) => source.$2).firstOrNull ?? artist.sourceCode?.value ?? query.source} · 歌手',
            ),
            trailing: const Text('查看歌曲'),
            onTap: () => context.push(
              RouteIds.search(
                artist.name,
                sourceCode: artist.sourceCode?.value ?? query.source,
              ),
            ),
          ),
        for (var i = 0; i < state.tracks.length; i++)
          CatalogTrackRow(
            track: state.tracks[i],
            rank: i + 1,
            selectMode: selectMode,
            selected: selectedKeys.contains(state.tracks[i].key.toString()),
            onLongPress: onTrackLongPress == null
                ? null
                : () => onTrackLongPress!(state.tracks[i]),
            onSelectToggle: onTrackSelectToggle == null
                ? null
                : () => onTrackSelectToggle!(state.tracks[i]),
          ),
        if (state.error case final error?)
          ErrorState(
            title: '加载失败',
            description: error.message,
            actionLabel: error.retryable ? '重试' : null,
            onAction: error.retryable ? controller.retry : null,
          ),
        if (state.loading)
          const LoadingState(height: 90)
        else if (showPagination &&
            state.pageInfo?.hasMore == true &&
            state.error == null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: NoraSecondaryButton(
              label: '加载更多',
              fullWidth: true,
              onPressed: controller.loadMore,
            ),
          ),
      ],
    );
  }
}

class CatalogChartsSliver extends ConsumerWidget {
  const CatalogChartsSliver({
    super.key,
    required this.query,
    this.limit,
    this.showPagination = false,
  });
  final CatalogFeedQuery query;
  final int? limit;
  final bool showPagination;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(catalogFeedProvider(query));
    final controller = ref.read(catalogFeedProvider(query).notifier);
    if (!state.hasContent) {
      return SliverToBoxAdapter(child: CatalogFeedBody(query: query));
    }
    final charts = limit == null
        ? state.playlists
        : state.playlists.take(limit!).toList();
    return SliverList.builder(
      itemCount: charts.length + 1,
      itemBuilder: (context, index) {
        if (index < charts.length) {
          return _ChartCard(charts[index]);
        }
        return Column(
          children: [
            if (state.stale) const Text('当前显示缓存榜单'),
            for (final warning in state.warnings) Text(warning.message),
            if (state.error case final error?)
              ErrorState(
                title: '加载失败',
                description: error.message,
                actionLabel: error.retryable ? '重试' : null,
                onAction: error.retryable ? controller.retry : null,
              ),
            if (state.loading)
              const LoadingState(height: 90)
            else if (showPagination &&
                state.pageInfo?.hasMore == true &&
                state.error == null)
              NoraSecondaryButton(
                label: '加载更多',
                fullWidth: true,
                onPressed: controller.loadMore,
              ),
          ],
        );
      },
    );
  }
}

/// 榜单卡片：左侧渐变封面 + 榜单名/描述/播放，右侧前三首歌曲。
/// 合并了原先分离的「榜单标题卡」与「榜单歌曲预览卡」。
class _ChartCard extends ConsumerWidget {
  const _ChartCard(this.chart);
  final Playlist chart;

  static const _posterSize = 112.0;
  static const _previewRowHeight = 38.0;

  static const _rankColors = [
    Color(0xFFF97316),
    Color(0xFFFB923C),
    Color(0xFFFDBA74),
  ];

  void _open(BuildContext context) => context.push(
    RouteIds.playlist(
      '${chart.sourceCode!.value}:${Uri.encodeComponent(chart.id)}',
    ),
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final provider = chartPreviewProvider(
      SongKey(sourceCode: chart.sourceCode!, remoteSongId: chart.id),
    );
    final result = ref.watch(provider);
    final items = result.value?.items ?? const <Track>[];
    // 刷新失败但有缓存时，在行下方给一条重试，避免挤占固定的 112px 内容区。
    final staleRetry =
        result.hasError && items.isNotEmpty && result.value?.stale == true;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: GlassCard(
        intensity: GlassIntensity.light,
        padding: EdgeInsets.zero,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: () => _open(context),
            borderRadius: BorderRadius.circular(tokens.shape.md),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: _posterSize,
                        height: _posterSize,
                        child: _ChartPoster(chart: chart),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: SizedBox(
                          height: _previewRowHeight * 3,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (result.isLoading && items.isEmpty)
                                const Expanded(
                                  child: LoadingState(
                                    height: 96,
                                    label: '加载榜单歌曲',
                                  ),
                                )
                              else if (items.isEmpty)
                                Expanded(
                                  child: Center(
                                    child: Text(
                                      result.hasError ? '榜单加载失败' : '此榜单暂无歌曲',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: tokens.colors.textSecondary,
                                      ),
                                    ),
                                  ),
                                )
                              else
                                for (var i = 0; i < items.length && i < 3; i++)
                                  Expanded(
                                    child: _ChartTrackRow(
                                      track: items[i],
                                      rank: i + 1,
                                      rankColor: _rankColors[i],
                                    ),
                                  ),
                            ],
                          ),
                        ),
                      ),
                      Icon(
                        Icons.chevron_right,
                        size: 18,
                        color: tokens.colors.textSecondary,
                      ),
                    ],
                  ),
                  if (staleRetry)
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton.icon(
                        onPressed: () => ref.invalidate(provider),
                        icon: const Icon(Icons.refresh, size: 15),
                        label: const Text('刷新失败，重试'),
                        style: TextButton.styleFrom(
                          foregroundColor: tokens.colors.textSecondary,
                          textStyle: const TextStyle(fontSize: 12),
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 榜单封面：图片 / 渐变兜底 + 底部标题与描述 + 小播放按钮。
class _ChartPoster extends ConsumerWidget {
  const _ChartPoster({required this.chart});
  final Playlist chart;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final coverUrl = chart.coverUrl;
    final gradient = LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [tokens.colors.accent, tokens.colors.accent],
    );
    return AspectRatio(
      aspectRatio: 1,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (coverUrl == null)
              DecoratedBox(decoration: BoxDecoration(gradient: gradient))
            else
              Image(
                image: catalogCover(ref, coverUrl, chart.sourceCode),
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) =>
                    DecoratedBox(decoration: BoxDecoration(gradient: gradient)),
              ),
            // 底部压暗，保证标题可读
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Colors.transparent, Color(0xCC000000)],
                  stops: [0.45, 1.0],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Text(
                    chart.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                      height: 1.25,
                    ),
                  ),
                  if (chart.description?.isNotEmpty == true) ...[
                    const SizedBox(height: 2),
                    Text(
                      chart.description!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 10,
                        color: Colors.white.withValues(alpha: 0.8),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            // 右上角小播放按钮
            Positioned(
              right: 6,
              top: 6,
              child: Container(
                width: 26,
                height: 26,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.22),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.5),
                  ),
                ),
                alignment: Alignment.center,
                child: const Icon(
                  Icons.play_arrow,
                  size: 15,
                  color: Colors.white,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 榜单卡片右侧的单首歌曲行：大号橙色排名 + 灰色音符缩略图 + 歌名/歌手 + ⋮。
class _ChartTrackRow extends ConsumerWidget {
  const _ChartTrackRow({
    required this.track,
    required this.rank,
    required this.rankColor,
  });

  final Track track;
  final int rank;
  final Color rankColor;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final cover = catalogTrackCover(ref, track);
    ref.watch(libraryProvider);
    final isDownloaded = ref.read(libraryProvider.notifier).isDownloaded(track);
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: () => ref.read(playerProvider.notifier).playCatalogTrack(track),
        borderRadius: BorderRadius.circular(6),
        child: Row(
          children: [
            SizedBox(
              width: 20,
              child: Text(
                '$rank',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  fontStyle: FontStyle.italic,
                  color: rankColor,
                ),
              ),
            ),
            const SizedBox(width: 8),
            // 灰色音符缩略图（有封面时显示封面）
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: SizedBox(
                width: 34,
                height: 34,
                child: cover == null
                    ? ColoredBox(
                        color: tokens.colors.surfaceVariant,
                        child: Icon(
                          Icons.music_note,
                          size: 17,
                          color: tokens.colors.textSecondary,
                        ),
                      )
                    : Image(
                        image: cover,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => ColoredBox(
                          color: tokens.colors.surfaceVariant,
                          child: Icon(
                            Icons.music_note,
                            size: 17,
                            color: tokens.colors.textSecondary,
                          ),
                        ),
                      ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    track.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      height: 1.0,
                      color: tokens.colors.textPrimary,
                    ),
                  ),
                  Text(
                    track.artists.map((artist) => artist.name).join(', '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      height: 1.0,
                      color: tokens.colors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            if (isDownloaded) ...[
              const SizedBox(width: 4),
              const DownloadedMark(size: 22),
            ],
            // 溢出菜单
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => showCatalogTrackActions(context, track),
              child: Padding(
                padding: const EdgeInsets.all(6),
                child: Icon(
                  Icons.more_vert,
                  size: 16,
                  color: tokens.colors.textSecondary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PlaylistHero extends ConsumerWidget {
  const _PlaylistHero({
    required this.playlist,
    required this.source,
    required this.tracks,
    required this.total,
  });

  final Playlist playlist;
  final String source;
  final List<Track> tracks;
  final int? total;

  String get _collectionId =>
      'catalog-playlist:${playlist.sourceCode?.value ?? source}:${playlist.id}';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final sourceName = SourceChip.nameOf(source);
    ref.watch(libraryProvider);
    final library = ref.read(libraryProvider.notifier);
    final busy = library.collecting(_collectionId);
    final saving = library.savingCollection(_collectionId);
    final faved = library.byId(_collectionId) != null && !saving;
    return Stack(
      clipBehavior: Clip.hardEdge,
      children: [
        Positioned.fill(
          child: ShaderMask(
            blendMode: BlendMode.dstIn,
            shaderCallback: (rect) => const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Colors.transparent,
                Colors.white,
                Colors.white,
                Colors.transparent,
              ],
              stops: [0, 0.12, 0.7, 1],
            ).createShader(rect),
            child: ShaderMask(
              blendMode: BlendMode.dstIn,
              shaderCallback: (rect) => const LinearGradient(
                colors: [
                  Colors.transparent,
                  Colors.white,
                  Colors.white,
                  Colors.transparent,
                ],
                stops: [0, 0.14, 0.86, 1],
              ).createShader(rect),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Positioned(
                    left: -40,
                    right: -40,
                    top: -40,
                    bottom: -40,
                    child: Opacity(
                      opacity: isDark ? 0.55 : 0.22,
                      child: ImageFiltered(
                        imageFilter: ImageFilter.blur(sigmaX: 46, sigmaY: 46),
                        child: _heroBg(ref),
                      ),
                    ),
                  ),
                  // 与页面底色同色罩子,压暗模糊背景保证标题行可读
                  Container(
                    color: tokens.colors.surface.withValues(
                      alpha: isDark ? 0.45 : 0.08,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(tokens.shape.md),
                    boxShadow: tokens.elevation.raised,
                  ),
                  child: CoverImage(
                    semanticLabel: '${playlist.title} 封面',
                    size: 132,
                    image: playlist.coverUrl == null
                        ? null
                        : catalogCover(
                            ref,
                            playlist.coverUrl!,
                            playlist.sourceCode,
                          ),
                    gradientColors: playlist.coverUrl == null
                        ? const [Color(0xFF334155), Color(0xFF38BDF8)]
                        : null,
                    title: playlist.coverUrl == null ? playlist.title : null,
                    borderRadius: BorderRadius.circular(tokens.shape.md),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        playlist.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w800,
                          height: 1.35,
                          color: tokens.colors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 7),
                      Row(
                        children: [
                          Container(
                            width: 20,
                            height: 20,
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [
                                  tokens.colors.accent,
                                  tokens.colors.accent,
                                ],
                              ),
                              shape: BoxShape.circle,
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              sourceName.characters.first,
                              style: const TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
                            ),
                          ),
                          const SizedBox(width: 7),
                          Expanded(
                            child: Text(
                              '$sourceName音乐 · 官方精选',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                color: tokens.colors.textSecondary,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 7),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            total == null
                                ? '已加载 ${tracks.length} 首'
                                : '已加载 ${tracks.length} 首，共 $total 首',
                            style: TextStyle(
                              fontSize: 11,
                              color: tokens.colors.textSecondary,
                            ),
                          ),
                          _HeroTag(sourceName),
                          if (faved)
                            const NoraBadge('已收录', kind: NoraBadgeKind.ok),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: Container(
                    height: 48,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [tokens.colors.accent, tokens.colors.accent],
                      ),
                      borderRadius: BorderRadius.circular(14),
                      boxShadow: [
                        BoxShadow(
                          color: tokens.colors.accent.withValues(alpha: 0.35),
                          blurRadius: 18,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: Material(
                      color: Colors.transparent,
                      child: InkWell(
                        onTap: tracks.isEmpty
                            ? null
                            : () => _playAll(context, ref),
                        borderRadius: BorderRadius.circular(14),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(
                              Icons.play_arrow,
                              size: 16,
                              color: Colors.white,
                            ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                '播放全部 (${tracks.length})',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                _HeroActionButton(
                  icon: busy
                      ? Icons.close
                      : faved
                      ? Icons.favorite
                      : Icons.favorite_border,
                  color: faved
                      ? tokens.colors.favorite
                      : tokens.colors.textPrimary,
                  tooltip: saving
                      ? '正在保存'
                      : busy
                      ? '取消收藏任务'
                      : faved
                      ? '取消收藏'
                      : '收藏',
                  onTap: () {
                    if (saving) return;
                    if (busy) {
                      library.cancelCollection(_collectionId);
                    } else if (faved) {
                      library.removePlaylist(_collectionId);
                    } else {
                      library.collectPlaylist(
                        playlist,
                        playlist.sourceCode?.value ?? source,
                      );
                    }
                  },
                ),
              ],
            ),
            const SizedBox(height: 16),
            if (busy)
              Text(
                saving
                    ? '正在保存歌单…'
                    : '正在收藏，已读取 ${library.collectionProgress(_collectionId)} 首',
              ),
            if (library.collectionError(_collectionId) case final String error)
              Row(
                children: [
                  Expanded(
                    child: Text(
                      error,
                      style: TextStyle(color: tokens.colors.danger),
                    ),
                  ),
                  TextButton(
                    onPressed: () => library.collectPlaylist(
                      playlist,
                      playlist.sourceCode?.value ?? source,
                    ),
                    child: const Text('重试'),
                  ),
                ],
              ),
          ],
        ),
      ],
    );
  }

  Future<void> _playAll(BuildContext context, WidgetRef ref) async {
    final queueCount = ref.read(playerProvider).queue.length;
    if (queueCount > 0) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('替换播放队列'),
          content: Text(
            '当前队列中的 $queueCount 首歌将被替换为「${playlist.title}」的'
            ' ${tracks.length} 首，并从第一首开始播放。',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('替换并播放'),
            ),
          ],
        ),
      );
      if (confirmed != true || !context.mounted) return;
    }
    await ref.read(playerProvider.notifier).playCatalogQueue(tracks);
  }

  Widget _heroBg(WidgetRef ref) {
    final coverUrl = playlist.coverUrl;
    if (coverUrl != null) {
      return Image(
        image: catalogCover(ref, coverUrl, playlist.sourceCode),
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => _gradBg(),
      );
    }
    return _gradBg();
  }

  Widget _gradBg() {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF334155), Color(0xFF38BDF8)],
        ),
      ),
    );
  }
}

class _HeroTag extends StatelessWidget {
  const _HeroTag(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        color: tokens.colors.surfaceVariant,
        borderRadius: BorderRadius.circular(tokens.shape.sm),
      ),
      child: Text(
        text,
        style: TextStyle(fontSize: 10, color: tokens.colors.textSecondary),
      ),
    );
  }
}

class _HeroActionButton extends StatelessWidget {
  const _HeroActionButton({
    required this.icon,
    required this.onTap,
    this.tooltip,
    this.color,
  });

  final IconData icon;
  final VoidCallback onTap;
  final String? tooltip;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final button = GestureDetector(
      onTap: onTap,
      child: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: isDark
              ? tokens.colors.surface.withValues(alpha: 0.8)
              : tokens.colors.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isDark
                ? tokens.colors.hairline.withValues(alpha: 0.3)
                : tokens.colors.hairline,
            width: isDark ? 1.5 : 1,
          ),
        ),
        alignment: Alignment.center,
        child: Icon(icon, size: 19, color: color ?? tokens.colors.textPrimary),
      ),
    );
    final tip = tooltip;
    return tip == null ? button : Tooltip(message: tip, child: button);
  }
}

/// Returns enough height for a square-ish cover and a two-line playlist title.
///
/// The grid uses a fixed extent so adjacent cards align. The old estimate
/// reserved 40 logical pixels for the title row, while the Nora body style is
/// 15px at 1.4 line height (42px for two lines), which produced a small
/// overflow on narrow devices.
double playlistTileMainAxisExtent(BuildContext context, double width) {
  final style =
      Theme.of(context).textTheme.bodyMedium ??
      const TextStyle(fontSize: 14, height: 1.2);
  final fontSize = style.fontSize ?? 14;
  final lineHeight = fontSize * (style.height ?? 1.2);
  final titleHeight = MediaQuery.textScalerOf(context).scale(lineHeight * 2);
  final menuHeight = 30.0;
  final metadataHeight = math.max(titleHeight, menuHeight).ceilToDouble();
  return width * 2 / 3 + 18 + metadataHeight + 1;
}

class _PlaylistTile extends ConsumerStatefulWidget {
  const _PlaylistTile(this.playlist);
  final Playlist playlist;

  @override
  ConsumerState<_PlaylistTile> createState() => _PlaylistTileState();
}

class _PlaylistTileState extends ConsumerState<_PlaylistTile>
    with SingleTickerProviderStateMixin {
  late AnimationController _scaleController;
  late Animation<double> _scaleAnimation;

  @override
  void initState() {
    super.initState();
    _scaleController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 150),
    );
    _scaleAnimation = Tween<double>(
      begin: 1.0,
      end: 0.97,
    ).animate(CurvedAnimation(parent: _scaleController, curve: Curves.easeOut));
  }

  @override
  void dispose() {
    _scaleController.dispose();
    super.dispose();
  }

  /// 歌单卡片溢出菜单：播放全部 / 收藏。
  Future<void> _showActions() async {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final source = widget.playlist.sourceCode!.value;
    final collectionId = 'catalog-playlist:$source:${widget.playlist.id}';
    await showNoraSheet(
      context,
      title: widget.playlist.title,
      child: Consumer(
        builder: (context, ref, child) {
          ref.watch(libraryProvider);
          final library = ref.read(libraryProvider.notifier);
          final saving = library.savingCollection(collectionId);
          final faved = library.byId(collectionId) != null && !saving;
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ListTile(
                leading: Icon(Icons.play_arrow, color: tokens.colors.accent),
                title: Text(
                  '播放全部',
                  style: TextStyle(color: tokens.colors.textPrimary),
                ),
                onTap: () async {
                  Navigator.pop(context);
                  final preview = await ref.read(
                    chartPreviewProvider(
                      SongKey(
                        sourceCode: widget.playlist.sourceCode!,
                        remoteSongId: widget.playlist.id,
                      ),
                    ).future,
                  );
                  if (preview.items.isEmpty || !mounted) return;
                  ref
                      .read(playerProvider.notifier)
                      .playCatalogTrack(preview.items.first);
                },
              ),
              ListTile(
                leading: Icon(
                  faved ? Icons.bookmark : Icons.bookmark_border,
                  color: faved
                      ? tokens.colors.accent
                      : tokens.colors.textPrimary,
                ),
                title: Text(
                  saving ? '正在收藏…' : (faved ? '取消收藏' : '收藏歌单'),
                  style: TextStyle(color: tokens.colors.textPrimary),
                ),
                onTap: saving
                    ? null
                    : () {
                        Navigator.pop(context);
                        if (faved) {
                          library.removePlaylist(collectionId);
                        } else {
                          library.collectPlaylist(widget.playlist, source);
                        }
                      },
              ),
              SizedBox(height: tokens.space.sm),
            ],
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final source = widget.playlist.sourceCode!.value;
    return ScaleTransition(
      scale: _scaleAnimation,
      child: Container(
        decoration: BoxDecoration(
          color: tokens.colors.surface,
          borderRadius: BorderRadius.circular(tokens.shape.md),
          boxShadow: tokens.elevation.raised,
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(tokens.shape.md),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTapDown: (_) => _scaleController.forward(),
              onTapUp: (_) => _scaleController.reverse(),
              onTapCancel: () => _scaleController.reverse(),
              onTap: () => context.push(
                RouteIds.playlist(
                  '$source:${Uri.encodeComponent(widget.playlist.id)}',
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Stack(
                    children: [
                      AspectRatio(
                        aspectRatio: 3 / 2,
                        child: _TileCover(playlist: widget.playlist),
                      ),
                      // 增强渐变叠加效果
                      Positioned.fill(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                Colors.transparent,
                                Colors.black.withValues(alpha: 0.15),
                                Colors.black.withValues(alpha: 0.35),
                              ],
                              stops: const [0.0, 0.6, 1.0],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(10, 8, 4, 10),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                widget.playlist.title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.bodyMedium,
                              ),
                            ],
                          ),
                        ),
                        // 溢出菜单：长按/点击不触发进入歌单
                        GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: _showActions,
                          child: Padding(
                            padding: const EdgeInsets.all(6),
                            child: Icon(
                              Icons.more_vert,
                              size: 18,
                              color: tokens.colors.textSecondary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TileCover extends ConsumerWidget {
  const _TileCover({required this.playlist});

  final Playlist playlist;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final coverUrl = playlist.coverUrl;
    final placeholder = ColoredBox(
      color: tokens.colors.surfaceVariant,
      child: Center(
        child: Icon(
          Icons.music_note,
          color: tokens.colors.textSecondary,
          size: 32,
        ),
      ),
    );
    return Semantics(
      label: '${playlist.title} 封面',
      image: true,
      child: ExcludeSemantics(
        child: coverUrl == null
            ? placeholder
            : Image(
                image: catalogCover(ref, coverUrl, playlist.sourceCode),
                fit: BoxFit.cover,
                frameBuilder: (context, child, frame, loadedSynchronously) =>
                    frame != null || loadedSynchronously ? child : placeholder,
                errorBuilder: (context, error, stack) => placeholder,
              ),
      ),
    );
  }
}

class CatalogTrackRow extends ConsumerWidget {
  const CatalogTrackRow({
    super.key,
    required this.track,
    this.rank,
    this.selectMode = false,
    this.selected = false,
    this.onLongPress,
    this.onSelectToggle,
  });
  final Track track;
  final int? rank;
  final bool selectMode;
  final bool selected;
  final VoidCallback? onLongPress;
  final VoidCallback? onSelectToggle;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cover = catalogTrackCover(ref, track);
    ref.watch(libraryProvider);
    return TrackRow(
      title: track.title,
      artist: [
        track.artists.map((a) => a.name).join(' / '),
        if (track.album != null) track.album!.title,
      ].join(' · '),
      source: track.key.sourceCode.value,
      rank: rank,
      isDownloaded: ref.read(libraryProvider.notifier).isDownloaded(track),
      coverSize: 52,
      coverRadius: 12,
      verticalPadding: NoraThemeTokens.of(context).space.md,
      cover: cover,
      selectMode: selectMode,
      selected: selected,
      onLongPress: onLongPress,
      onSelectToggle: onSelectToggle,
      onTap: () => ref.read(playerProvider.notifier).playCatalogTrack(track),
      onMore: () => showCatalogTrackActions(context, track),
    );
  }
}
