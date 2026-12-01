import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/designsystem/glass/nora_glass_app_bar.dart';
import 'package:noramusic/designsystem/nora_backdrop.dart';
import 'package:noramusic/designsystem/nora_buttons.dart';
import 'package:noramusic/designsystem/skeleton/nora_skeleton.dart';
import 'package:noramusic/designsystem/glass/glass_card.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/catalog_entities.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/features/catalog/application/catalog_detail.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';
import 'package:noramusic/routing/route_pages.dart';
import 'package:noramusic/theme/tokens/catalog_layout_tokens.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// 专辑详情页：展示专辑信息、歌曲列表，支持保存专辑、播放全部与分页加载更多。
class AlbumPage extends ConsumerWidget {
  /// 构造专辑页；albumId 为专辑的 SongKey 唯一标识。
  const AlbumPage({super.key, required this.albumId});
  /// 专辑唯一标识，由路由参数传入，需可解析为 SongKey。
  final String albumId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final key = _key(albumId);
    if (key == null) return _error(context, tokens, '专辑标识无效');
    final state = ref.watch(catalogDetailProvider((key: key, pageSize: 30)));
    final album = state.entity is Album ? state.entity! as Album : null;
    return Scaffold(
      body: NoraPageBackdrop(
        child: ImmersiveGlassAppBar(
          header: _toolbar(context),
          bodyBuilder: (topPadding) => SafeArea(
            top: false,
            child: RefreshIndicator(
              edgeOffset: topPadding,
              onRefresh: () => ref
                  .read(
                    catalogDetailProvider((key: key, pageSize: 30)).notifier,
                  )
                  .refresh(),
              child: CustomScrollView(
                slivers: [
                  SliverToBoxAdapter(child: SizedBox(height: topPadding)),
                  NoraSkeletonTransition.sliver(
                    loading: state.loading && !state.hasContent,
                    skeleton: const SliverToBoxAdapter(
                      child: DetailHeaderSkeleton(
                        layout: DetailSkeletonLayout.album,
                      ),
                    ),
                    child: state.error != null && !state.hasContent
                        ? SliverFillRemaining(
                            child: _empty(
                              tokens,
                              state.error!.message,
                              Icons.error_outline,
                            ),
                          )
                        : SliverMainAxisGroup(
                            slivers: [
                              SliverToBoxAdapter(
                                child: _info(
                                  context,
                                  ref,
                                  tokens,
                                  album,
                                  state.tracks,
                                ),
                              ),
                              SliverToBoxAdapter(
                                child: Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    20,
                                    28,
                                    20,
                                    12,
                                  ),
                                  child: Text(
                                    '歌曲列表',
                                    style: TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.w700,
                                      color: tokens.colors.textPrimary,
                                    ),
                                  ),
                                ),
                              ),
                              if (state.tracks.isEmpty)
                                SliverFillRemaining(
                                  child: _empty(
                                    tokens,
                                    '暂无歌曲',
                                    Icons.music_off,
                                  ),
                                )
                              else
                                SliverPadding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 20,
                                  ),
                                  sliver: SliverList.builder(
                                    itemCount: state.tracks.length,
                                    itemBuilder: (context, index) => _TrackTile(
                                      track: state.tracks[index],
                                      index: index + 1,
                                      onTap: () => ref
                                          .read(playerProvider.notifier)
                                          .playCatalogQueue(
                                            state.tracks,
                                            startTrack: state.tracks[index],
                                          ),
                                    ),
                                  ),
                                ),
                              if (state.pageInfo?.hasMore == true)
                                SliverToBoxAdapter(
                                  child: Padding(
                                    padding: const EdgeInsets.all(20),
                                    child: OutlinedButton(
                                      onPressed: state.loadingMore
                                          ? null
                                          : () => ref
                                                .read(
                                                  catalogDetailProvider((
                                                    key: key,
                                                    pageSize: 30,
                                                  )).notifier,
                                                )
                                                .loadMore(),
                                      child: Text(
                                        state.loadingMore ? '加载中…' : '加载更多',
                                      ),
                                    ),
                                  ),
                                ),
                              const SliverToBoxAdapter(
                                child: SizedBox(height: 120),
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

  /// 把专辑 SongKey 解析为目录实体键；解析失败返回 null，由页面展示错误态。
  static CatalogEntityKey? _key(String value) {
    try {
      final parsed = SongKey.parse(value);
      return CatalogEntityKey(
        source: parsed.sourceCode,
        remoteId: parsed.remoteSongId,
        kind: CatalogEntityKind.album,
      );
    } catch (_) {
      return null;
    }
  }

  /// 专辑信息卡片：封面占位、标题、首个艺术家、保存专辑与播放全部入口。
  Widget _info(
    BuildContext context,
    WidgetRef ref,
    NoraThemeTokens tokens,
    Album? album,
    List<Track> tracks,
  ) {
    if (album == null) return const SizedBox.shrink();
    final collectionId = 'album:${album.id}';
    final saved = ref.watch(
      playerProvider.select(
        (state) => state.savedCollections.contains(collectionId),
      ),
    );
    final artist = album.artists.firstOrNull;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
      child: GlassCard(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              Container(
                width: NoraCatalogLayoutTokens.albumCoverSize,
                height: NoraCatalogLayoutTokens.albumCoverSize,
                decoration: BoxDecoration(
                  color: tokens.colors.accent,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: const Icon(Icons.album, size: 64, color: Colors.white),
              ),
              const SizedBox(height: 16),
              Text(
                album.title,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: tokens.colors.textPrimary,
                ),
              ),
              if (artist != null) ...[
                const SizedBox(height: 6),
                Text(
                  artist.name,
                  style: TextStyle(color: tokens.colors.textSecondary),
                ),
              ],
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: NoraSecondaryButton(
                      onPressed: () => ref
                          .read(playerProvider.notifier)
                          .toggleCollection(collectionId),
                      icon: saved ? Icons.bookmark : Icons.bookmark_border,
                      label: saved ? '已保存' : '保存',
                      fullWidth: true,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: NoraPrimaryButton(
                      onPressed: tracks.isEmpty
                          ? null
                          : () => ref
                                .read(playerProvider.notifier)
                                .playCatalogQueue(tracks),
                      icon: Icons.play_arrow,
                      label: '播放全部',
                      fullWidth: true,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _toolbar(BuildContext context) => NoraGlassToolbar(
    title: '专辑',
    onBack: () => routeBack(context, '/discover'),
  );

  /// 标识无效等致命错误时的整页错误视图（含导航栏）。
  Widget _error(BuildContext context, NoraThemeTokens tokens, String message) =>
      Scaffold(
        body: NoraPageBackdrop(
          child: ImmersiveGlassAppBar(
            header: _toolbar(context),
            bodyBuilder: (topPadding) => Padding(
              padding: EdgeInsets.only(top: topPadding),
              child: _empty(tokens, message, Icons.error_outline),
            ),
          ),
        ),
      );
  /// 内容区居中的空态/错误占位（图标 + 文案）。
  Widget _empty(NoraThemeTokens tokens, String message, IconData icon) =>
      Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 48, color: tokens.colors.textSecondary),
            const SizedBox(height: 12),
            Text(message, style: TextStyle(color: tokens.colors.textSecondary)),
          ],
        ),
      );
}

/// 专辑歌曲列表行：展示序号、标题、艺术家与时长，点击从该曲开始播放队列。
class _TrackTile extends StatelessWidget {
  const _TrackTile({
    required this.track,
    required this.index,
    required this.onTap,
  });
  final Track track;
  final int index;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final duration = track.duration ?? Duration.zero;
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        onTap: onTap,
        leading: CircleAvatar(
          radius: 16,
          backgroundColor: tokens.colors.accent,
          child: Text('$index', style: const TextStyle(color: Colors.white)),
        ),
        title: Text(track.title, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text(
          track.artists.map((item) => item.name).join(' / '),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        trailing: Text(
          '${duration.inMinutes}:${(duration.inSeconds % 60).toString().padLeft(2, '0')}',
        ),
      ),
    );
  }
}
