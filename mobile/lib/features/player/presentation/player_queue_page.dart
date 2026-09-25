import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/designsystem/cover_image.dart';
import 'package:noramusic/designsystem/nora_theme.dart';
import 'package:noramusic/features/discover/presentation/mock_discover_data.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';

class PlayerQueuePage extends ConsumerWidget {
  const PlayerQueuePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ext = NoraThemeExtension.of(context);
    final state = ref.watch(playerProvider);
    final queue = state.queue;
    final currentTrack = state.currentTrack;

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
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        Text(
                          '播放队列 ',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: ext.textPrimary,
                          ),
                        ),
                        Text(
                          '(${queue.length})',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: ext.textSecondary,
                          ),
                        ),
                      ],
                    ),
                    GestureDetector(
                      onTap: () async {
                        final ok = await showDialog<bool>(
                          context: context,
                          builder: (context) => AlertDialog(
                            title: const Text('清空播放队列'),
                            content: const Text(
                              '将移除其他歌曲，保留当前播放歌曲和进度。',
                            ),
                            actions: [
                              TextButton(
                                onPressed: () =>
                                    Navigator.of(context).pop(false),
                                child: const Text('取消'),
                              ),
                              FilledButton(
                                onPressed: () =>
                                    Navigator.of(context).pop(true),
                                child: const Text('清空'),
                              ),
                            ],
                          ),
                        );
                        if (ok == true) {
                          ref
                              .read(playerProvider.notifier)
                              .clearQueueKeepingCurrent();
                        }
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: ext.surfaceVariant,
                          borderRadius: NoraRadii.full,
                        ),
                        child: Text(
                          '清空',
                          style: TextStyle(
                            fontSize: 12,
                            color: ext.error,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Expanded(
                  child: ListView.builder(
                    itemCount: queue.length,
                    itemBuilder: (context, i) => _QueueRow(
                      index: i,
                      track: queue[i],
                      isCurrent: currentTrack?.id == queue[i].id,
                      playing: state.isPlaying,
                      onTap: () {
                        ref
                            .read(playerProvider.notifier)
                            .playQueuedTrack(queue[i].id);
                        context.pop();
                      },
                      onRemove: () => ref
                          .read(playerProvider.notifier)
                          .removeFromQueue(queue[i].id),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 16),
                  child: SizedBox(
                    width: double.infinity,
                    child: OutlinedButton(
                      onPressed: () {},
                      child: const Text('保存为歌单'),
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

class _QueueRow extends StatelessWidget {
  const _QueueRow({
    required this.index,
    required this.track,
    required this.isCurrent,
    required this.playing,
    required this.onTap,
    required this.onRemove,
  });

  final int index;
  final MockTrack track;
  final bool isCurrent;
  final bool playing;
  final VoidCallback onTap;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 9),
        decoration: BoxDecoration(
          color: isCurrent ? ext.surfaceVariant : null,
          borderRadius: NoraRadii.small,
        ),
        child: Row(
          children: [
            SizedBox(
              width: 20,
              child: isCurrent
                  ? Center(
                      child: playing
                          ? Icon(Icons.graphic_eq,
                              color: ext.accent, size: 18)
                          : Icon(Icons.pause,
                              color: ext.accent, size: 18),
                    )
                  : Text(
                      '${index + 1}',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 12, color: ext.textSecondary),
                    ),
            ),
            const SizedBox(width: 12),
            CoverImage(
              semanticLabel: '${track.title} 封面',
              size: 44,
              gradientColors: track.coverGradient,
              title: track.title,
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
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: isCurrent ? ext.accent : ext.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          track.artist,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            color: ext.textSecondary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: ext.surfaceVariant,
                          borderRadius: NoraRadii.small,
                        ),
                        child: Text(
                          MockDiscoverData.sourceName(track.source),
                          style: TextStyle(
                            fontSize: 10,
                            color: ext.textSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onRemove,
              child: Container(
                width: 30,
                height: 30,
                alignment: Alignment.center,
                child: Icon(Icons.close, size: 14, color: ext.textSecondary),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
