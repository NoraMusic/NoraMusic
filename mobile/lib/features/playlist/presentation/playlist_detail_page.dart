import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/designsystem/cover_image.dart';
import 'package:noramusic/designsystem/nora_components.dart';
import 'package:noramusic/designsystem/nora_theme.dart';
import 'package:noramusic/designsystem/track_row.dart';
import 'package:noramusic/features/discover/presentation/mock_discover_data.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';
import 'package:noramusic/routing/route_pages.dart';

class PlaylistDetailPage extends ConsumerWidget {
  const PlaylistDetailPage({super.key, required this.playlistId});

  final String playlistId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ext = NoraThemeExtension.of(context);
    final playlist = MockDiscoverData.playlistById(playlistId) ??
        MockDiscoverData.chartById(playlistId)?.let(
          (chart) => MockPlaylist(
            id: chart.id,
            title: chart.name,
            description: '${chart.name}，每日更新。',
            coverGradient: chart.gradient,
            playCount: chart.id.endsWith('hot') ? '1.5亿' : '8900万',
            source: chart.id.split(':').first,
            trackIds: chart.trackIds,
            creator: '官方精选',
          ),
        );

    if (playlist == null) {
      return Scaffold(
        body: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: ext.backgroundGradient,
            ),
          ),
          child: SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 8, 18, 10),
                  child: _GlassBar(
                    title: '歌单',
                    onBack: () => routeBack(context, '/discover'),
                    onShare: () {},
                  ),
                ),
                const Expanded(
                  child: Center(child: Text('歌单不存在')),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final songs = MockDiscoverData.tracksByIds(playlist.trackIds);
    final isChart = MockDiscoverData.chartById(playlistId) != null;
    final collectionId = 'playlist:${playlist.id}';
    final faved = ref.watch(
      playerProvider.select((s) => s.savedCollections.contains(collectionId)),
    );

    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: ext.backgroundGradient,
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 8, 18, 10),
                child: _GlassBar(
                  title: isChart ? '排行榜' : '歌单',
                  onBack: () => routeBack(context, '/discover'),
                  onShare: () {},
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(18, 0, 18, 148),
                  children: [
                    _Hero(playlist: playlist, songCount: songs.length),
                    const SizedBox(height: 18),
                    _Actions(
                      songCount: songs.length,
                      faved: faved,
                      onPlayAll: () {
                        if (songs.isEmpty) return;
                        ref.read(playerProvider.notifier).playQueue(songs);
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('整单播放: ${playlist.title}')),
                        );
                      },
                      onFav: () {
                        ref
                            .read(playerProvider.notifier)
                            .toggleCollection(collectionId);
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(faved ? '已取消收藏' : '已收藏'),
                          ),
                        );
                      },
                      onShare: () {},
                      onDownload: () {},
                    ),
                    const SizedBox(height: 6),
                    if (songs.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 24),
                        child: Text(
                          '暂无曲目',
                          style: TextStyle(
                            fontSize: 13,
                            color: ext.textSecondary,
                          ),
                        ),
                      )
                    else
                      for (var i = 0; i < songs.length; i++)
                        TrackRow(
                          title: songs[i].title,
                          artist: songs[i].artist,
                          source: songs[i].source,
                          gradientColors: songs[i].coverGradient,
                          rank: i + 1,
                          duration: songs[i].durationText,
                          onTap: () => _play(context, ref, songs, i),
                          onMore: () {},
                        ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _play(
    BuildContext context,
    WidgetRef ref,
    List<MockTrack> songs,
    int index,
  ) {
    ref
        .read(playerProvider.notifier)
        .playQueue(songs, startTrack: songs[index]);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('正在播放: ${songs[index].title}')),
    );
  }
}

extension _Let<T> on T {
  R let<R>(R Function(T it) fn) => fn(this);
}

class _GlassBar extends StatelessWidget {
  const _GlassBar({
    required this.title,
    required this.onBack,
    required this.onShare,
  });

  final String title;
  final VoidCallback onBack;
  final VoidCallback onShare;

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    return Container(
      decoration: BoxDecoration(
        color: ext.surface.withValues(alpha: 0.7),
        borderRadius: NoraRadii.large,
        border: Border.all(color: ext.border),
      ),
      padding: const EdgeInsets.all(6),
      child: Row(
        children: [
          _CircleIconButton(
            icon: Icons.arrow_back,
            onTap: onBack,
            tooltip: '返回',
          ),
          Expanded(
            child: Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: ext.textPrimary,
              ),
            ),
          ),
          _CircleIconButton(icon: Icons.share, onTap: onShare),
        ],
      ),
    );
  }
}

class _CircleIconButton extends StatelessWidget {
  const _CircleIconButton({
    required this.icon,
    required this.onTap,
    this.tooltip,
  });

  final IconData icon;
  final VoidCallback onTap;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    final button = GestureDetector(
      onTap: onTap,
      child: Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(
          color: ext.surface,
          shape: BoxShape.circle,
          border: Border.all(color: ext.border),
        ),
        alignment: Alignment.center,
        child: Icon(icon, size: 18, color: ext.textPrimary),
      ),
    );
    final tip = tooltip;
    return tip == null ? button : Tooltip(message: tip, child: button);
  }
}

class _Hero extends StatelessWidget {
  const _Hero({required this.playlist, required this.songCount});

  final MockPlaylist playlist;
  final int songCount;

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final plat = playlist.source.isEmpty
        ? 'NovaMusic'
        : '${MockDiscoverData.sourceName(playlist.source)}音乐';
    final author =
        '$plat · ${playlist.creator?.isNotEmpty == true ? playlist.creator! : '官方精选'}';

    return Stack(
      clipBehavior: Clip.hardEdge,
      children: [
        Positioned.fill(
          child: ShaderMask(
            blendMode: BlendMode.dstIn,
            shaderCallback: (rect) => const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Colors.transparent, Colors.white, Colors.white, Colors.transparent],
              stops: [0, 0.12, 0.7, 1],
            ).createShader(rect),
            child: ShaderMask(
              blendMode: BlendMode.dstIn,
              shaderCallback: (rect) => const LinearGradient(
                colors: [Colors.transparent, Colors.white, Colors.white, Colors.transparent],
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
                        child: Container(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: playlist.coverGradient,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Container(
                    color: ext.backgroundGradient[0].withValues(
                      alpha: isDark ? 0.45 : 0.08,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 16),
            Row(
              children: [
                Container(
                  decoration: BoxDecoration(
                    borderRadius: NoraRadii.medium,
                    boxShadow: NoraColors.cardShadow,
                  ),
                  child: CoverImage(
                    semanticLabel: '${playlist.title} 封面',
                    size: 118,
                    gradientColors: playlist.coverGradient,
                    title: playlist.title,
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
                          color: ext.textPrimary,
                          height: 1.35,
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
                                colors: [ext.accent, ext.accentSecondary],
                              ),
                              shape: BoxShape.circle,
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              plat.characters.first,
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
                              author,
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
                            '$songCount 首',
                            style: TextStyle(
                              fontSize: 11,
                              color: ext.textSecondary,
                            ),
                          ),
                          _SourceTag(
                            playlist.source.isEmpty
                                ? '聚合'
                                : MockDiscoverData.sourceName(playlist.source),
                          ),
                          const NoraBadge('已收录', kind: NoraBadgeKind.ok),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Container(
              decoration: BoxDecoration(
                color: ext.surface.withValues(alpha: 0.7),
                borderRadius: NoraRadii.medium,
                border: Border.all(color: ext.border),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
              child: Text(
                playlist.description?.isNotEmpty == true
                    ? playlist.description!
                    : 'NovaMusic 灵感歌单。',
                style: TextStyle(
                  fontSize: 12.5,
                  color: ext.textSecondary,
                  height: 1.65,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _SourceTag extends StatelessWidget {
  const _SourceTag(this.text);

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

class _Actions extends StatelessWidget {
  const _Actions({
    required this.songCount,
    required this.faved,
    required this.onPlayAll,
    required this.onFav,
    required this.onShare,
    required this.onDownload,
  });

  final int songCount;
  final bool faved;
  final VoidCallback onPlayAll;
  final VoidCallback onFav;
  final VoidCallback onShare;
  final VoidCallback onDownload;

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    return Row(
      children: [
        Expanded(
          child: FilledButton.icon(
            onPressed: songCount == 0 ? null : onPlayAll,
            icon: const Icon(Icons.play_arrow, color: Colors.white),
            label: Text('播放全部 ($songCount)'),
          ),
        ),
        const SizedBox(width: 10),
        _ActionButton(
          icon: faved ? Icons.favorite : Icons.favorite_border,
          color: faved ? NoraColors.favPink : ext.textPrimary,
          onTap: onFav,
        ),
        const SizedBox(width: 10),
        _ActionButton(icon: Icons.share, onTap: onShare),
        const SizedBox(width: 10),
        _ActionButton(icon: Icons.download, onTap: onDownload),
      ],
    );
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.icon,
    required this.onTap,
    this.color,
  });

  final IconData icon;
  final VoidCallback onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: ext.surface,
          borderRadius: NoraRadii.medium,
          border: Border.all(color: ext.border),
        ),
        alignment: Alignment.center,
        child: Icon(icon, size: 19, color: color ?? ext.textPrimary),
      ),
    );
  }
}
