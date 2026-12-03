import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/core/platform/app_platform.dart';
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

  /// 弹出本地歌单选择框，加入后 flush 持久化；超时或持久化报错时提示但不崩溃。
  static Future<void> choosePlaylist(
    BuildContext context,
    WidgetRef ref,
    Track track, {
    bool fromPlayerOptions = false,
  }) async {
    final notifier = ref.read(libraryProvider.notifier);
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    Widget buildDialog(BuildContext dialogContext) {
      return NoraGlassDialog(
        title: const Text('加入歌单'),
        // iOS 叠在播放选项的模糊面板上时，使用轻量毛玻璃避免折射条带。
        lite: fromPlayerOptions && isIOS,
        content: notifier.playlists.isEmpty
            ? const Text('还没有本地歌单，请先创建一个。')
            : SizedBox(
                width: double.maxFinite,
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final playlist in notifier.playlists)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: GlassCard(
                          intensity: GlassIntensity.light,
                          enableBlur: false,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 11,
                          ),
                          borderRadius: BorderRadius.circular(14),
                          onTap: () => Navigator.pop(dialogContext, playlist),
                          child: Row(
                            children: [
                              Icon(
                                Icons.queue_music_rounded,
                                size: 20,
                                color: tokens.colors.accent,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      playlist.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w600,
                                        color: tokens.colors.textPrimary,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      '${playlist.tracks.length} 首',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: tokens.colors.textSecondary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Icon(
                                Icons.chevron_right_rounded,
                                size: 18,
                                color: tokens.colors.textTertiary,
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(notifier.playlists.isEmpty ? '知道了' : '取消'),
          ),
        ],
      );
    }

    final themes = fromPlayerOptions
        ? InheritedTheme.capture(
            from: context,
            to: Navigator.of(context, rootNavigator: true).context,
          )
        : null;
    ModalRoute<LibraryPlaylist>? dialogRoute;
    final selected = fromPlayerOptions
        ? await showNoraDialog<LibraryPlaylist>(
            context: context,
            initialScale: 0.88,
            animationStyle: MediaQuery.disableAnimationsOf(context)
                ? AnimationStyle.noAnimation
                : const AnimationStyle(
                    duration: MotionDurations.playerPlaylistDialog,
                    curve: Curves.easeOutBack,
                    reverseCurve: Curves.easeOutCubic,
                  ),
            builder: (dialogContext) {
              dialogRoute ??= ModalRoute.of<LibraryPlaylist>(dialogContext);
              return themes!.wrap(SafeArea(child: buildDialog(dialogContext)));
            },
          )
        : await showDialog<LibraryPlaylist>(
            context: context,
            barrierColor: noraGlassBarrierColor(tokens),
            builder: buildDialog,
          );
    await dialogRoute?.completed;
    if (!context.mounted || selected == null) return;
    final added = notifier.addTrack(selected.id, track);
    final persistence = ref.read(libraryPersistenceProvider);
    try {
      await persistence.flush().timeout(const Duration(seconds: 10));
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('歌单保存超时，请在音乐库重试保存')),
        );
      }
      return;
    }
    if (!context.mounted) return;
    if (persistence.error.value != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(persistence.error.value!)),
      );
      return;
    }
    if (!fromPlayerOptions) Navigator.of(context).pop();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(added ? '已加入「${selected.title}」' : '歌曲已在歌单中')),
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
