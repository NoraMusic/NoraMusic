import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/designsystem/cover_image.dart';
import 'package:noramusic/features/library/application/track_download_service.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';
import 'package:noramusic/designsystem/glass/glass_card.dart';
import 'package:noramusic/designsystem/nora_anchored_menu.dart';
import 'package:noramusic/designsystem/nora_sheet.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/features/library/presentation/library_page.dart';
import 'package:noramusic/features/library/application/library_persistence.dart';
import 'package:noramusic/features/library/presentation/download_quality_dialog.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';

/// 弹出曲目操作菜单：传入 [anchorContext] 时在触发按钮旁就近弹出，
/// 未传入时回退为底部弹层（加入歌单、下一首播放、加入队列、下载）。
Future<void> showCatalogTrackActions(
  BuildContext context,
  Track track, {
  BuildContext? anchorContext,
}) {
  if (anchorContext != null) {
    return showNoraAnchoredMenu<void>(
      context,
      anchorContext: anchorContext,
      width: 176,
      horizontalAlign: Alignment.centerRight,
      builder: (menuContext) => _AnchoredCatalogTrackActions(
        pageContext: context,
        menuContext: menuContext,
        anchorContext: anchorContext,
        track: track,
      ),
    );
  }
  return showNoraSheet(
    context,
    child: CatalogTrackActions(track: track),
  );
}

class _AnchoredCatalogTrackActions extends ConsumerWidget {
  const _AnchoredCatalogTrackActions({
    required this.pageContext,
    required this.menuContext,
    required this.anchorContext,
    required this.track,
  });

  final BuildContext pageContext;
  final BuildContext menuContext;
  final BuildContext anchorContext;
  final Track track;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = NoraThemeTokens.of(context);
    final iconColor = tokens.colors.textPrimary;
    final iconSize = tokens.heights.iconMd;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        NoraAnchoredMenuItem(
          leading: Icon(
            Icons.playlist_add_rounded,
            size: iconSize,
            color: iconColor,
          ),
          title: '加入歌单',
          onTap: () {
            Navigator.of(menuContext).pop();
            if (!pageContext.mounted) return;
            unawaited(
              CatalogTrackActions.choosePlaylist(
                pageContext,
                ref,
                track,
                fromPlayerOptions: true,
              ),
            );
          },
        ),
        NoraAnchoredMenuItem(
          leading: Icon(
            Icons.play_arrow_rounded,
            size: iconSize,
            color: iconColor,
          ),
          title: '下一首播放',
          onTap: () {
            ref.read(playerProvider.notifier).playCatalogNext(track);
            Navigator.of(menuContext).pop();
          },
        ),
        NoraAnchoredMenuItem(
          leading: Icon(
            Icons.queue_music_rounded,
            size: iconSize,
            color: iconColor,
          ),
          title: '加入队列',
          onTap: () {
            ref.read(playerProvider.notifier).enqueueCatalogTrack(track);
            Navigator.of(menuContext).pop();
          },
        ),
        if (canDownloadTrack(track))
          NoraAnchoredMenuItem(
            leading: Icon(
              Icons.download_rounded,
              size: iconSize,
              color: iconColor,
            ),
            title: '下载',
            onTap: () {
              Navigator.of(menuContext).pop();
              if (!pageContext.mounted) return;
              unawaited(
                CatalogTrackActions._downloadTrack(
                  pageContext,
                  ref,
                  track,
                  popAfter: false,
                  anchorContext: anchorContext,
                ),
              );
            },
          ),
      ],
    );
  }
}

/// 曲目操作弹层内容：顶部曲目信息卡片，下方列出可执行的操作项。
class CatalogTrackActions extends ConsumerWidget {
  /// 传入待操作的曲目。
  const CatalogTrackActions({super.key, required this.track});

  final Track track;

  /// 组装曲目信息卡与操作列表；各操作在成功后关闭弹层。
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 曲目信息卡片
        GlassCard(
          intensity: GlassIntensity.light,
          enableBlur: false,
          padding: const EdgeInsets.all(14),
          borderRadius: BorderRadius.circular(tokens.shape.md),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [tokens.colors.accent, tokens.colors.accent],
                  ),
                  borderRadius: BorderRadius.circular(tokens.shape.sm),
                ),
                child: const Icon(Icons.music_note, color: Colors.white, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      track.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: tokens.colors.textPrimary,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      track.artists.map((artist) => artist.name).join(' / '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: tokens.colors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // 操作按钮列表
        GlassCard(
          intensity: GlassIntensity.light,
          enableBlur: false,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          borderRadius: BorderRadius.circular(18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _Action(
                icon: Icons.playlist_add,
                title: '加入歌单',
                reason: '选择一个本地歌单保存',
                onTap: () => choosePlaylist(context, ref, track),
              ),
              Divider(height: 1, color: tokens.colors.hairline),
              _Action(
                icon: Icons.play_arrow_outlined,
                title: '下一首播放',
                reason: '插入当前播放歌曲之后',
                onTap: () {
                  ref.read(playerProvider.notifier).playCatalogNext(track);
                  Navigator.of(context).pop();
                },
              ),
              Divider(height: 1, color: tokens.colors.hairline),
              _Action(
                icon: Icons.queue_music,
                title: '加入队列',
                reason: '追加到播放队列末尾',
                onTap: () {
                  ref.read(playerProvider.notifier).enqueueCatalogTrack(track);
                  Navigator.of(context).pop();
                },
              ),
              if (canDownloadTrack(track)) ...[
                Divider(height: 1, color: tokens.colors.hairline),
                _Action(
                  icon: Icons.download_outlined,
                  title: '下载',
                  reason: '创建用户下载任务',
                  onTap: () => unawaited(_downloadTrack(context, ref, track)),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  /// 先让用户选择下载音质，再创建下载任务并关闭弹层给出提示；上下文失效时安全跳过。
  static Future<void> _downloadTrack(
    BuildContext context,
    WidgetRef ref,
    Track track, {
    bool popAfter = true,
    BuildContext? anchorContext,
  }) async {
    final choice = await chooseDownloadQuality(
      context,
      [track],
      anchorContext: anchorContext,
      horizontalAlign: Alignment.centerRight,
    );
    if (!context.mounted || choice == null) return;
    final created = ref
        .read(libraryProvider.notifier)
        .createDownloadTask(track, quality: choice.quality);
    final router = GoRouter.of(context);
    final messenger = ScaffoldMessenger.of(context);
    if (popAfter) Navigator.of(context).pop();
    messenger.showSnackBar(
      SnackBar(
        content: Text(created ? '已加入下载任务' : '这首歌已在下载任务中'),
        action: SnackBarAction(label: '查看任务', onPressed: () => router.push('/library/downloads')),
      ),
    );
  }

  /// 弹出底部歌单选择面板，加入后 flush 持久化；超时或持久化报错时提示但不崩溃。
  static Future<void> choosePlaylist(
    BuildContext context,
    WidgetRef ref,
    Track track, {
    bool fromPlayerOptions = false,
  }) async {
    final notifier = ref.read(libraryProvider.notifier);
    final persistence = ref.read(libraryPersistenceProvider);
    final selected = await showNoraSheet<LibraryPlaylist>(
      context,
      child: PlaylistPickerContent(
        track: track,
        onSelected: (playlist) => Navigator.of(context).pop(playlist),
      ),
    );
    if (!context.mounted || selected == null) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (!fromPlayerOptions) Navigator.of(context).pop();
    await persistTrackToPlaylist(
      notifier: notifier,
      persistence: persistence,
      playlist: selected,
      track: track,
      messenger: messenger,
    );
  }

  /// 弹出底部歌单选择面板，将多首歌曲批量加入目标歌单并持久化。返回是否成功选择了歌单。
  static Future<bool> choosePlaylistForTracks(
    BuildContext context,
    WidgetRef ref,
    List<Track> tracks, {
    String? excludePlaylistId,
  }) async {
    if (tracks.isEmpty) return false;
    final notifier = ref.read(libraryProvider.notifier);
    final persistence = ref.read(libraryPersistenceProvider);
    final selected = await showNoraSheet<LibraryPlaylist>(
      context,
      child: PlaylistPickerContent(
        track: tracks.first,
        tracks: tracks,
        excludePlaylistId: excludePlaylistId,
        onSelected: (playlist) => Navigator.of(context).pop(playlist),
      ),
    );
    if (!context.mounted || selected == null) return false;
    final messenger = ScaffoldMessenger.maybeOf(context);
    var addedCount = 0;
    for (final track in tracks) {
      if (notifier.addTrack(selected.id, track)) addedCount++;
    }
    try {
      await persistence.flush().timeout(const Duration(seconds: 10));
    } catch (_) {
      messenger?.showSnackBar(
        const SnackBar(content: Text('歌单保存超时，请在音乐库重试保存')),
      );
      return true;
    }
    if (persistence.error.value != null) {
      messenger?.showSnackBar(
        SnackBar(content: Text(persistence.error.value!)),
      );
      return true;
    }
    messenger?.showSnackBar(
      SnackBar(
        content: Text(
          addedCount > 0
              ? '已将 $addedCount 首歌曲加入「${selected.title}」'
              : '所选歌曲均已在「${selected.title}」中',
        ),
      ),
    );
    return true;
  }

  /// 将歌曲加入目标歌单并等待持久化，统一展示结果或错误提示。
  static Future<void> persistTrackToPlaylist({
    required LibraryNotifier notifier,
    required LibraryPersistence persistence,
    required LibraryPlaylist playlist,
    required Track track,
    required ScaffoldMessengerState? messenger,
  }) async {
    final added = notifier.addTrack(playlist.id, track);
    try {
      await persistence.flush().timeout(const Duration(seconds: 10));
    } catch (_) {
      messenger?.showSnackBar(
        const SnackBar(content: Text('歌单保存超时，请在音乐库重试保存')),
      );
      return;
    }
    if (persistence.error.value != null) {
      messenger?.showSnackBar(
        SnackBar(content: Text(persistence.error.value!)),
      );
      return;
    }
    messenger?.showSnackBar(
      SnackBar(content: Text(added ? '已加入「${playlist.title}」' : '歌曲已在歌单中')),
    );
  }
}

/// 单个操作行：图标 + 标题，附带说明原因的可访问性与 tooltip 文案。
class _Action extends StatelessWidget {
  /// 传入图标、标题、原因说明与点击回调。
  const _Action({
    required this.icon,
    required this.title,
    required this.reason,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String reason;
  final VoidCallback onTap;

  /// 用 Semantics 让读屏播报「标题，原因」，视觉上用 Tooltip 补充说明。
  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    return Semantics(
      button: true,
      label: '$title，$reason',
      child: Tooltip(
        message: reason,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: SizedBox(
            height: 52,
            child: Row(
              children: [
                Icon(icon, size: 22, color: tokens.colors.textSecondary),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                      color: tokens.colors.textPrimary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 播放选项子页与独立底部弹层共用的「加入歌单」内容。
class PlaylistPickerContent extends ConsumerWidget {
  const PlaylistPickerContent({
    super.key,
    required this.track,
    required this.onSelected,
    this.tracks,
    this.excludePlaylistId,
  });

  final Track track;
  final List<Track>? tracks;
  final String? excludePlaylistId;
  final ValueChanged<LibraryPlaylist> onSelected;

  static const _coverSize = 48.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = NoraTokens.of(context);
    final isDark = tokens.brightness == Brightness.dark;
    // 监听音乐库变化，确保歌单增删或封面更新时及时同步。
    ref.watch(libraryProvider);
    final allPlaylists = ref.read(libraryProvider.notifier).playlists;
    final playlists = excludePlaylistId == null
        ? allPlaylists
        : allPlaylists
            .where((item) => item.id != excludePlaylistId)
            .toList(growable: false);
    final batch = tracks;
    final isBatch = batch != null && batch.length > 1;
    final trackArtist = track.artists.map((artist) => artist.name).join(' / ');
    final trackSummary = isBatch
        ? '已选 ${batch.length} 首歌曲'
        : (trackArtist.isNotEmpty
              ? '${track.title} · $trackArtist'
              : track.title);
    final horizontalPad = tokens.space.md + tokens.space.xxs;
    final dividerIndent = horizontalPad + _coverSize + tokens.space.md;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Semantics(
              header: true,
              namesRoute: true,
              child: Text(
                '加入歌单',
                style: tokens.typo.heading.copyWith(
                  fontWeight: FontWeight.w700,
                  color: tokens.colors.textPrimary,
                ),
              ),
            ),
            SizedBox(width: tokens.space.md),
            Expanded(
              child: Text(
                trackSummary,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.end,
                style: tokens.typo.caption.copyWith(
                  color: tokens.colors.textTertiary,
                ),
              ),
            ),
          ],
        ),
        SizedBox(height: tokens.space.lg),
        if (playlists.isEmpty)
          Padding(
            padding: EdgeInsets.symmetric(vertical: tokens.space.xl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.queue_music_rounded,
                  size: tokens.heights.iconLg + tokens.space.sm,
                  color: tokens.colors.textTertiary,
                ),
                SizedBox(height: tokens.space.sm),
                Text(
                  excludePlaylistId != null && allPlaylists.isNotEmpty
                      ? '没有其他可加入的本地歌单。'
                      : '还没有本地歌单，请先创建一个。',
                  textAlign: TextAlign.center,
                  style: tokens.typo.caption.copyWith(
                    color: tokens.colors.textSecondary,
                  ),
                ),
              ],
            ),
          )
        else
          DecoratedBox(
            decoration: BoxDecoration(
              color: tokens.colors.surface.withValues(
                alpha: isDark ? 0.42 : 0.68,
              ),
              borderRadius: tokens.shape.rMd,
              border: Border.all(
                color: isDark
                    ? tokens.colors.hairline
                    : tokens.colors.surface.withValues(alpha: 0.72),
                width: 0.8,
              ),
            ),
            child: ClipRRect(
              borderRadius: tokens.shape.rMd,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (var i = 0; i < playlists.length; i++) ...[
                    if (i > 0)
                      Divider(
                        height: 1,
                        indent: dividerIndent,
                        endIndent: horizontalPad,
                        color: tokens.colors.hairline,
                      ),
                    _PlaylistPickerTile(
                      playlist: playlists[i],
                      coverSize: _coverSize,
                      horizontalPadding: horizontalPad,
                      alreadyAdded: isBatch
                          ? batch.every(
                              (t) => playlists[i].tracks.any(
                                (item) => item.key == t.key,
                              ),
                            )
                          : playlists[i].tracks.any(
                              (item) => item.key == track.key,
                            ),
                      onTap: () => onSelected(playlists[i]),
                    ),
                  ],
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// 单个可选歌单行：展示歌单封面、标题、曲目数以及当前歌曲是否已收录状态。
class _PlaylistPickerTile extends ConsumerWidget {
  const _PlaylistPickerTile({
    required this.playlist,
    required this.coverSize,
    required this.horizontalPadding,
    required this.alreadyAdded,
    required this.onTap,
  });

  final LibraryPlaylist playlist;
  final double coverSize;
  final double horizontalPadding;
  final bool alreadyAdded;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = NoraTokens.of(context);
    final cover = libraryPlaylistCover(ref, playlist);

    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: horizontalPadding,
            vertical: tokens.space.sm + tokens.space.xxs,
          ),
          child: Row(
            children: [
              DecoratedBox(
                position: DecorationPosition.foreground,
                decoration: BoxDecoration(
                  borderRadius: tokens.shape.rSm,
                  border: Border.all(color: tokens.colors.hairline, width: 0.6),
                ),
                child: CoverImage(
                  semanticLabel: '${playlist.title} 封面',
                  size: coverSize,
                  shimmerWhileLoading: true,
                  image: cover,
                  title: playlist.title,
                  gradientColors: libraryPlaylistGradient(playlist.title),
                  borderRadius: tokens.shape.rSm,
                ),
              ),
              SizedBox(width: tokens.space.md),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      playlist.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: tokens.typo.body.copyWith(
                        fontWeight: FontWeight.w600,
                        color: tokens.colors.textPrimary,
                      ),
                    ),
                    SizedBox(height: tokens.space.xxs),
                    Text(
                      '${playlist.tracks.length} 首',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: tokens.typo.caption.copyWith(
                        color: tokens.colors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(width: tokens.space.sm),
              if (alreadyAdded)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.check_circle_rounded,
                      size: tokens.heights.iconSm + 2,
                      color: tokens.colors.accent,
                    ),
                    SizedBox(width: tokens.space.xs),
                    Text(
                      '已加入',
                      style: tokens.typo.caption.copyWith(
                        fontWeight: FontWeight.w600,
                        color: tokens.colors.accent,
                      ),
                    ),
                  ],
                )
              else
                Icon(
                  Icons.add_circle_outline_rounded,
                  size: tokens.heights.iconMd,
                  color: tokens.colors.textTertiary,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
