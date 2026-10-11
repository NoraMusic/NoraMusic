import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/features/agent/presentation/agent_music_card.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// Agent 音乐卡片列表 - 支持展开/收起和播放全部
///
/// 助手对话流程中紧跟 AI 回复：把本轮搜索/推荐的候选曲目批量
/// 渲染为曲目卡片，默认收起仅显示前 5 首。
class AgentMusicCardList extends ConsumerStatefulWidget {
  /// 创建卡片列表；对应回调为空时不显示播放全部/单曲播放入口。
  const AgentMusicCardList({
    super.key,
    required this.tracks,
    this.onPlay,
    this.onPlayAll,
    this.playingTrackId,
  });

  /// 候选曲目列表。
  final List<Track> tracks;
  /// 播放单曲的回调。
  final void Function(Track)? onPlay;
  /// 把整列表作为队列播放的回调。
  final void Function(List<Track>)? onPlayAll;
  /// 当前播放曲目的标识，用于高亮对应卡片。
  final String? playingTrackId;

  /// 创建维护展开状态的列表 State。
  @override
  ConsumerState<AgentMusicCardList> createState() => _AgentMusicCardListState();
}

/// 卡片列表状态：保存当前是否已展开全部曲目。
class _AgentMusicCardListState extends ConsumerState<AgentMusicCardList> {
  /// 是否已展开全部候选曲目（默认只显示前 5 首）。
  bool _expanded = false;

  /// 渲染播放全部按钮、曲目卡片列表与展开/收起入口。
  @override
  Widget build(BuildContext context) {
    final tokens = NoraTokens.of(context);
    final displayTracks = _expanded
        ? widget.tracks
        : widget.tracks.take(5).toList();

    return Padding(
      padding: const EdgeInsets.only(left: 16, right: 16, top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // "播放全部"按钮
          if (widget.onPlayAll != null && widget.tracks.length > 1)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: InkWell(
                onTap: () => widget.onPlayAll!(widget.tracks),
                borderRadius: BorderRadius.circular(999),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: tokens.colors.accentSubtle,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.play_circle_filled_rounded,
                        size: 18,
                        color: tokens.colors.accent,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        '播放全部 (${widget.tracks.length})',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: tokens.colors.accent,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          // 音乐卡片列表
          ...displayTracks.map((track) => AgentMusicCard(
                track: track,
                isPlaying: widget.playingTrackId == track.key.toString(),
                onPlay: widget.onPlay,
              )),
          // "展开全部"/"收起"按钮
          if (widget.tracks.length > 5)
            Align(
              alignment: Alignment.center,
              child: TextButton(
                onPressed: () => setState(() => _expanded = !_expanded),
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                ),
                child: Text(
                  _expanded
                      ? '收起'
                      : '展开全部 (共 ${widget.tracks.length} 首)',
                  style: TextStyle(
                    fontSize: 13,
                    color: tokens.colors.accent,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
