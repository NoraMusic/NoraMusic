import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';
import 'package:noramusic/designsystem/nora_sheet.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/features/library/presentation/library_page.dart';
import 'package:noramusic/features/library/application/library_persistence.dart';
import 'package:noramusic/features/library/presentation/download_quality_dialog.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';

Future<void> showCatalogTrackActions(BuildContext context, Track track) {
  return showNoraSheet(
    context,
    child: CatalogTrackActions(track: track),
  );
}

class CatalogTrackActions extends ConsumerWidget {
  const CatalogTrackActions({super.key, required this.track});

  final Track track;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 曲目信息卡片
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: tokens.colors.surfaceVariant,
            borderRadius: BorderRadius.circular(tokens.shape.md),
          ),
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
                      style: TextStyle(fontSize: 12, color: tokens.colors.textSecondary),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // 操作按钮列表
        _Action(
          icon: Icons.playlist_add,
          title: '加入歌单',
          reason: '选择一个本地歌单保存',
          onTap: () => choosePlaylist(context, ref, track),
        ),
        _Action(
          icon: Icons.play_arrow_outlined,
          title: '下一首播放',
          reason: '插入当前播放歌曲之后',
          onTap: () {
            ref.read(playerProvider.notifier).playCatalogNext(track);
            Navigator.of(context).pop();
          },
        ),
        _Action(
          icon: Icons.queue_music,
          title: '加入队列',
          reason: '追加到播放队列末尾',
          onTap: () {
            ref.read(playerProvider.notifier).enqueueCatalogTrack(track);
            Navigator.of(context).pop();
          },
        ),
        _Action(
          icon: Icons.download_outlined,
          title: '下载',
          reason: '创建用户下载任务',
          onTap: () => unawaited(_downloadTrack(context, ref, track)),
        ),
      ],
    );
  }

  static Future<void> _downloadTrack(
    BuildContext context,
    WidgetRef ref,
    Track track,
  ) async {
    final choice = await chooseDownloadQuality(context, [track]);
    if (!context.mounted || choice == null) return;
    final created = ref
        .read(libraryProvider.notifier)
        .createDownloadTask(track, quality: choice.quality);
    if (!context.mounted) return;
    Navigator.of(context).pop();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(created ? '已加入下载任务' : '这首歌已在下载任务中')),
    );
  }

  static Future<void> choosePlaylist(
    BuildContext context,
    WidgetRef ref,
    Track track,
  ) async {
    final notifier = ref.read(libraryProvider.notifier);
    final selected = await showDialog<LibraryPlaylist>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('加入歌单'),
        content: notifier.playlists.isEmpty
            ? const Text('还没有本地歌单，请先创建一个。')
            : SizedBox(
                width: double.maxFinite,
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final playlist in notifier.playlists)
                      ListTile(
                        title: Text(playlist.title),
                        subtitle: Text('${playlist.tracks.length} 首'),
                        onTap: () => Navigator.pop(dialogContext, playlist),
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
      ),
    );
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
    Navigator.of(context).pop();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(added ? '已加入「${selected.title}」' : '歌曲已在歌单中')),
    );
  }
}

class _Action extends StatelessWidget {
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
