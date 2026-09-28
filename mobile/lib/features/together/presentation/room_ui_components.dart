import 'package:flutter/material.dart';
import 'package:noramusic/designsystem/nora_theme.dart';
import 'package:noramusic/designsystem/cover_image.dart';
import 'package:noramusic/designsystem/glass/glass_card.dart';

/// 圆形播放控制按钮
class CirclePlayButton extends StatelessWidget {
  const CirclePlayButton({
    super.key,
    required this.icon,
    required this.onPressed,
    this.size = 48,
    this.iconSize = 28,
    this.primary = false,
  });

  final IconData icon;
  final VoidCallback? onPressed;
  final double size;
  final double iconSize;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: primary
            ? LinearGradient(colors: ext.sourceActionGradient)
            : null,
        color: primary ? null : ext.surfaceVariant,
        boxShadow: primary
            ? [
                BoxShadow(
                  color: ext.accent.withValues(alpha: 0.3),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ]
            : null,
      ),
      child: IconButton(
        icon: Icon(icon, size: iconSize),
        color: primary ? Colors.white : ext.textPrimary,
        onPressed: onPressed,
        tooltip: '',
      ),
    );
  }
}

/// 增强的播放区域组件
class EnhancedRoomNowPlaying extends StatelessWidget {
  const EnhancedRoomNowPlaying({
    super.key,
    required this.title,
    required this.artist,
    this.coverUrl,
    required this.playing,
    required this.positionMs,
    required this.durationMs,
    required this.status,
    this.onPrevious,
    this.onNext,
    this.onPlay,
    this.onSeek,
  });

  final String title;
  final String artist;
  final String? coverUrl;
  final bool playing;
  final int positionMs;
  final int durationMs;
  final Widget status;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;
  final VoidCallback? onPlay;
  final ValueChanged<double>? onSeek;

  String _time(int ms) {
    final seconds = ms ~/ 1000;
    return '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);

    return GlassCard(
      margin: const EdgeInsets.fromLTRB(18, 8, 18, 0),
      child: Column(
        children: [
          // 封面和歌曲信息
          Column(
            children: [
              // 封面
              Center(
                child: ClipRRect(
                  borderRadius: NoraRadii.large,
                  child: CoverImage(
                    semanticLabel: title,
                    size: 180,
                    image: coverUrl != null ? NetworkImage(coverUrl!) : null,
                    title: title,
                  ),
                ),
              ),

              const SizedBox(height: 16),

              // 歌曲信息
              Text(
                title,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: ext.textPrimary,
                ),
                maxLines: 2,
                textAlign: TextAlign.center,
                overflow: TextOverflow.ellipsis,
              ),

              const SizedBox(height: 6),

              Text(
                artist,
                style: TextStyle(
                  fontSize: 14,
                  color: ext.textSecondary,
                ),
                maxLines: 1,
                textAlign: TextAlign.center,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),

          const SizedBox(height: 20),

          // 进度条
          Column(
            children: [
              // 时间显示
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      _time(positionMs),
                      style: TextStyle(
                        fontSize: 12,
                        color: ext.textSecondary,
                      ),
                    ),
                    Text(
                      _time(durationMs),
                      style: TextStyle(
                        fontSize: 12,
                        color: ext.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 8),

              // 进度滑块
              SliderTheme(
                data: SliderThemeData(
                  trackHeight: 4,
                  thumbShape: const RoundSliderThumbShape(
                    enabledThumbRadius: 6,
                  ),
                  overlayShape: const RoundSliderOverlayShape(
                    overlayRadius: 14,
                  ),
                  activeTrackColor: ext.accent,
                  inactiveTrackColor: ext.surfaceVariant,
                  thumbColor: ext.accent,
                ),
                child: Slider(
                  value: positionMs.toDouble().clamp(0, durationMs.toDouble()),
                  max: durationMs > 0 ? durationMs.toDouble() : 1,
                  onChanged: onSeek,
                ),
              ),
            ],
          ),

          const SizedBox(height: 16),

          // 播放控制按钮
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              CirclePlayButton(
                icon: Icons.skip_previous,
                size: 48,
                iconSize: 28,
                onPressed: onPrevious,
              ),
              const SizedBox(width: 20),
              CirclePlayButton(
                icon: playing ? Icons.pause : Icons.play_arrow,
                size: 64,
                iconSize: 36,
                primary: true,
                onPressed: onPlay,
              ),
              const SizedBox(width: 20),
              CirclePlayButton(
                icon: Icons.skip_next,
                size: 48,
                iconSize: 28,
                onPressed: onNext,
              ),
            ],
          ),

          const SizedBox(height: 16),

          // 同步状态
          status,
        ],
      ),
    );
  }
}

/// 本机同步状态指示器
class RoomSyncStatus extends StatelessWidget {
  const RoomSyncStatus({
    super.key,
    required this.statusText,
    this.hasError = false,
    this.onRetry,
  });

  final String statusText;
  final bool hasError;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: hasError
            ? ext.error.withValues(alpha: 0.1)
            : ext.accent.withValues(alpha: 0.08),
        borderRadius: NoraRadii.small,
        border: Border.all(
          color: hasError
              ? ext.error.withValues(alpha: 0.3)
              : ext.accent.withValues(alpha: 0.2),
        ),
      ),
      child: Row(
        children: [
          Icon(
            hasError ? Icons.error_outline : Icons.sync,
            size: 18,
            color: hasError ? ext.error : ext.accent,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              statusText,
              style: TextStyle(
                fontSize: 13,
                color: ext.textSecondary,
              ),
            ),
          ),
          if (hasError && onRetry != null)
            IconButton(
              icon: const Icon(Icons.refresh, size: 18),
              onPressed: onRetry,
              tooltip: '重试',
            ),
        ],
      ),
    );
  }
}

/// 成员头像条
class RoomMemberStrip extends StatelessWidget {
  const RoomMemberStrip({
    super.key,
    required this.members,
  });

  final List<RoomMember> members;

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);

    return Container(
      height: 64,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: members.length,
        separatorBuilder: (_, __) => const SizedBox(width: 12),
        itemBuilder: (context, index) {
          final member = members[index];
          return Column(
            children: [
              // 头像
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    colors: _memberGradient(member.name),
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  border: member.isOwner
                      ? Border.all(color: ext.accent, width: 2)
                      : null,
                ),
                child: Center(
                  child: Text(
                    member.name.isNotEmpty ? member.name[0].toUpperCase() : '?',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 4),
              // 名称
              Text(
                member.name,
                style: TextStyle(
                  fontSize: 10,
                  color: ext.textSecondary,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          );
        },
      ),
    );
  }

  List<Color> _memberGradient(String name) {
    final hash = name.hashCode.abs();
    final hue = (hash % 360).toDouble();
    return [
      HSLColor.fromAHSL(1, hue, 0.7, 0.5).toColor(),
      HSLColor.fromAHSL(1, (hue + 30) % 360, 0.7, 0.6).toColor(),
    ];
  }
}

/// 房间成员数据模型
class RoomMember {
  final String name;
  final bool isOwner;

  const RoomMember({
    required this.name,
    this.isOwner = false,
  });
}

/// 操作栏（折叠/展开 + 点歌）
class RoomActionBar extends StatelessWidget {
  const RoomActionBar({
    super.key,
    required this.expanded,
    required this.onToggleExpand,
    required this.onAddSong,
    this.enabled = true,
  });

  final bool expanded;
  final VoidCallback onToggleExpand;
  final VoidCallback onAddSong;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: ext.surface,
        border: Border(
          bottom: BorderSide(color: ext.border, width: 1),
        ),
      ),
      child: Row(
        children: [
          IconButton(
            icon: Icon(
              expanded ? Icons.unfold_less : Icons.unfold_more,
            ),
            tooltip: expanded ? '收起播放区' : '展开播放区',
            onPressed: onToggleExpand,
          ),
          const Spacer(),
          TextButton.icon(
            icon: const Icon(Icons.add),
            label: const Text('点歌'),
            onPressed: enabled ? onAddSong : null,
          ),
        ],
      ),
    );
  }
}

/// 队列空状态
class RoomEmptyState extends StatelessWidget {
  const RoomEmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.description,
  });

  final IconData icon;
  final String title;
  final String? description;

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 64,
              color: ext.textSecondary.withValues(alpha: 0.5),
            ),
            const SizedBox(height: 16),
            Text(
              title,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: ext.textSecondary,
              ),
            ),
            if (description != null) ...[
              const SizedBox(height: 8),
              Text(
                description!,
                style: TextStyle(
                  fontSize: 13,
                  color: ext.textSecondary.withValues(alpha: 0.7),
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// 审批按钮
class ApprovalButton extends StatelessWidget {
  const ApprovalButton({
    super.key,
    required this.icon,
    required this.color,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final Color color;
  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        shape: BoxShape.circle,
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: IconButton(
        icon: Icon(icon, size: 20),
        color: color,
        tooltip: tooltip,
        onPressed: onPressed,
      ),
    );
  }
}
