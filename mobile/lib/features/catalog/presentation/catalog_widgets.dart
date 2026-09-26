import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/core/services/service_support.dart';
import 'package:noramusic/data/services/system_repository.dart';
import 'package:noramusic/designsystem/cover_image.dart';
import 'package:noramusic/designsystem/nora_components.dart';
import 'package:noramusic/designsystem/nora_sheet.dart';
import 'package:noramusic/designsystem/nora_theme.dart';
import 'package:noramusic/designsystem/source_chip.dart';
import 'package:noramusic/designsystem/track_row.dart';
import 'package:noramusic/designsystem/view_states.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/features/catalog/application/catalog_feed.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';
import 'package:noramusic/infrastructure/network/catalog_network_image.dart';
import 'package:noramusic/infrastructure/network/pigeon_request_scheduler.dart';
import 'package:noramusic/routing/route_ids.dart';

const catalogSources = [
  ('kw', '酷我'),
  ('kg', '酷狗'),
  ('tx', 'QQ'),
  ('wy', '网易'),
  ('mg', '咪咕'),
];

ImageProvider catalogCover(Uri url, SourceCode? source) => source?.value == 'wy'
    ? CatalogNetworkImage(
        uri: url,
        platform: 'wy',
        scheduler: PigeonRequestScheduler(),
      )
    : NetworkImage('$url');

class CatalogFeedBody extends ConsumerWidget {
  const CatalogFeedBody({
    super.key,
    required this.query,
    this.playlistLimit,
    this.showPagination = true,
    this.chartLayout = false,
  });
  final CatalogFeedQuery query;
  final int? playlistLimit;
  final bool showPagination;
  final bool chartLayout;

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
                      width + 20 + MediaQuery.textScalerOf(context).scale(64),
                ),
                itemCount: playlists.length,
                itemBuilder: (context, index) =>
                    _PlaylistTile(playlists[index]),
              );
            },
          ),
        for (var i = 0; i < state.tracks.length; i++)
          CatalogTrackRow(track: state.tracks[i], rank: i + 1),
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

class _CatalogChartTile extends StatelessWidget {
  const _CatalogChartTile(this.chart);
  final Playlist chart;

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: ext.surface,
        borderRadius: NoraRadii.small,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => context.push(
            RouteIds.playlist(
              '${chart.sourceCode!.value}:${Uri.encodeComponent(chart.id)}',
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                CoverImage(
                  semanticLabel: chart.title,
                  size: 76,
                  image: chart.coverUrl == null
                      ? null
                      : catalogCover(chart.coverUrl!, chart.sourceCode),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        chart.title,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      if (chart.description?.isNotEmpty == true) ...[
                        const SizedBox(height: 6),
                        Text(
                          chart.description!,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right),
              ],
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
    final provider = chartPreviewProvider(
      SongKey(sourceCode: chart.sourceCode!, remoteSongId: chart.id),
    );
    final result = ref.watch(provider);
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: result.when(
        loading: () => const LoadingState(height: 56, label: '加载榜单歌曲'),
        error: (error, _) {
          final failure = catalogError(error);
          return Row(
            children: [
              Expanded(child: Text(failure.message)),
              if (failure.retryable)
                IconButton(
                  tooltip: '重试榜单歌曲',
                  onPressed: () => ref.invalidate(provider),
                  icon: const Icon(Icons.refresh),
                ),
            ],
          );
        },
        data: (page) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (page.stale) const Text('当前显示缓存榜单'),
            for (var i = 0; i < page.items.length && i < 3; i++)
              CatalogTrackRow(track: page.items[i], rank: i + 1),
            if (page.items.isEmpty) const Text('此榜单暂无歌曲'),
            for (final warning in page.warnings) Text(warning.message),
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
  });

  final Playlist playlist;
  final String source;
  final List<Track> tracks;

  String get _collectionId =>
      'catalog-playlist:${playlist.sourceCode?.value ?? source}:${playlist.id}';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ext = NoraThemeExtension.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final sourceName = SourceChip.nameOf(source);
    final faved = ref.watch(
      playerProvider.select((s) => s.savedCollections.contains(_collectionId)),
    );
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
                        child: _heroBg(),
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
                    size: 118,
                    image: playlist.coverUrl == null
                        ? null
                        : catalogCover(playlist.coverUrl!, playlist.sourceCode),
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
                            '${tracks.length} 首',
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
            if (playlist.description?.isNotEmpty == true) ...[
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 15,
                  vertical: 13,
                ),
                decoration: BoxDecoration(
                  color: ext.surface,
                  borderRadius: NoraRadii.medium,
                  border: Border.all(color: ext.border),
                ),
                child: Text(
                  playlist.description!.replaceAll(RegExp(r'\s+'), ' ').trim(),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    height: 1.65,
                    color: ext.textSecondary,
                  ),
                ),
              ),
            ],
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
                              size: 15,
                              color: Colors.white,
                            ),
                            const SizedBox(width: 7),
                            Text(
                              '播放全部 (${tracks.length})',
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                _HeroActionButton(
                  icon: faved ? Icons.favorite : Icons.favorite_border,
                  color: faved ? NoraColors.favPink : ext.textPrimary,
                  tooltip: faved ? '取消收藏' : '收藏',
                  onTap: () {
                    ref
                        .read(playerProvider.notifier)
                        .toggleCollection(_collectionId);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(faved ? '已取消收藏' : '已收藏')),
                    );
                  },
                ),
                const SizedBox(width: 10),
                _HeroActionButton(
                  icon: Icons.ios_share,
                  tooltip: '分享',
                  onTap: () => _sharePlaylist(context),
                ),
                const SizedBox(width: 10),
                _HeroActionButton(
                  icon: Icons.download,
                  tooltip: '下载管理',
                  onTap: () => context.push('/library/downloads'),
                ),
              ],
            ),
            const SizedBox(height: 14),
          ],
        ),
      ],
    );
  }

  Widget _heroBg() {
    final coverUrl = playlist.coverUrl;
    if (coverUrl != null) {
      return Image(
        image: catalogCover(coverUrl, playlist.sourceCode),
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
    final button = GestureDetector(
      onTap: onTap,
      child: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: ext.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: ext.border),
        ),
        alignment: Alignment.center,
        child: Icon(icon, size: 19, color: color ?? ext.textPrimary),
      ),
    );
    final tip = tooltip;
    return tip == null ? button : Tooltip(message: tip, child: button);
  }
}

class _PlaylistTile extends StatelessWidget {
  const _PlaylistTile(this.playlist);
  final Playlist playlist;
  @override
  Widget build(BuildContext context) {
    final source = playlist.sourceCode!.value;
    return InkWell(
      onTap: () => context.push(
        RouteIds.playlist('$source:${Uri.encodeComponent(playlist.id)}'),
      ),
      borderRadius: NoraRadii.small,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AspectRatio(
            aspectRatio: 1,
            child: CoverImage(
              semanticLabel: '${playlist.title} 封面',
              size: double.infinity,
              image: playlist.coverUrl == null
                  ? null
                  : catalogCover(playlist.coverUrl!, playlist.sourceCode),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            playlist.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: 4),
          Text(
            SourceChip.nameOf(source),
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}

class CatalogTrackRow extends ConsumerWidget {
  const CatalogTrackRow({super.key, required this.track, this.rank});
  final Track track;
  final int? rank;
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
      cover: coverUrl == null
          ? null
          : catalogCover(coverUrl, track.key.sourceCode),
      onTap: () => ref.read(playerProvider.notifier).playCatalogTrack(track),
      onMore: () =>
          showNoraSheet(context, title: '歌曲信息', child: _TrackInfo(track)),
    );
  }
}

class _TrackInfo extends ConsumerWidget {
  const _TrackInfo(this.track);
  final Track track;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final detail = ref.watch(catalogTrackProvider(track.key));
    final current = detail.asData?.value ?? track;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(current.title, style: Theme.of(context).textTheme.titleLarge),
        Text(current.artists.map((a) => a.name).join(' / ')),
        if (current.album != null) Text(current.album!.title),
        Text('${current.sourceLabel} · ${current.key.remoteSongId}'),
        if (detail.isLoading) const LoadingState(label: '获取详情', height: 90),
        if (detail.hasError) ...[
          Text(catalogError(detail.error!).message),
          if (catalogError(detail.error!).retryable)
            TextButton.icon(
              onPressed: () => ref.invalidate(catalogTrackProvider(track.key)),
              icon: const Icon(Icons.refresh),
              label: const Text('重试'),
            ),
        ],
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: () {
            ref.read(playerProvider.notifier).playCatalogTrack(current);
            Navigator.of(context).pop();
          },
          icon: const Icon(Icons.play_arrow),
          label: const Text('播放'),
        ),
      ],
    );
  }
}
