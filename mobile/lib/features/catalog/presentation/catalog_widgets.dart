import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/core/services/service_support.dart';
import 'package:noramusic/data/services/system_repository.dart';
import 'package:noramusic/designsystem/cover_image.dart';
import 'package:noramusic/designsystem/nora_components.dart';
import 'package:noramusic/designsystem/nora_theme.dart';
import 'package:noramusic/designsystem/source_chip.dart';
import 'package:noramusic/designsystem/track_row.dart';
import 'package:noramusic/designsystem/view_states.dart';
import 'package:noramusic/designsystem/animations/animated_list_item.dart';
import 'package:noramusic/designsystem/glass/glass_card.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/features/catalog/application/catalog_feed.dart';
import 'package:noramusic/features/catalog/presentation/catalog_track_actions.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';
import 'package:noramusic/features/library/presentation/library_page.dart';
import 'package:noramusic/infrastructure/network/catalog_network_image.dart';
import 'package:noramusic/infrastructure/network/catalog_network_providers.dart';
import 'package:noramusic/routing/route_ids.dart';

const catalogSources = [
  ('kw', '酷我'),
  ('kg', '酷狗'),
  ('tx', 'QQ'),
  ('wy', '网易'),
  ('mg', '咪咕'),
];

ImageProvider catalogCover(WidgetRef ref, Uri url, SourceCode? source) =>
    CatalogNetworkImage(
      uri: url,
      platform: source?.value ?? 'public-image',
      scheduler: ref.read(platformRequestSchedulerProvider),
      cache: ref.read(platformCacheRepositoryProvider),
    );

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
      return const EmptyState(title: '暂无结果', description: '当前平台未返回匹配内容');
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
          for (var i = 0; i < playlists.length; i++) ...[
            _CatalogChartTile(playlists[i]),
            if (i < 3) _ChartPreview(playlists[i]),
          ]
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
                  mainAxisExtent:
                      width * 0.75 +
                      23 +
                      MediaQuery.textScalerOf(context).scale(64),
                ),
                itemCount: playlists.length,
                itemBuilder: (context, index) =>
                    AnimatedGridItem(
                      index: index,
                      staggerDelay: const Duration(milliseconds: 40),
                      child: _PlaylistTile(playlists[index]),
                    ),
              );
            },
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
            child: OutlinedButton(
              onPressed: controller.loadMore,
              child: const Text('加载更多'),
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
      itemCount: charts.length * 2 + 1,
      itemBuilder: (context, index) {
        if (index < charts.length * 2) {
          final chart = charts[index ~/ 2];
          return index.isEven ? _CatalogChartTile(chart) : _ChartPreview(chart);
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
              OutlinedButton(
                onPressed: controller.loadMore,
                child: const Text('加载更多'),
              ),
          ],
        );
      },
    );
  }
}

class _CatalogChartTile extends StatefulWidget {
  const _CatalogChartTile(this.chart);
  final Playlist chart;

  @override
  State<_CatalogChartTile> createState() => _CatalogChartTileState();
}

class _CatalogChartTileState extends State<_CatalogChartTile> with SingleTickerProviderStateMixin {
  late AnimationController _scaleController;
  late Animation<double> _scaleAnimation;

  @override
  void initState() {
    super.initState();
    _scaleController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 150),
    );
    _scaleAnimation = Tween<double>(begin: 1.0, end: 0.98).animate(
      CurvedAnimation(parent: _scaleController, curve: Curves.easeOut),
    );
  }

  @override
  void dispose() {
    _scaleController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: ScaleTransition(
        scale: _scaleAnimation,
        child: GlassCard(
          intensity: GlassIntensity.light,
          padding: EdgeInsets.zero,
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTapDown: (_) => _scaleController.forward(),
              onTapUp: (_) => _scaleController.reverse(),
              onTapCancel: () => _scaleController.reverse(),
              onTap: () => context.push(
                RouteIds.playlist(
                  '${widget.chart.sourceCode!.value}:${Uri.encodeComponent(widget.chart.id)}',
                ),
              ),
              borderRadius: NoraRadii.medium,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    // 封面 - 圆角 + 渐变叠加
                    Stack(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: Consumer(
                            builder: (context, ref, child) {
                              return CoverImage(
                                semanticLabel: widget.chart.title,
                                size: 64,
                                image: widget.chart.coverUrl == null
                                    ? null
                                    : catalogCover(ref, widget.chart.coverUrl!, widget.chart.sourceCode),
                              );
                            },
                          ),
                        ),
                        // 左上角渐变装饰
                        Positioned(
                          top: 0,
                          left: 0,
                          child: Container(
                            width: 32,
                            height: 32,
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: [
                                  ext.accent.withValues(alpha: 0.8),
                                  Colors.transparent,
                                ],
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                              ),
                              borderRadius: const BorderRadius.only(
                                topLeft: Radius.circular(12),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.chart.title,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              color: ext.textPrimary,
                            ),
                          ),
                          if (widget.chart.description?.isNotEmpty == true) ...[
                            const SizedBox(height: 4),
                            Text(
                              widget.chart.description!,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 13,
                                color: ext.textSecondary,
                                height: 1.4,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [ext.accent, ext.accentSecondary],
                        ),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.play_arrow,
                        color: Colors.white,
                        size: 18,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ChartPreview extends ConsumerWidget {
  const _ChartPreview(this.chart);
  final Playlist chart;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ext = NoraThemeExtension.of(context);
    final provider = chartPreviewProvider(
      SongKey(sourceCode: chart.sourceCode!, remoteSongId: chart.id),
    );
    final result = ref.watch(provider);
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: result.when(
        skipError: true,
        loading: () => const LoadingState(height: 180, label: '加载榜单歌曲'),
        error: (error, _) {
          final failure = catalogError(error);
          return GlassCard(
            intensity: GlassIntensity.light,
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    failure.message,
                    style: TextStyle(color: ext.textSecondary),
                  ),
                ),
                if (failure.retryable)
                  IconButton(
                    tooltip: '重试榜单歌曲',
                    onPressed: () => ref.invalidate(provider),
                    icon: const Icon(Icons.refresh, size: 20),
                  ),
              ],
            ),
          );
        },
        data: (page) => GlassCard(
          intensity: GlassIntensity.light,
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (page.stale)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    '当前显示缓存榜单',
                    style: TextStyle(
                      fontSize: 12,
                      color: ext.textSecondary,
                    ),
                  ),
                ),
              if (result.hasError)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          '刷新失败，保留缓存榜单',
                          style: TextStyle(
                            fontSize: 12,
                            color: ext.textSecondary,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: '重试榜单歌曲',
                        onPressed: () => ref.invalidate(provider),
                        icon: const Icon(Icons.refresh, size: 18),
                      ),
                    ],
                  ),
                ),
              if (page.items.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Center(
                    child: Text(
                      '此榜单暂无歌曲',
                      style: TextStyle(
                        fontSize: 13,
                        color: ext.textSecondary,
                      ),
                    ),
                  ),
                )
              else
                ...List.generate(
                  page.items.length < 3 ? page.items.length : 3,
                  (i) => AnimatedListItem(
                    index: i,
                    staggerDelay: const Duration(milliseconds: 50),
                    child: Padding(
                      padding: EdgeInsets.only(
                        bottom: i < 2 && i < page.items.length - 1 ? 4 : 0,
                      ),
                      child: _CompactTrackRow(
                        track: page.items[i],
                        rank: i + 1,
                      ),
                    ),
                  ),
                ),
              for (final warning in page.warnings)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    warning.message,
                    style: TextStyle(
                      fontSize: 12,
                      color: ext.textSecondary,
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

// 紧凑型歌曲行，用于榜单预览
class _CompactTrackRow extends ConsumerWidget {
  const _CompactTrackRow({
    required this.track,
    required this.rank,
  });

  final Track track;
  final int rank;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ext = NoraThemeExtension.of(context);
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: () {
          // TODO: 播放歌曲
        },
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
          child: Row(
            children: [
              // 排名
              SizedBox(
                width: 24,
                child: Text(
                  '$rank',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    foreground: Paint()
                      ..shader = LinearGradient(
                        colors: [ext.accent, ext.accentSecondary],
                      ).createShader(const Rect.fromLTWH(0, 0, 24, 24)),
                  ),
                  textAlign: TextAlign.center,
                ),
              ),
              const SizedBox(width: 12),
              // 歌曲信息
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      track.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: ext.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      track.artists.map((a) => a.name).join(', '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: ext.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              // 播放按钮
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: ext.surfaceVariant.withValues(alpha: 0.5),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.play_arrow,
                  size: 16,
                  color: ext.textPrimary,
                ),
              ),
            ],
          ),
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
    final ext = NoraThemeExtension.of(context);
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
                    color: ext.backgroundGradient.last.withValues(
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
                    borderRadius: NoraRadii.medium,
                    boxShadow: NoraColors.cardShadow,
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
                    borderRadius: NoraRadii.medium,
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
                          color: ext.textPrimary,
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
                                colors: [ext.accent, ext.accentSecondary],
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
                                color: ext.textSecondary,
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
                              color: ext.textSecondary,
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
                        colors: [ext.accent, ext.accentSecondary],
                      ),
                      borderRadius: BorderRadius.circular(14),
                      boxShadow: [
                        BoxShadow(
                          color: ext.accent.withValues(alpha: 0.35),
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
                            : () => ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text('播放暂未接入')),
                              ),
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
                  color: faved ? NoraColors.favPink : ext.textPrimary,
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
                const SizedBox(width: 8),
                _HeroActionButton(
                  icon: Icons.ios_share,
                  tooltip: '分享',
                  onTap: () => _sharePlaylist(context),
                ),
                const SizedBox(width: 8),
                _HeroActionButton(
                  icon: Icons.download,
                  tooltip: '下载管理',
                  onTap: () => context.push('/library/downloads'),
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
                    child: Text(error, style: TextStyle(color: ext.error)),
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

  Future<void> _sharePlaylist(BuildContext context) async {
    final buffer = StringBuffer(playlist.title);
    for (final track in tracks) {
      buffer.write(
        '\n${track.title} - ${track.artists.map((a) => a.name).join(' / ')}',
      );
    }
    final call = ServiceCall();
    try {
      await const SystemRepository().shareText(buffer.toString(), call);
    } catch (_) {
      call.cancel();
    }
  }
}

class _HeroTag extends StatelessWidget {
  const _HeroTag(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        color: ext.surfaceVariant,
        borderRadius: NoraRadii.small,
      ),
      child: Text(
        text,
        style: TextStyle(fontSize: 10, color: ext.textSecondary),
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
    final ext = NoraThemeExtension.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final button = GestureDetector(
      onTap: onTap,
      child: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: isDark ? ext.surface.withValues(alpha: 0.8) : ext.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isDark ? ext.border.withValues(alpha: 0.3) : ext.border,
            width: isDark ? 1.5 : 1,
          ),
        ),
        alignment: Alignment.center,
        child: Icon(icon, size: 19, color: color ?? ext.textPrimary),
      ),
    );
    final tip = tooltip;
    return tip == null ? button : Tooltip(message: tip, child: button);
  }
}

class _PlaylistTile extends StatefulWidget {
  const _PlaylistTile(this.playlist);
  final Playlist playlist;

  @override
  State<_PlaylistTile> createState() => _PlaylistTileState();
}

class _PlaylistTileState extends State<_PlaylistTile> with SingleTickerProviderStateMixin {
  late AnimationController _scaleController;
  late Animation<double> _scaleAnimation;

  @override
  void initState() {
    super.initState();
    _scaleController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 150),
    );
    _scaleAnimation = Tween<double>(begin: 1.0, end: 0.97).animate(
      CurvedAnimation(parent: _scaleController, curve: Curves.easeOut),
    );
  }

  @override
  void dispose() {
    _scaleController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    final source = widget.playlist.sourceCode!.value;
    return ScaleTransition(
      scale: _scaleAnimation,
      child: Container(
        decoration: BoxDecoration(
          color: ext.surface,
          borderRadius: NoraRadii.medium,
          boxShadow: NoraColors.cardShadow,
        ),
        child: ClipRRect(
          borderRadius: NoraRadii.medium,
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTapDown: (_) => _scaleController.forward(),
              onTapUp: (_) => _scaleController.reverse(),
              onTapCancel: () => _scaleController.reverse(),
              onTap: () => context.push(
                RouteIds.playlist('$source:${Uri.encodeComponent(widget.playlist.id)}'),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Stack(
                    children: [
                      AspectRatio(
                        aspectRatio: 4 / 3,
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
                      Positioned(
                        right: 8,
                        bottom: 8,
                        child: Container(
                          width: 30,
                          height: 30,
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [ext.accent, ext.accentSecondary],
                            ),
                            shape: BoxShape.circle,
                            boxShadow: [
                              BoxShadow(
                                color: ext.accent.withValues(alpha: 0.4),
                                blurRadius: 8,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                          alignment: Alignment.center,
                          child: const Icon(
                            Icons.play_arrow,
                            size: 17,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ],
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.playlist.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                        const SizedBox(height: 6),
                        _HeroTag(SourceChip.nameOf(source)),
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
    final ext = NoraThemeExtension.of(context);
    final coverUrl = playlist.coverUrl;
    final placeholder = ColoredBox(
      color: ext.surfaceVariant,
      child: Center(
        child: Icon(Icons.music_note, color: ext.textSecondary, size: 32),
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
    final coverUrl =
        track.coverUrl ??
        ref.watch(catalogTrackCoverProvider(track)).asData?.value?.uri;
    return TrackRow(
      title: track.title,
      artist: [
        track.artists.map((a) => a.name).join(' / '),
        if (track.album != null) track.album!.title,
      ].join(' · '),
      source: track.key.sourceCode.value,
      rank: rank,
      coverSize: 52,
      coverRadius: 12,
      verticalPadding: NoraSpacing.s12,
      cover: coverUrl == null
          ? null
          : catalogCover(ref, coverUrl, track.key.sourceCode),
      selectMode: selectMode,
      selected: selected,
      onLongPress: onLongPress,
      onSelectToggle: onSelectToggle,
      onTap: () => ref.read(playerProvider.notifier).playCatalogTrack(track),
      onMore: () => showCatalogTrackActions(context, track),
    );
  }
}
