import 'package:flutter/material.dart';

import '../../core/router.dart';
import '../../data/mock_data.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../../theme/tokens.dart';
import '../../widgets/app_svg.dart';
import '../../widgets/common.dart';
import '../../widgets/cover.dart';
import '../../widgets/icons.dart';
import '../../widgets/toast.dart';
import '../sheets/sheet_registry.dart';

const _albHeartPath =
    'M12 21.35l-1.45-1.32C5.4 15.36 2 12.28 2 8.5 2 5.42 4.42 3 7.5 3c1.74 0 3.41.81 4.5 2.09C13.09 3.81 14.76 3 16.5 3 19.58 3 22 5.42 22 8.5c0 3.78-3.4 6.86-8.55 11.54L12 21.35z';

class AlbumScreen extends StatefulWidget {
  const AlbumScreen({super.key});

  @override
  State<AlbumScreen> createState() => _AlbumScreenState();
}

class _AlbumScreenState extends State<AlbumScreen> {
  @override
  Widget build(BuildContext context) {
    final album = router.arguments as AlbumInfo? ?? ARTIST_ALBUMS.first;
    final name = album.name;
    final artist = album.artist;
    final year = album.year;
    final cover = album.cover;
    final tracks = albumTracks(album);
    final source = album.source;
    final collectionId = 'album:${album.id}';
    final faved = appState.savedCollections.containsKey(collectionId);
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 190),
      children: [
        SubPageTop(
          '专辑',
          trailing: IconBtn(
            icon: AppSvg(
              '<circle cx="18" cy="5" r="3"/><circle cx="6" cy="12" r="3"/><circle cx="18" cy="19" r="3"/><path d="M8.6 10.5l6.8-4M8.6 13.5l6.8 4"/>',
              size: 18,
              color: C.text,
            ),
            onTap: () => openSheet(context, 'share-menu'),
          ),
        ),
        RiseIn(
          index: 0,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(kRadiusM),
                  boxShadow: C.shadow,
                ),
                child: CoverArt(
                  colors: cover,
                  title: name,
                  size: 132,
                  radius: kRadiusM,
                  fontSize: 42,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: ts(20, w: FontWeight.w800),
                    ),
                    const SizedBox(height: 7),
                    Pressable(
                      onTap: () {
                        go('artist', arguments: artist);
                      },
                      child: Text('$artist ›', style: ts(13, color: C.text2)),
                    ),
                    const SizedBox(height: 7),
                    Text(
                      '${year > 0 ? '$year 年 · ' : ''}${tracks.length} 首曲目',
                      style: numTs(13, color: C.text2),
                    ),
                    const SizedBox(height: 7),
                    _srcTag(
                      source.isEmpty ? '聚合' : (SRC_NAMES[source] ?? source),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        RiseIn(
          index: 1,
          child: Row(
            children: [
              Expanded(
                child: AppButton(
                  '播放全部',
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  icon: const AppSvg(
                    '<path d="${AppIconPaths.play}"/>',
                    size: 15,
                    color: Colors.white,
                    filled: true,
                  ),
                  onTap: () {
                    if (tracks.isEmpty) {
                      toast('暂无可播放曲目');
                      return;
                    }
                    appState.playQueue(
                      tracks,
                      contextId: collectionId,
                      contextTitle: name,
                    );
                    toast('整单播放:$name');
                  },
                ),
              ),
              const SizedBox(width: 10),
              Pressable(
                onTap: () => setState(() {
                  appState.toggleCollection(
                    Playlist(
                      id: collectionId,
                      name: name,
                      creator: artist,
                      src: source,
                      cover: cover,
                      songIds: tracks.map((s) => s.id).toList(),
                    ),
                  );
                  toast(faved ? '已取消收藏' : '已收藏');
                }),
                child: Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: C.surface,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: C.surfaceBorder),
                  ),
                  alignment: Alignment.center,
                  child: AppSvg(
                    '<path d="$_albHeartPath"/>',
                    size: 19,
                    color: faved ? AppColors.favPink : C.text,
                    filled: faved,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        const SectionTitle('曲目列表'),
        const SizedBox(height: 6),
        if (tracks.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: Text('暂无曲目', style: ts(13, color: C.text2)),
          ),
        for (var i = 0; i < tracks.length; i++)
          RiseIn(
            index: i + 2,
            child: _TrackRow(
              index: i + 1,
              song: tracks[i],
              tracks: tracks,
              contextId: collectionId,
              contextTitle: name,
            ),
          ),
      ],
    );
  }
}

class _TrackRow extends StatelessWidget {
  final int index;
  final Song song;
  final List<Song> tracks;
  final String contextId;
  final String contextTitle;

  const _TrackRow({
    required this.index,
    required this.song,
    required this.tracks,
    required this.contextId,
    required this.contextTitle,
  });

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: () {
        appState.playQueue(
          tracks,
          contextId: contextId,
          contextTitle: contextTitle,
          startIndex: index - 1,
        );
        toast('正在播放:${song.title}');
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 9),
        child: Row(
          children: [
            SizedBox(
              width: 26,
              child: Text(
                index.toString().padLeft(2, '0'),
                textAlign: TextAlign.center,
                style: numTs(14, w: FontWeight.w800, color: C.text2),
              ),
            ),
            CoverArt(song: song, size: 44, fontSize: 17),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    song.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: ts(15, w: FontWeight.w600),
                  ),
                  const SizedBox(height: 3),
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          song.artist,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: ts(12, color: C.text2),
                        ),
                      ),
                      const SizedBox(width: 4),
                      _srcTag(SRC_NAMES[song.source] ?? song.source),
                    ],
                  ),
                ],
              ),
            ),
            Text(song.durationText, style: numTs(12, color: C.text2)),
          ],
        ),
      ),
    );
  }
}

Widget _srcTag(String text) {
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
    decoration: BoxDecoration(
      color: C.surface2,
      borderRadius: BorderRadius.circular(6),
    ),
    child: Text(text, style: ts(10, color: C.text2)),
  );
}
