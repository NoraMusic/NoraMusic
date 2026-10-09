import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// Agent 音乐卡片 - 独立的音乐结果展示卡片
class AgentMusicCard extends ConsumerWidget {
  const AgentMusicCard({
    super.key,
    required this.track,
    this.isPlaying = false,
    this.onPlay,
  });

  final Track track;
  final bool isPlaying;
  final void Function(Track)? onPlay;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = NoraTokens.of(context);
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: tokens.colors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: tokens.colors.hairline, width: 0.5),
      ),
      child: Row(
        children: [
          // 封面
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: track.coverUrl != null
                ? Image.network(
                    track.coverUrl!.toString(),
                    width: 56,
                    height: 56,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => _buildPlaceholder(tokens),
                  )
                : _buildPlaceholder(tokens),
          ),
          const SizedBox(width: 12),
          // 信息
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
                    color: tokens.colors.textPrimary,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  track.artists.map((a) => a.name).join(' / '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: tokens.colors.textSecondary,
                  ),
                ),
                const SizedBox(height: 6),
                // 来源标签
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(
                    color: tokens.colors.accentSubtle,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    track.sourceLabel,
                    style: TextStyle(
                      fontSize: 10.5,
                      color: tokens.colors.accent,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          // 播放按钮
          GestureDetector(
            onTap: onPlay != null ? () => onPlay!(track) : null,
            child: Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: tokens.colors.accent,
              ),
              child: Icon(
                isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                size: 22,
                color: tokens.colors.textOnAccent,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPlaceholder(NoraTokens tokens) {
    return Container(
      width: 56,
      height: 56,
      color: tokens.colors.surfaceVariant,
      child: Icon(
        Icons.music_note,
        color: tokens.colors.textTertiary,
        size: 26,
      ),
    );
  }
}
