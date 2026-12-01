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

/// 艺术家详情页：展示艺术家简介、热门歌曲，支持关注、播放全部与分页加载更多。
class ArtistPage extends ConsumerWidget {
  /// 构造艺术家页；artistId 为艺术家的 SongKey 唯一标识。
  const ArtistPage({super.key, required this.artistId});

  /// 艺术家唯一标识，由路由参数传入，需可解析为 SongKey。
  final String artistId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final key = _key(artistId, CatalogEntityKind.artist);
    if (key == null) return _error(context, tokens, '歌手标识无效');
    final state = ref.watch(catalogDetailProvider((key: key, pageSize: 30)));
    final artist = state.entity is Artist ? state.entity! as Artist : null;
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
                        layout: DetailSkeletonLayout.artist,
                      ),
                    ),
                    child: state.error != null && !state.hasContent
                        ? SliverFillRemaining(
                            child: _errorBody(tokens, state.error!.message),
                          )
                        : SliverMainAxisGroup(
                            slivers: [
                              SliverToBoxAdapter(
                                child: _profile(
                                  context,
                                  ref,
                                  tokens,
                                  artist,
                                  state.tracks,
                                ),
                              ),
                              SliverToBoxAdapter(
                                child: _sectionTitle(tokens, '热门歌曲'),
                              ),
                              if (state.tracks.isEmpty)
                                SliverFillRemaining(
                                  child: _emptyBody(tokens, '暂无该歌手的歌曲'),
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

  /// 把艺术家 SongKey 解析为指定类型的目录实体键；解析失败返回 null，由页面展示错误态。
  static CatalogEntityKey? _key(String value, CatalogEntityKind kind) {
    try {
      final parsed = SongKey.parse(value);
      return CatalogEntityKey(
        source: parsed.sourceCode,
        remoteId: parsed.remoteSongId,
        kind: kind,
      );
    } catch (_) {
      return null;
    }
  }

  /// 艺术家简介卡片：首字母头像、名称、简介、关注按钮与播放全部入口。
  Widget _profile(
    BuildContext context,
    WidgetRef ref,
    NoraThemeTokens tokens,
    Artist? artist,
    List<Track> tracks,
  ) {
    if (artist == null) return const SizedBox.shrink();
    final followed = ref.watch(
      playerProvider.select((s) => s.followedArtists.contains(artist.name)),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
      child: GlassCard(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              CircleAvatar(
                radius: NoraCatalogLayoutTokens.artistAvatarSize / 2,
                backgroundColor: tokens.colors.accent,
                child: Text(
                  artist.name.characters.first,
                  style: const TextStyle(fontSize: 36, color: Colors.white),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                artist.name,
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  color: tokens.colors.textPrimary,
                ),
              ),
              if (artist.description?.isNotEmpty == true) ...[
                const SizedBox(height: 8),
                Text(
                  artist.description!,
                  textAlign: TextAlign.center,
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
                          .toggleFollow(artist.name),
                      icon: followed
                          ? Icons.person_remove_outlined
                          : Icons.person_add_outlined,
                      label: followed ? '已关注' : '关注',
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
    title: '歌手',
    onBack: () => routeBack(context, '/discover'),
  );

  /// 区块标题（如「热门歌曲」）。
  Widget _sectionTitle(NoraThemeTokens tokens, String title) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 28, 20, 12),
    child: Text(
      title,
      style: TextStyle(
        fontSize: 18,
        fontWeight: FontWeight.w700,
        color: tokens.colors.textPrimary,
      ),
    ),
  );

  /// 标识无效等致命错误时的整页错误视图（含导航栏）。
  Widget _error(BuildContext context, NoraThemeTokens tokens, String message) =>
      Scaffold(
        body: NoraPageBackdrop(
          child: ImmersiveGlassAppBar(
            header: _toolbar(context),
            bodyBuilder: (topPadding) => Padding(
              padding: EdgeInsets.only(top: topPadding),
              child: _errorBody(tokens, message),
            ),
          ),
        ),
      );

  /// 页内错误占位体（错误图标 + 文案）。
  Widget _errorBody(NoraThemeTokens tokens, String message) =>
      _emptyBody(tokens, message, icon: Icons.error_outline);

  /// 居中空态占位体，可自定义提示图标。
  Widget _emptyBody(
    NoraThemeTokens tokens,
    String message, {
    IconData icon = Icons.music_off,
  }) => Center(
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

/// 热门歌曲列表行：展示序号、标题、艺术家与时长，点击从该曲开始播放队列。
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
