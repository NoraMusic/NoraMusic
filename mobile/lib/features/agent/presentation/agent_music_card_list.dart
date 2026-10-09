import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/features/agent/presentation/agent_music_card.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// Agent 音乐卡片列表 - 支持展开/收起和播放全部
class AgentMusicCardList extends ConsumerStatefulWidget {
  const AgentMusicCardList({
    super.key,
    required this.tracks,
    this.onPlay,
    this.onPlayAll,
    this.playingTrackId,
  });

  final List<Track> tracks;
  final void Function(Track)? onPlay;
  final void Function(List<Track>)? onPlayAll;
  final String? playingTrackId;

  @override
  ConsumerState<AgentMusicCardList> createState() => _AgentMusicCardListState();
}

class _AgentMusicCardListState extends ConsumerState<AgentMusicCardList> {
  bool _expanded = false;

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
