import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/designsystem/cover_image.dart';
import 'package:noramusic/designsystem/nora_components.dart';
import 'package:noramusic/designsystem/nora_theme.dart';
import 'package:noramusic/designsystem/track_row.dart';
import 'package:noramusic/features/discover/presentation/mock_discover_data.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';
import 'package:noramusic/routing/route_pages.dart';

class AlbumPage extends ConsumerWidget {
  const AlbumPage({super.key, required this.albumId});

  final String albumId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ext = NoraThemeExtension.of(context);
    final album = MockDiscoverData.albumById(albumId);
    if (album == null) {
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
                  child: _SubPageTop(
                    title: '专辑',
                    onBack: () => routeBack(context, '/discover'),
                    onShare: () {},
                  ),
                ),
                const Expanded(
                  child: Center(child: Text('专辑不存在')),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final tracks = MockDiscoverData.tracksByIds(album.trackIds);
    final collectionId = 'album:${album.id}';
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
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 148),
            children: [
              _SubPageTop(
                title: '专辑',
                onBack: () => routeBack(context, '/discover'),
                onShare: () {},
              ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Container(
                    decoration: BoxDecoration(
                      borderRadius: NoraRadii.medium,
                      boxShadow: NoraColors.cardShadow,
                    ),
                    child: CoverImage(
                      semanticLabel: '${album.title} 封面',
                      size: 132,
                      gradientColors: album.coverGradient,
                      title: album.title,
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
                          album.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                            color: ext.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 7),
                        GestureDetector(
                          onTap: () {
                            final artist = MockDiscoverData.artists
                                .firstWhere((a) => a.name == album.artist);
                            context.push(
                              '/artist/${Uri.encodeComponent(artist.id)}',
                            );
                          },
                          child: Text(
                            '${album.artist} ›',
                            style: TextStyle(
                              fontSize: 13,
                              color: ext.textSecondary,
                            ),
                          ),
                        ),
                        const SizedBox(height: 7),
                        Text(
                          '${album.year > 0 ? '${album.year} 年 · ' : ''}${tracks.length} 首曲目',
                          style: TextStyle(
                            fontSize: 13,
                            color: ext.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 7),
                        _SourceTag(
                          album.source.isEmpty
                              ? '聚合'
                              : MockDiscoverData.sourceName(album.source),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: tracks.isEmpty
                          ? null
                          : () {
                              ref
                                  .read(playerProvider.notifier)
                                  .playQueue(tracks);
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text('整单播放: ${album.title}')),
                              );
                            },
                      icon: const Icon(Icons.play_arrow, color: Colors.white),
                      label: Text('播放全部 (${tracks.length})'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  _ActionButton(
                    icon: faved ? Icons.favorite : Icons.favorite_border,
                    color: faved ? NoraColors.favPink : ext.textPrimary,
                    onTap: () {
                      ref
                          .read(playerProvider.notifier)
                          .toggleCollection(collectionId);
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(faved ? '已取消收藏' : '已收藏'),
                        ),
                      );
                    },
                  ),
                  const SizedBox(width: 10),
                  _ActionButton(
                    icon: Icons.share,
                    onTap: () {},
                  ),
                ],
              ),
              const SizedBox(height: 24),
              const SectionTitle('曲目列表'),
              const SizedBox(height: 6),
              if (tracks.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  child: Text(
                    '暂无曲目',
                    style: TextStyle(fontSize: 13, color: ext.textSecondary),
                  ),
                )
              else
                for (var i = 0; i < tracks.length; i++)
                  TrackRow(
                    title: tracks[i].title,
                    artist: tracks[i].artist,
                    source: tracks[i].source,
                    gradientColors: tracks[i].coverGradient,
                    rank: i + 1,
                    duration: tracks[i].durationText,
                    onTap: () => _play(context, ref, tracks, i),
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
    List<MockTrack> tracks,
    int index,
  ) {
    ref
        .read(playerProvider.notifier)
        .playQueue(tracks, startTrack: tracks[index]);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('正在播放: ${tracks[index].title}')),
    );
  }
}

class _SubPageTop extends StatelessWidget {
  const _SubPageTop({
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
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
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
