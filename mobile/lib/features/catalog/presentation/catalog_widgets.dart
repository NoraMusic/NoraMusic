import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/designsystem/cover_image.dart';
import 'package:noramusic/designsystem/glass/nora_liquid_glass.dart';
import 'package:noramusic/designsystem/nora_buttons.dart';
import 'package:noramusic/designsystem/nora_components.dart';
import 'package:noramusic/designsystem/nora_sheet.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';
import 'package:noramusic/designsystem/source_chip.dart';
import 'package:noramusic/designsystem/track_row.dart';
import 'package:noramusic/designsystem/view_states.dart';
import 'package:noramusic/designsystem/animations/animated_list_item.dart';
import 'package:noramusic/designsystem/animations/nora_hero.dart';
import 'package:noramusic/designsystem/glass/glass_card.dart';
import 'package:noramusic/domain/models/app_error.dart';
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

/// 界面使用的平台来源列表，直接复用搜索模块的定义。
const catalogSources = catalogSearchSources;

/// 信息流主体：按当前查询渲染歌单网格/榜单卡/歌手行/曲目行，并处理空态、错误与分页。
class CatalogFeedBody extends ConsumerWidget {
  /// 传入查询参数及可选的歌单数量上限、分页/榜单布局开关与多选回调。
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
    this.onCollapse,
  });
  final CatalogFeedQuery query;
  final int? playlistLimit;
  final bool showPagination;
  final bool chartLayout;
  final VoidCallback? onCollapse;

  /// 多选模式（默认关闭，仅歌单详情页启用，不影响发现首页/搜索/榜单）。
  final bool selectMode;
  final Set<String> selectedKeys;
  final void Function(Track track)? onTrackLongPress;
  final void Function(Track track)? onTrackSelectToggle;

  /// 多选操作栏，显示在歌单信息下方
  final Widget? selectionBar;

  /// 无内容时按加载/错误/空态分支展示；有内容时按榜单或歌单网格、歌手、曲目顺序排列。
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
            _CatalogPaginationBar(
              hasMore: true,
              loading: false,
              onLoadMore: controller.loadMore,
              onCollapse: onCollapse,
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
                padding: EdgeInsets.zero,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: count,
                  mainAxisSpacing: 16,
                  crossAxisSpacing: 12,
                  mainAxisExtent: playlistTileMainAxisExtent(context, width),
                ),
                itemCount: playlists.length,
                itemBuilder: (context, index) {
                  final pl = playlists[index];
                  final plSource = pl.sourceCode?.value ?? query.source;
                  final firstIndex = playlists.indexWhere(
                    (e) =>
                        e.id == pl.id &&
                        (e.sourceCode?.value ?? query.source) == plSource,
                  );
                  return AnimatedGridItem(
                    index: index,
                    staggerDelay: const Duration(milliseconds: 20),
                    child: _PlaylistTile(
                      pl,
                      source: query.source,
                      heroEnabled: firstIndex == index,
                    ),
                  );
                },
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
            showSourceTag: query.source == 'all',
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
        if (showPagination || onCollapse != null || state.loading)
          _CatalogPaginationBar(
            hasMore:
                showPagination &&
                state.pageInfo?.hasMore == true &&
                state.error == null,
            loading: state.loading,
            onLoadMore: controller.loadMore,
            onCollapse: onCollapse,
          ),
      ],
    );
  }
}

/// 榜单的 sliver 版信息流：在 CustomScrollView 内逐条渲染榜单卡，无内容时回落为普通信息流主体。
class CatalogChartsSliver extends ConsumerWidget {
  /// 传入查询参数、榜单数量上限与是否显示分页按钮。
  const CatalogChartsSliver({
    super.key,
    required this.query,
    this.limit,
    this.showPagination = false,
    this.onCollapse,
  });
  final CatalogFeedQuery query;
  final int? limit;
  final bool showPagination;
  final VoidCallback? onCollapse;

  /// 有内容时以 SliverList 渲染榜单并在末尾追加缓存提示、警告、错误与分页按钮。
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
            if (showPagination || onCollapse != null || state.loading)
              _CatalogPaginationBar(
                hasMore:
                    showPagination &&
                    state.pageInfo?.hasMore == true &&
                    state.error == null,
                loading: state.loading,
                onLoadMore: controller.loadMore,
                onCollapse: onCollapse,
              ),
          ],
        );
      },
    );
  }
}

/// 居中紧凑中性胶囊分页条，避免通栏强色按钮喧宾夺主，并在展开态提供「收起」快捷入口。
class _CatalogPaginationBar extends StatelessWidget {
  const _CatalogPaginationBar({
    required this.hasMore,
    required this.loading,
    required this.onLoadMore,
    this.onCollapse,
  });

  final bool hasMore;
  final bool loading;
  final VoidCallback onLoadMore;
  final VoidCallback? onCollapse;

  @override
  Widget build(BuildContext context) {
    if (!hasMore && !loading && onCollapse == null) {
      return const SizedBox.shrink();
    }
    final tokens = NoraThemeTokens.of(context);

    return Padding(
      padding: const EdgeInsets.only(top: 12, bottom: 0),
      child: Center(
        child: Wrap(
          alignment: WrapAlignment.center,
          spacing: 10,
          runSpacing: 8,
          children: [
            if (loading)
              NoraLiquidGlassSurface(
                intensity: GlassIntensity.light,
                isPill: true,
                height: 36,
                padding: const EdgeInsets.symmetric(horizontal: 18),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: tokens.colors.textSecondary,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '加载中…',
                      style: tokens.typo.caption.copyWith(
                        color: tokens.colors.textSecondary,
                      ),
                    ),
                  ],
                ),
              )
            else if (hasMore)
              NoraGlassPillButton(
                label: '加载更多',
                trailingIcon: Icons.expand_more_rounded,
                height: 36,
                padding: const EdgeInsets.symmetric(horizontal: 18),
                textStyle: tokens.typo.caption.copyWith(
                  fontWeight: FontWeight.w600,
                ),
                onTap: onLoadMore,
              ),
            if (onCollapse != null && !loading)
              NoraGlassPillButton(
                label: '收起',
                trailingIcon: Icons.expand_less_rounded,
                height: 36,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                textStyle: tokens.typo.caption.copyWith(
                  fontWeight: FontWeight.w500,
                ),
                onTap: onCollapse,
              ),
          ],
        ),
      ),
    );
  }
}

/// 榜单卡片：左侧封面（支持右下角 ▶ 一键播放榜单）+ 榜单标题 + 右侧前三首单行曲目预览。
class _ChartCard extends ConsumerStatefulWidget {
  const _ChartCard(this.chart);
  final Playlist chart;

  @override
  ConsumerState<_ChartCard> createState() => _ChartCardState();
}

class _ChartCardState extends ConsumerState<_ChartCard> {
  static const _posterSize = 92.0;

  bool _startingPlayback = false;

  void _open(BuildContext context) => context.push(
    RouteIds.playlist(
      '${widget.chart.sourceCode!.value}:${Uri.encodeComponent(widget.chart.id)}',
    ),
  );

  Future<void> _playChart(List<Track> previewItems) async {
    final source = widget.chart.sourceCode;
    if (_startingPlayback || source == null) return;
    setState(() => _startingPlayback = true);
    try {
      late final List<Track> tracks;
      try {
        tracks = await ref.read(playlistPlaybackLoaderProvider)(
          source,
          widget.chart.id,
        );
      } catch (error) {
        if (previewItems.isNotEmpty) {
          tracks = previewItems;
        } else {
          if (mounted) {
            final message = error is CatalogException
                ? error.error.message
                : '榜单加载失败，请稍后重试';
            ScaffoldMessenger.of(
              context,
            ).showSnackBar(SnackBar(content: Text(message)));
          }
          return;
        }
      }
      if (tracks.isEmpty) {
        if (mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(const SnackBar(content: Text('此榜单暂无可播放歌曲')));
        }
        return;
      }
      await ref.read(playerProvider.notifier).playCatalogQueue(tracks);
    } finally {
      if (mounted) {
        setState(() => _startingPlayback = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = NoraThemeTokens.of(context);
    final provider = chartPreviewProvider(
      SongKey(
        sourceCode: widget.chart.sourceCode!,
        remoteSongId: widget.chart.id,
      ),
    );
    final result = ref.watch(provider);
    final items = result.value?.items ?? const <Track>[];
    // 刷新失败但有缓存时，在行下方给一条重试，避免挤占固定的内容区。
    final staleRetry =
        result.hasError && items.isNotEmpty && result.value?.stale == true;
    return Padding(
      padding: EdgeInsets.only(bottom: tokens.space.md),
      child: GlassCard(
        intensity: GlassIntensity.light,
        padding: EdgeInsets.zero,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: () => _open(context),
            borderRadius: BorderRadius.circular(tokens.shape.md),
            child: Padding(
              padding: EdgeInsets.all(tokens.space.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          widget.chart.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: tokens.typo.bodyStrong.copyWith(
                            fontWeight: FontWeight.w700,
                            color: tokens.colors.textPrimary,
                          ),
                        ),
                      ),
                      SizedBox(width: tokens.space.sm),
                      Icon(
                        Icons.chevron_right_rounded,
                        size: 18,
                        color: tokens.colors.textTertiary,
                      ),
                    ],
                  ),
                  SizedBox(height: tokens.space.sm + 2),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      SizedBox(
                        width: _posterSize,
                        height: _posterSize,
                        child: _ChartPoster(
                          chart: widget.chart,
                          playingBusy: _startingPlayback,
                          onPlay: () => _playChart(items),
                        ),
                      ),
                      SizedBox(width: tokens.space.md),
                      Expanded(
                        child: result.isLoading && items.isEmpty
                            ? const SizedBox(
                                height: _posterSize,
                                child: LoadingState(
                                  height: _posterSize,
                                  label: '加载榜单歌曲',
                                ),
                              )
                            : items.isEmpty
                            ? SizedBox(
                                height: _posterSize,
                                child: Center(
                                  child: Text(
                                    result.hasError ? '榜单加载失败' : '此榜单暂无歌曲',
                                    style: tokens.typo.caption.copyWith(
                                      color: tokens.colors.textSecondary,
                                    ),
                                  ),
                                ),
                              )
                            : ConstrainedBox(
                                constraints: const BoxConstraints(
                                  minHeight: _posterSize,
                                ),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  mainAxisAlignment: items.length >= 3
                                      ? MainAxisAlignment.spaceBetween
                                      : MainAxisAlignment.center,
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    for (
                                      var i = 0;
                                      i < items.length && i < 3;
                                      i++
                                    ) ...[
                                      if (i > 0)
                                        SizedBox(height: tokens.space.xs),
                                      _ChartTrackRow(
                                        track: items[i],
                                        rank: i + 1,
                                        rankColor: switch (i) {
                                          0 => tokens.colors.rankFirst,
                                          1 => tokens.colors.rankSecond,
                                          _ => tokens.colors.rankThird,
                                        },
                                      ),
                                    ],
                                  ],
                                ),
                              ),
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
                          textStyle: tokens.typo.label,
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

/// 榜单封面：有原图时保持画面完整干净（不重复叠印标题），无图或加载失败时展示渐变+标题兜底，右下角带独立可点的播放按钮。
class _ChartPoster extends ConsumerWidget {
  const _ChartPoster({
    required this.chart,
    required this.onPlay,
    this.playingBusy = false,
  });

  final Playlist chart;
  final VoidCallback onPlay;
  final bool playingBusy;

  Widget _fallback(LinearGradient gradient, NoraThemeTokens tokens) {
    return Stack(
      fit: StackFit.expand,
      children: [
        DecoratedBox(decoration: BoxDecoration(gradient: gradient)),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Colors.transparent, Color(0xA6000000)],
              stops: [0.45, 1.0],
            ),
          ),
        ),
        Padding(
          padding: EdgeInsets.all(tokens.space.sm),
          child: Align(
            alignment: Alignment.bottomLeft,
            child: Text(
              chart.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: tokens.typo.caption.copyWith(
                fontWeight: FontWeight.w700,
                color: Colors.white,
                height: 1.25,
              ),
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = NoraThemeTokens.of(context);
    final isDark = tokens.brightness == Brightness.dark;
    final coverUrl = chart.coverUrl;
    final gradient = LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [tokens.colors.accent, tokens.colors.accentPress],
    );
    return AspectRatio(
      aspectRatio: 1,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: tokens.shape.rSm,
          border: Border.all(
            color: isDark
                ? Colors.white.withValues(alpha: 0.10)
                : tokens.colors.hairline,
            width: 0.8,
          ),
        ),
        child: ClipRRect(
          borderRadius: tokens.shape.rSm,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (coverUrl == null)
                _fallback(gradient, tokens)
              else
                Image(
                  image: catalogCover(ref, coverUrl, chart.sourceCode),
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => _fallback(gradient, tokens),
                ),
              // 右下角独立播放热区（44x44dp 触控区，拦截外层卡片跳转）
              Positioned(
                right: 0,
                bottom: 0,
                width: 44,
                height: 44,
                child: Semantics(
                  button: true,
                  enabled: !playingBusy,
                  label: '播放${chart.title}',
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: playingBusy ? null : onPlay,
                    child: Align(
                      alignment: Alignment.bottomRight,
                      child: Padding(
                        padding: const EdgeInsets.only(right: 6, bottom: 6),
                        child: Container(
                          width: 28,
                          height: 28,
                          decoration: BoxDecoration(
                            color: const Color(0x8C0F121A),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.38),
                              width: 0.8,
                            ),
                          ),
                          alignment: Alignment.center,
                          child: playingBusy
                              ? const SizedBox(
                                  width: 13,
                                  height: 13,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 1.8,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(
                                  Icons.play_arrow_rounded,
                                  size: 16,
                                  color: Colors.white,
                                ),
                        ),
                      ),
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

/// 榜单卡片右侧的单首歌曲行（方案 A）：排名 + 单行「歌名 - 歌手」；点击播放，长按呼出更多操作。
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
    final tokens = NoraThemeTokens.of(context);
    ref.watch(libraryProvider);
    final isDownloaded = ref.read(libraryProvider.notifier).isDownloaded(track);
    final playingKey = ref.watch(
      playerProvider.select(
        (s) => (s.catalogTrack?.key ?? s.currentTrack?.track.key)?.toString(),
      ),
    );
    final isPlaying = playingKey == track.key.toString();
    final artistNames = track.artists
        .map((artist) => artist.name)
        .where((name) => name.isNotEmpty)
        .join(' / ');
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 28),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: () => ref.read(playerProvider.notifier).playCatalogTrack(track),
          onLongPress: () => showCatalogTrackActions(context, track),
          borderRadius: tokens.shape.rXs,
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: tokens.space.xxs,
              vertical: tokens.space.xxs,
            ),
            child: Row(
              children: [
                SizedBox(
                  width: 20,
                  child: isPlaying
                      ? Center(
                          child: Icon(
                            Icons.graphic_eq_rounded,
                            size: 15,
                            color: tokens.colors.accent,
                          ),
                        )
                      : Text(
                          '$rank',
                          textAlign: TextAlign.center,
                          style: tokens.typo.numeric.copyWith(
                            fontWeight: FontWeight.w800,
                            fontStyle: FontStyle.italic,
                            color: rankColor,
                          ),
                        ),
                ),
                SizedBox(width: tokens.space.sm),
                Expanded(
                  child: Text.rich(
                    TextSpan(
                      text: track.title,
                      style: tokens.typo.caption.copyWith(
                        fontWeight: FontWeight.w600,
                        height: 1.25,
                        color: isPlaying
                            ? tokens.colors.accent
                            : tokens.colors.textPrimary,
                      ),
                      children: [
                        if (artistNames.isNotEmpty)
                          TextSpan(
                            text: ' - $artistNames',
                            style: tokens.typo.caption.copyWith(
                              fontWeight: FontWeight.w400,
                              height: 1.25,
                              color: isPlaying
                                  ? tokens.colors.accent.withValues(alpha: 0.78)
                                  : tokens.colors.textSecondary,
                            ),
                          ),
                      ],
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (isDownloaded) ...[
                  SizedBox(width: tokens.space.xs),
                  const DownloadedMark(size: 18),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 歌单详情页的惰性 Sliver 组合：顶部 Hero + 懒加载曲目列表 + 分页条。
class CatalogPlaylistSliverGroup extends ConsumerWidget {
  const CatalogPlaylistSliverGroup({
    super.key,
    required this.query,
    this.selectMode = false,
    this.selectedKeys = const {},
    this.onToggleSelectMode,
    this.onTrackLongPress,
    this.onTrackSelectToggle,
    this.selectionBar,
    this.horizontalPadding = const EdgeInsets.symmetric(horizontal: 20),
    this.bottomPadding = 24,
  });

  final CatalogFeedQuery query;
  final bool selectMode;
  final Set<String> selectedKeys;
  final VoidCallback? onToggleSelectMode;
  final void Function(Track track)? onTrackLongPress;
  final void Function(Track track)? onTrackSelectToggle;
  final Widget? selectionBar;
  final EdgeInsets horizontalPadding;
  final double bottomPadding;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(catalogFeedProvider(query));
    final controller = ref.read(catalogFeedProvider(query).notifier);

    if (!state.hasContent) {
      return SliverFillRemaining(
        hasScrollBody: false,
        child: Padding(
          padding: horizontalPadding,
          child: state.loading
              ? const LoadingState()
              : state.error != null
              ? ErrorState(
                  title: state.error!.code == 'CatalogUnsupported'
                      ? '暂未接入'
                      : '加载失败',
                  description: state.error!.message,
                  actionLabel: state.error!.retryable ? '重试' : null,
                  onAction: state.error!.retryable ? controller.retry : null,
                )
              : const EmptyState(title: '暂无结果', description: '当前平台未返回匹配内容'),
        ),
      );
    }

    return SliverMainAxisGroup(
      slivers: [
        SliverPadding(
          padding: EdgeInsets.fromLTRB(
            horizontalPadding.left,
            8,
            horizontalPadding.right,
            0,
          ),
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (state.playlist case final playlist?)
                  _PlaylistHero(
                    playlist: playlist,
                    source: query.source,
                    tracks: state.tracks,
                    total: state.pageInfo?.total,
                    selectMode: selectMode,
                    onToggleSelectMode: onToggleSelectMode,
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
              ],
            ),
          ),
        ),
        SliverPadding(
          padding: horizontalPadding,
          sliver: SliverList.builder(
            itemCount: state.tracks.length,
            itemBuilder: (context, index) {
              final track = state.tracks[index];
              return CatalogTrackRow(
                key: ValueKey(track.key.toString()),
                track: track,
                rank: index + 1,
                showSourceTag: false,
                selectMode: selectMode,
                selected: selectedKeys.contains(track.key.toString()),
                onLongPress: onTrackLongPress == null
                    ? null
                    : () => onTrackLongPress!(track),
                onSelectToggle: onTrackSelectToggle == null
                    ? null
                    : () => onTrackSelectToggle!(track),
              );
            },
          ),
        ),
        SliverPadding(
          padding: EdgeInsets.fromLTRB(
            horizontalPadding.left,
            0,
            horizontalPadding.right,
            bottomPadding,
          ),
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (state.error case final error?)
                  ErrorState(
                    title: '加载失败',
                    description: error.message,
                    actionLabel: error.retryable ? '重试' : null,
                    onAction: error.retryable ? controller.retry : null,
                  ),
                _CatalogPaginationBar(
                  hasMore:
                      state.pageInfo?.hasMore == true && state.error == null,
                  loading: state.loading,
                  onLoadMore: controller.loadMore,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// 歌单详情页顶部的 Hero 区：封面、歌单信息、播放全部、收藏与多选按钮。
class _PlaylistHero extends ConsumerWidget {
  /// 传入歌单、来源、已加载曲目与总曲目数。
  const _PlaylistHero({
    required this.playlist,
    required this.source,
    required this.tracks,
    required this.total,
    this.selectMode = false,
    this.onToggleSelectMode,
  });

  final Playlist playlist;
  final String source;
  final List<Track> tracks;
  final int? total;
  final bool selectMode;
  final VoidCallback? onToggleSelectMode;

  /// 本地收藏用的稳定集合 id，绑定来源与歌单 id 以便跨页面判重。
  String get _collectionId =>
      'catalog-playlist:${playlist.sourceCode?.value ?? source}:${playlist.id}';

  /// 渲染封面与信息区；收藏按钮按 正在保存/进行中/已收藏/未收藏 四态切换图标与提示。
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = NoraThemeTokens.of(context);
    final isDark = tokens.brightness == Brightness.dark;
    final sourceName = SourceChip.nameOf(source);
    ref.watch(libraryProvider);
    final library = ref.read(libraryProvider.notifier);
    final busy = library.collecting(_collectionId);
    final saving = library.savingCollection(_collectionId);
    final faved = library.byId(_collectionId) != null && !saving;
    final totalCount = total ?? tracks.length;
    final countLabel = total == null || total == tracks.length
        ? '共 ${tracks.length} 首歌曲'
        : '共 $totalCount 首 · 已载入 ${tracks.length} 首';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Container(
                  decoration: BoxDecoration(
                    borderRadius: tokens.shape.rMd,
                    boxShadow: tokens.elevation.raised,
                    border: Border.all(
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.10)
                          : tokens.colors.hairline,
                      width: 0.8,
                    ),
                  ),
                  child: NoraHero(
                    tag:
                        'catalog-playlist-cover:${playlist.sourceCode?.value ?? source}:${playlist.id}',
                    borderRadius: tokens.shape.rMd,
                    child: CoverImage(
                      semanticLabel: '${playlist.title} 封面',
                      size: 120,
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
                      borderRadius: tokens.shape.rMd,
                    ),
                  ),
                ),
                SizedBox(width: tokens.space.lg),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        playlist.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: tokens.typo.heading.copyWith(
                          fontWeight: FontWeight.w700,
                          color: tokens.colors.textPrimary,
                        ),
                      ),
                      SizedBox(height: tokens.space.sm),
                      Row(
                        children: [
                          Container(
                            width: 18,
                            height: 18,
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [
                                  tokens.colors.accent,
                                  tokens.colors.accentPress,
                                ],
                              ),
                              shape: BoxShape.circle,
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              sourceName.characters.first,
                              style: tokens.typo.label.copyWith(
                                color: tokens.colors.textOnAccent,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              '$sourceName音乐 · 官方精选',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: tokens.typo.caption.copyWith(
                                color: tokens.colors.textSecondary,
                              ),
                            ),
                          ),
                        ],
                      ),
                      SizedBox(height: tokens.space.xs + 2),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            countLabel,
                            style: tokens.typo.label.copyWith(
                              color: tokens.colors.textTertiary,
                            ),
                          ),
                          if (faved)
                            const NoraBadge('已收藏', kind: NoraBadgeKind.ok),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
            AnimatedSize(
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 200),
              curve: Curves.easeOutCubic,
              alignment: Alignment.topCenter,
              child: selectMode
                  ? const SizedBox.shrink()
                  : Padding(
                      padding: EdgeInsets.only(top: tokens.space.lg + 2),
                      child: Row(
                        children: [
                          Expanded(
                            child: NoraLiquidGlassSurface(
                              intensity: GlassIntensity.medium,
                              isPill: true,
                              height: 44,
                              lite: tracks.isEmpty,
                              interactiveTouch: tracks.isNotEmpty,
                              refractionBoost: 0.02,
                              tint: tracks.isNotEmpty
                                  ? tokens.colors.accent.withValues(
                                      alpha: isDark ? 0.80 : 0.86,
                                    )
                                  : tokens.colors.surfaceSunken.withValues(
                                      alpha: isDark ? 0.55 : 0.75,
                                    ),
                              child: Material(
                                type: MaterialType.transparency,
                                child: InkWell(
                                  onTap: tracks.isEmpty
                                      ? null
                                      : () => _playAll(context, ref),
                                  borderRadius: tokens.shape.rPill,
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(
                                        Icons.play_arrow_rounded,
                                        size: 20,
                                        color: tokens.colors.textOnAccent,
                                      ),
                                      const SizedBox(width: 6),
                                      Text(
                                        '播放全部',
                                        style: tokens.typo.bodyStrong.copyWith(
                                          color: tokens.colors.textOnAccent,
                                        ),
                                      ),
                                      if (tracks.isNotEmpty) ...[
                                        const SizedBox(width: 4),
                                        Text(
                                          '($totalCount)',
                                          style: tokens.typo.numeric.copyWith(
                                            color: tokens.colors.textOnAccent
                                                .withValues(alpha: 0.86),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          _HeroActionButton(
                            icon: busy
                                ? Icons.close_rounded
                                : faved
                                ? Icons.favorite_rounded
                                : Icons.favorite_border_rounded,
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
                          if (onToggleSelectMode != null &&
                              tracks.isNotEmpty) ...[
                            const SizedBox(width: 8),
                            _HeroActionButton(
                              icon: Icons.checklist_rounded,
                              color: tokens.colors.textPrimary,
                              tooltip: '批量选择',
                              onTap: onToggleSelectMode!,
                            ),
                          ],
                        ],
                      ),
                    ),
            ),
            SizedBox(height: selectMode ? tokens.space.lg + 2 : tokens.space.lg),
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
        );
  }

  /// 播放全部：队列非空时先确认是否替换，再从首曲开始播放整个歌单。
  Future<void> _playAll(BuildContext context, WidgetRef ref) async {
    final queueCount = ref.read(playerProvider).queue.length;
    if (queueCount > 0) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => NoraGlassDialog(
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
}

/// Hero 区的圆形图标按钮（如收藏、批量选择），可选提示文案与着色。
class _HeroActionButton extends StatelessWidget {
  /// 传入图标、点击回调与可选的提示文案、颜色。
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
    final tokens = NoraThemeTokens.of(context);
    return NoraGlassIconButton(
      icon: icon,
      size: 44,
      minTapSize: 44,
      iconSize: 19,
      color: color ?? tokens.colors.textPrimary,
      tooltip: tooltip,
      onTap: onTap,
    );
  }
}

/// 返回网格卡片的主轴高度，需容纳接近方形的封面与两行歌单标题。
///
/// 网格使用固定高度让相邻卡片对齐。旧的估算只给标题行留 40 逻辑像素，而 Nora body
/// 样式为 15px、行高 1.4（两行约 42px），在窄屏上会产生轻微溢出；故这里按真实文本样式
/// 并计入文字缩放动态计算高度。
double playlistTileMainAxisExtent(BuildContext context, double width) {
  const fontSize = 13.5;
  const lineHeight = fontSize * 1.36;
  final titleHeight = MediaQuery.textScalerOf(context).scale(lineHeight * 2);
  const menuHeight = 38.0;
  final metadataHeight = math.max(titleHeight, menuHeight).ceilToDouble();
  return width + 16 + metadataHeight + 4;
}

/// 推荐/榜单网格里的单个歌单卡片，含封面、标题与溢出菜单。
class _PlaylistTile extends ConsumerStatefulWidget {
  /// 传入要展示的歌单。
  const _PlaylistTile(
    this.playlist, {
    required this.source,
    this.heroEnabled = true,
  });
  final Playlist playlist;
  final String source;
  final bool heroEnabled;

  /// 卡片持有按压缩放动画状态。
  @override
  ConsumerState<_PlaylistTile> createState() => _PlaylistTileState();
}

/// 歌单卡片状态：按压时播放轻微缩小动画。
class _PlaylistTileState extends ConsumerState<_PlaylistTile>
    with SingleTickerProviderStateMixin {
  late AnimationController _scaleController;
  late Animation<double> _scaleAnimation;

  /// 初始化 150ms 的缩放动画控制器与目标比例。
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

  /// 释放动画控制器。
  @override
  void dispose() {
    _scaleController.dispose();
    super.dispose();
  }

  /// 歌单卡片溢出菜单：播放全部 / 收藏。
  Future<void> _showActions() async {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final source = widget.playlist.sourceCode?.value ?? widget.source;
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
                        sourceCode: SourceCode(source),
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

  /// 封面叠加渐变并响应按压缩放；点击进入歌单，右侧溢出菜单单独处理收藏与播放。
  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final source = widget.playlist.sourceCode?.value ?? widget.source;
    return ScaleTransition(
      scale: _scaleAnimation,
      child: GlassCard(
        intensity: GlassIntensity.light,
        padding: EdgeInsets.zero,
        borderRadius: BorderRadius.circular(tokens.shape.md),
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
                        aspectRatio: 1,
                        child: NoraHero(
                          tag:
                              'catalog-playlist-cover:$source:${widget.playlist.id}',
                          borderRadius: BorderRadius.only(
                            topLeft: Radius.circular(tokens.shape.md),
                            topRight: Radius.circular(tokens.shape.md),
                          ),
                          enabled: widget.heroEnabled,
                          child: _TileCover(playlist: widget.playlist),
                        ),
                      ),
                      // 仅右下角轻柔托底，保留完整封面构图
                      Positioned.fill(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                Colors.transparent,
                                Colors.black.withValues(alpha: 0.20),
                              ],
                              stops: const [0.65, 1.0],
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        right: 8,
                        bottom: 8,
                        child: IgnorePointer(
                          child: Container(
                            width: 26,
                            height: 26,
                            decoration: BoxDecoration(
                              color: const Color(0x730F121A),
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.35),
                                width: 0.75,
                              ),
                            ),
                            alignment: Alignment.center,
                            child: const Icon(
                              Icons.play_arrow_rounded,
                              size: 14,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(10, 8, 2, 8),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(minHeight: 38),
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: Text(
                                widget.playlist.title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w500,
                                  height: 1.36,
                                  color: tokens.colors.textPrimary,
                                ),
                              ),
                            ),
                          ),
                        ),
                        // 溢出菜单：长按/点击不触发进入歌单
                        Semantics(
                          button: true,
                          label: '更多操作',
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: _showActions,
                            child: SizedBox(
                              width: 38,
                              height: 38,
                              child: Center(
                                child: Icon(
                                  Icons.more_vert_rounded,
                                  size: 18,
                                  color: tokens.colors.textSecondary,
                                ),
                              ),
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

/// 歌单卡片的封面图，加载失败或无封面时回退到音符占位。
class _TileCover extends ConsumerWidget {
  /// 传入对应歌单。
  const _TileCover({required this.playlist});

  final Playlist playlist;

  /// 用 Semantics 标注「标题 封面」，ExcludeSemantics 屏蔽图片内部细节避免重复朗读。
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

/// 信息流里的曲目行：封装共享 TrackRow，接好封面、下载标记、多选与播放/更多操作。
class CatalogTrackRow extends ConsumerWidget {
  /// 传入曲目、可选排名与多选状态及回调。
  const CatalogTrackRow({
    super.key,
    required this.track,
    this.rank,
    this.showSourceTag = true,
    this.selectMode = false,
    this.selected = false,
    this.onLongPress,
    this.onSelectToggle,
  });
  final Track track;
  final int? rank;
  final bool showSourceTag;
  final bool selectMode;
  final bool selected;
  final VoidCallback? onLongPress;
  final VoidCallback? onSelectToggle;
  /// 监听音乐库与当前播放状态；点击播放、长按或勾选驱动多选，更多操作打开曲目弹层。
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = NoraThemeTokens.of(context);
    final cover = catalogTrackCover(ref, track);
    ref.watch(libraryProvider);
    final playingKey = ref.watch(
      playerProvider.select(
        (s) => (s.catalogTrack?.key ?? s.currentTrack?.track.key)?.toString(),
      ),
    );
    final trackKey = track.key.toString();
    return TrackRow(
      title: track.title,
      artist: [
        track.artists.map((a) => a.name).join(' / '),
        if (track.album != null) track.album!.title,
      ].join(' · '),
      source: showSourceTag ? track.key.sourceCode.value : null,
      rank: rank,
      isPlaying: playingKey == trackKey,
      isDownloaded: ref.read(libraryProvider.notifier).isDownloaded(track),
      coverSize: 46,
      coverRadius: 10,
      verticalPadding: tokens.space.sm,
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
