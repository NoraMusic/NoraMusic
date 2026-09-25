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

class ArtistPage extends ConsumerWidget {
  const ArtistPage({super.key, required this.artistId});

  final String artistId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ext = NoraThemeExtension.of(context);
    final artist = MockDiscoverData.artistById(artistId);
    if (artist == null) {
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
                    title: '歌手',
                    onShare: () {},
                    onBack: () => routeBack(context, '/discover'),
                  ),
                ),
                const Expanded(
                  child: Center(child: Text('歌手不存在')),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final songs = MockDiscoverData.tracksByIds(artist.trackIds);
    final albums = MockDiscoverData.albumsByArtist(artist.name);
    final followed = ref.watch(
      playerProvider.select((s) => s.followedArtists.contains(artist.name)),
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
                title: '歌手',
                onShare: () {},
                onBack: () => routeBack(context, '/discover'),
              ),
              _NoticeBar(
                text: '歌手页为近似匹配结果，数据以各平台为准',
                trailing: const NoraBadge('开发中', kind: NoraBadgeKind.dev),
              ),
              const SizedBox(height: 18),
              Column(
                children: [
                  Container(
                    width: 92,
                    height: 92,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: songs.firstOrNull?.coverGradient ??
                            [ext.accent, ext.accentSecondary],
                      ),
                      shape: BoxShape.circle,
                      boxShadow: NoraColors.cardShadow,
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      artist.firstChar,
                      style: const TextStyle(
                        fontSize: 38,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    artist.name,
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      color: ext.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    '${artist.fans} 粉丝 · ${artist.genre}',
                    style: TextStyle(fontSize: 12, color: ext.textSecondary),
                  ),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: () {
                      ref
                          .read(playerProvider.notifier)
                          .toggleFollow(artist.name);
                    },
                    style: FilledButton.styleFrom(
                      backgroundColor:
                          followed ? ext.surfaceVariant : ext.accent,
                      foregroundColor:
                          followed ? ext.textSecondary : Colors.white,
                    ),
                    child: Text(followed ? '已关注' : '+ 关注'),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              const SectionTitle('热门歌曲'),
              const SizedBox(height: 6),
              if (songs.isEmpty)
                Padding(
                  padding:
                      const EdgeInsets.symmetric(vertical: 44, horizontal: 12),
                  child: Text(
                    '暂无该歌手的歌曲',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 13, color: ext.textSecondary),
                  ),
                )
              else
                for (var i = 0; i < songs.length; i++)
                  TrackRow(
                    title: songs[i].title,
                    artist: songs[i].artist,
                    source: songs[i].source,
                    gradientColors: songs[i].coverGradient,
                    duration: songs[i].durationText,
                    onTap: () => _play(context, ref, songs, i),
                  ),
              const SizedBox(height: 24),
              const SectionTitle('专辑'),
              const SizedBox(height: 12),
              SizedBox(
                height: 176,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.all(2),
                  children: [
                    for (final album in albums)
                      _AlbumCard(
                        album: album,
                        onTap: () =>
                            context.push('/album/${Uri.encodeComponent(album.id)}'),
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
    ref.read(playerProvider.notifier).playQueue(songs, startTrack: songs[index]);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('正在播放: ${songs[index].title}')),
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
          _CircleIconButton(
            icon: Icons.share,
            onTap: onShare,
          ),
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

class _NoticeBar extends StatelessWidget {
  const _NoticeBar({required this.text, this.trailing});

  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    return Container(
      margin: const EdgeInsets.only(bottom: 18),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: ext.warning.withValues(alpha: 0.12),
        borderRadius: NoraRadii.medium,
        border: Border.all(color: ext.warning.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          Icon(Icons.info_outline, size: 15, color: ext.warning),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(fontSize: 12, color: ext.textSecondary),
            ),
          ),
          if (trailing != null) ?trailing,
        ],
      ),
    );
  }
}

class _AlbumCard extends StatelessWidget {
  const _AlbumCard({required this.album, required this.onTap});

  final MockAlbum album;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    return Padding(
      padding: const EdgeInsets.only(right: 12),
      child: GestureDetector(
        onTap: onTap,
        child: SizedBox(
          width: 120,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CoverImage(
                semanticLabel: '${album.title} 封面',
                size: 120,
                gradientColors: album.coverGradient,
                title: album.title,
                borderRadius: NoraRadii.medium,
              ),
              const SizedBox(height: 8),
              Text(
                album.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: ext.textPrimary,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                album.year > 0 ? '${album.year}' : '—',
                style: TextStyle(fontSize: 11, color: ext.textSecondary),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
