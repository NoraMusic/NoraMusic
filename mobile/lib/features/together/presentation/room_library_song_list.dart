import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/features/library/presentation/library_page.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';
import 'package:noramusic/features/catalog/presentation/catalog_artwork.dart';
import 'package:noramusic/designsystem/cover_image.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// 房间点歌的个人曲库入口；只通过 provider 读取收藏和歌单。
class RoomLibrarySongList extends ConsumerStatefulWidget {
  const RoomLibrarySongList({
    super.key,
    required this.favorites,
    required this.query,
    required this.trackBuilder,
    required this.onResetQuery,
  });

  final bool favorites;
  final String query;
  final Widget Function(Track) trackBuilder;
  final VoidCallback onResetQuery;

  @override
  ConsumerState<RoomLibrarySongList> createState() =>
      _RoomLibrarySongListState();
}

class _RoomLibrarySongListState extends ConsumerState<RoomLibrarySongList> {
  String? playlistId;

  bool _matches(Track track, String query) =>
      track.title.toLowerCase().contains(query) ||
      track.artists.any((artist) => artist.name.toLowerCase().contains(query));

  Widget _empty(String message) {
    final tokens = NoraTokens.of(context);
    return Center(
      child: Padding(
        padding: tokens.space.pageInsets,
        child: Text(
          message,
          textAlign: TextAlign.center,
          style: tokens.typo.caption.copyWith(
            color: tokens.colors.textSecondary,
          ),
        ),
      ),
    );
  }

  Widget _tracks(List<Track> tracks, String emptyMessage) {
    final query = widget.query.trim().toLowerCase();
    final filtered = tracks.where((track) => _matches(track, query)).toList();
    if (filtered.isEmpty) {
      return _empty(query.isEmpty ? emptyMessage : '没有找到匹配的歌曲');
    }
    return ListView.builder(
      key: ValueKey(
        'room-library-${widget.favorites ? 'favorites' : playlistId}',
      ),
      itemCount: filtered.length,
      itemBuilder: (_, index) => widget.trackBuilder(filtered[index]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = NoraTokens.of(context);
    if (widget.favorites) {
      final player = ref.watch(playerProvider);
      return _tracks([
        for (final key in player.favorites) ?player.favoriteCatalogTracks[key],
      ], '还没有收藏歌曲，收藏后可在这里快速点歌');
    }

    ref.watch(libraryProvider);
    final playlists = ref.read(libraryProvider.notifier).playlists;
    final selected = playlists
        .where((playlist) => playlist.id == playlistId)
        .firstOrNull;
    if (selected != null) {
      return Column(
        children: [
          ListTile(
            leading: Icon(Icons.arrow_back, color: tokens.colors.textSecondary),
            title: Text(selected.title, style: tokens.typo.bodyStrong),
            subtitle: const Text('返回我的歌单'),
            onTap: () {
              widget.onResetQuery();
              setState(() => playlistId = null);
            },
          ),
          Expanded(child: _tracks(selected.tracks, '这个歌单还没有歌曲')),
        ],
      );
    }

    final query = widget.query.trim().toLowerCase();
    final filtered = playlists
        .where(
          (playlist) =>
              playlist.title.toLowerCase().contains(query) ||
              playlist.tracks.any((track) => _matches(track, query)),
        )
        .toList();
    if (filtered.isEmpty) {
      return _empty(query.isEmpty ? '还没有歌单，创建或收藏歌单后可在这里点歌' : '没有找到匹配的歌单');
    }
    return ListView.builder(
      itemCount: filtered.length,
      itemBuilder: (_, index) {
        final playlist = filtered[index];
        return ListTile(
          contentPadding: tokens.space.pageInsets,
          leading: CoverImage(
            semanticLabel: '${playlist.title} 封面',
            image: playlist.coverUrl == null
                ? null
                : catalogCover(
                    ref,
                    playlist.coverUrl!,
                    playlist.platform == null
                        ? null
                        : SourceCode(playlist.platform!),
                  ),
            size: tokens.heights.touchTarget,
            shimmerWhileLoading: true,
          ),
          title: Text(playlist.title, style: tokens.typo.bodyStrong),
          subtitle: Text(
            '${playlist.tracks.length} 首歌曲',
            style: tokens.typo.caption,
          ),
          trailing: const Icon(Icons.chevron_right),
          onTap: () {
            if (playlist.title.toLowerCase().contains(query)) {
              widget.onResetQuery();
            }
            setState(() => playlistId = playlist.id);
          },
        );
      },
    );
  }
}
