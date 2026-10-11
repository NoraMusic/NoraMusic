import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/designsystem/cover_image.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/features/catalog/presentation/catalog_artwork.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// Agent 音乐卡片 - 独立的音乐结果展示卡片
///
/// 助手对话流程中位于 AI 回复之后的结果区：渲染单首候选曲目的
/// 封面、标题、歌手与来源标签，并提供播放/暂停入口。
class AgentMusicCard extends ConsumerWidget {
  /// 创建曲目卡片；[onPlay] 为空时播放按钮不可点击。
  const AgentMusicCard({
    super.key,
    required this.track,
    this.isPlaying = false,
    this.onPlay,
  });

  /// 卡片展示的曲目。
  final Track track;
  /// 该曲目是否为当前播放中的曲目（决定按钮图标）。
  final bool isPlaying;
  /// 点击播放按钮时的回调。
  final void Function(Track)? onPlay;

  /// 渲染封面、曲目信息、来源标签与播放按钮。
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = NoraTokens.of(context);
    // 优先使用来源解析后的封面：酷我可以替换过期的专辑图链接，
    // 网易云则能补上搜索结果里缺失的封面。
    final cover = catalogTrackCover(ref, track, preferResolved: true);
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
          CoverImage(
            semanticLabel: '${track.title}封面',
            size: 56,
            image: cover,
            borderRadius: BorderRadius.circular(10),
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
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2,
                  ),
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
}
