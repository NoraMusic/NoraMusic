import 'package:flutter/material.dart';

import '../../core/router.dart';
import '../../data/mock_data.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../../theme/tokens.dart';
import '../../widgets/app_svg.dart';
import '../../widgets/common.dart';
import '../../widgets/cover.dart';
import '../../widgets/toast.dart';
import '../sheets/sheet_registry.dart';
import '../together/d_widgets.dart';

class ArtistScreen extends StatefulWidget {
  const ArtistScreen({super.key});

  @override
  State<ArtistScreen> createState() => _ArtistScreenState();
}

class _ArtistScreenState extends State<ArtistScreen> {
  @override
  Widget build(BuildContext context) {
    final artistName = router.arguments as String? ?? ARTIST_NAME;
    final songs = allSongs.where((s) => s.artist == artistName).toList();
    final albums = albumsForArtist(artistName);
    final followed = appState.followedArtists.contains(artistName);
    final fans = artistName == ARTIST_NAME ? ARTIST_FANS : '—';
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 190),
      children: [
        SubPageTop(
          '歌手',
          trailing: IconBtn(
            icon: AppSvg(
              '<circle cx="18" cy="5" r="3"/><circle cx="6" cy="12" r="3"/><circle cx="18" cy="19" r="3"/><path d="M8.6 10.5l6.8-4M8.6 13.5l6.8 4"/>',
              size: 18,
              color: C.text,
            ),
            onTap: () => openSheet(context, 'share-menu'),
          ),
        ),
        NoticeBar(
          warn: true,
          margin: const EdgeInsets.only(bottom: 18),
          icon: AppSvg(
            '<circle cx="12" cy="12" r="9"/><path d="M12 8v5M12 16.5h.01"/>',
            size: 15,
            color: C.warn,
          ),
          children: [
            Expanded(
              child: Text('歌手页为近似匹配结果,数据以各平台为准', style: ts(12, color: C.text2)),
            ),
            const AppBadge('开发中', kind: 'dev'),
          ],
        ),
        RiseIn(
          index: 0,
          child: Column(
            children: [
              Container(
                width: 92,
                height: 92,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(0xFF3B82F6), Color(0xFF1E3A8A)],
                  ),
                  shape: BoxShape.circle,
                  boxShadow: C.shadow,
                ),
                alignment: Alignment.center,
                child: Text(
                  artistName.characters.first,
                  style: ts(38, w: FontWeight.w800, color: Colors.white),
                ),
              ),
              const SizedBox(height: 14),
              Text(artistName, style: ts(22, w: FontWeight.w800)),
              const SizedBox(height: 5),
              Text('$fans 粉丝 · 华语流行', style: numTs(12, color: C.text2)),
              const SizedBox(height: 16),
              AppButton(
                followed ? '已关注' : '+ 关注',
                ghost: followed,
                fontSize: 13,
                padding: const EdgeInsets.symmetric(
                  horizontal: 26,
                  vertical: 9,
                ),
                onTap: () => setState(() {
                  appState.toggleFollow(artistName);
                  toast(!followed ? '已关注 $artistName' : '已取消关注');
                }),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        const SectionTitle('热门歌曲'),
        const SizedBox(height: 6),
        if (songs.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 44, horizontal: 12),
            child: Text(
              '暂无该歌手的歌曲',
              textAlign: TextAlign.center,
              style: ts(13, color: C.text2),
            ),
          )
        else
          for (var i = 0; i < songs.length; i++)
            RiseIn(
              index: i + 1,
              child: SongRow(
                song: songs[i],
                onTap: () {
                  appState.playQueue(
                    songs,
                    contextId: 'artist:$artistName',
                    contextTitle: artistName,
                    startIndex: i,
                  );
                  toast('正在播放:${songs[i].title}');
                },
              ),
            ),
        const SizedBox(height: 24),
        const SectionTitle('专辑'),
        const SizedBox(height: 12),
        SizedBox(
          height: 176,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.all(2),
            children: [for (final a in albums) _albumCard(a)],
          ),
        ),
      ],
    );
  }

  Widget _albumCard(AlbumInfo a) {
    return Padding(
      padding: const EdgeInsets.only(right: 12),
      child: Pressable(
        onTap: () {
          go('album', arguments: a);
        },
        child: SizedBox(
          width: 120,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CoverArt(
                colors: a.cover,
                title: a.name,
                size: 120,
                radius: kRadiusM,
                fontSize: 30,
              ),
              const SizedBox(height: 8),
              Text(
                a.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: ts(12.5, w: FontWeight.w600),
              ),
              const SizedBox(height: 2),
              Text(
                a.year > 0 ? '${a.year}' : '—',
                style: numTs(11, color: C.text2),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
