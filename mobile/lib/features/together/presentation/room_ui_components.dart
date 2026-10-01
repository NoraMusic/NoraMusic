import 'package:flutter/material.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';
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
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: primary
            ? LinearGradient(colors: [tokens.colors.accent, tokens.colors.accent])
            : null,
        color: primary ? null : tokens.colors.surfaceVariant,
        boxShadow: primary
            ? [
                BoxShadow(
                  color: tokens.colors.accent.withValues(alpha: 0.3),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ]
            : null,
      ),
      child: IconButton(
        icon: Icon(icon, size: iconSize),
        color: primary ? Colors.white : tokens.colors.textPrimary,
        onPressed: onPressed,
        tooltip: '',
      ),
    );
  }
}

/// 增强的播放区域组件
///
/// 布局参照 prototype/android-prototype 的一起听房间页：
/// 左侧呼吸封面 + 歌曲信息与同步状态，细进度条，
/// 底部居中的上一首 / 渐变播放 / 下一首圆形按钮。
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
    this.isFavorite = false,
    this.onToggleFavorite,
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
  final bool isFavorite;
  final VoidCallback? onToggleFavorite;

  String _time(int ms) {
    final seconds = ms ~/ 1000;
    return '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;

    return GlassCard(
      margin: const EdgeInsets.fromLTRB(18, 8, 18, 0),
      padding: const EdgeInsets.all(18),
      borderRadius: BorderRadius.circular(16),
      child: Column(
        children: [
          // 封面 + 歌曲信息 + 收藏
          Row(
            children: [
              _BreathCover(playing: playing, coverUrl: coverUrl, title: title),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 16.5,
                        fontWeight: FontWeight.w800,
                        color: tokens.colors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      artist,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: tokens.colors.textSecondary),
                    ),
                    const SizedBox(height: 9),
                    status,
                  ],
                ),
              ),
              if (onToggleFavorite != null) ...[
                const SizedBox(width: 10),
                _FavoriteButton(
                  isFavorite: isFavorite,
                  onTap: onToggleFavorite!,
                ),
              ],
            ],
          ),

          const SizedBox(height: 6),

          // 进度条
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 4,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
              activeTrackColor: tokens.colors.accent,
              inactiveTrackColor: tokens.colors.surfaceVariant,
              thumbColor: tokens.colors.accent,
            ),
            child: Slider(
              value: positionMs
                  .clamp(0, durationMs > 0 ? durationMs : 1)
                  .toDouble(),
              max: durationMs > 0 ? durationMs.toDouble() : 1,
              // 拖动过程中不下发 seek 指令，仅在松手时提交一次，
              // 避免向房间服务器刷屏。
              onChanged: onSeek == null ? null : (_) {},
              onChangeEnd: onSeek,
            ),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                _time(positionMs.clamp(0, durationMs)),
                style: TextStyle(fontSize: 10.5, color: tokens.colors.textSecondary),
              ),
              Text(
                _time(durationMs),
                style: TextStyle(fontSize: 10.5, color: tokens.colors.textSecondary),
              ),
            ],
          ),

          const SizedBox(height: 10),

          // 播放控制按钮
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _ControlButton(
                icon: Icons.skip_previous_rounded,
                onPressed: onPrevious,
              ),
              const SizedBox(width: 22),
              _ControlButton(
                icon: playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                size: 54,
                iconSize: 26,
                primary: true,
                onPressed: onPlay,
              ),
              const SizedBox(width: 22),
              _ControlButton(
                icon: Icons.skip_next_rounded,
                onPressed: onNext,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// 播放控制圆形按钮：次级为浅色底，主按钮为渐变底 + 发光阴影。
class _ControlButton extends StatelessWidget {
  const _ControlButton({
    required this.icon,
    required this.onPressed,
    this.size = 42,
    this.iconSize = 20,
    this.primary = false,
  });

  final IconData icon;
  final VoidCallback? onPressed;
  final double size;
  final double iconSize;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final enabled = onPressed != null;
    return Opacity(
      opacity: enabled ? 1 : 0.45,
      child: Material(
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        color: Colors.transparent,
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onPressed,
          child: Ink(
            width: size,
            height: size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: primary
                  ? LinearGradient(colors: [tokens.colors.accent, tokens.colors.accent])
                  : null,
              color: primary ? null : tokens.colors.surfaceVariant,
              boxShadow: primary
                  ? [
                      BoxShadow(
                        color: tokens.colors.accent.withValues(alpha: 0.4),
                        blurRadius: 20,
                        offset: const Offset(0, 8),
                      ),
                    ]
                  : null,
            ),
            child: Icon(
              icon,
              size: iconSize,
              color: primary ? Colors.white : tokens.colors.textPrimary,
            ),
          ),
        ),
      ),
    );
  }
}

/// 收藏按钮：圆形浅底，收藏后为粉色实心。
class _FavoriteButton extends StatelessWidget {
  const _FavoriteButton({required this.isFavorite, required this.onTap});

  final bool isFavorite;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    return Material(
      shape: const CircleBorder(),
      clipBehavior: Clip.antiAlias,
      color: tokens.colors.surfaceVariant.withValues(alpha: 0.6),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(9),
          child: Icon(
            isFavorite ? Icons.favorite : Icons.favorite_border,
            size: 18,
            color: isFavorite ? const Color(0xFFFF4081) : tokens.colors.textSecondary,
          ),
        ),
      ),
    );
  }
}

/// 封面呼吸效果：播放时缓慢缩放（4.5s 循环），暂停时冻结。
class _BreathCover extends StatefulWidget {
  const _BreathCover({
    required this.playing,
    required this.coverUrl,
    required this.title,
  });

  final bool playing;
  final String? coverUrl;
  final String title;

  @override
  State<_BreathCover> createState() => _BreathCoverState();
}

class _BreathCoverState extends State<_BreathCover>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 4500),
  );

  @override
  void initState() {
    super.initState();
    if (widget.playing) _controller.repeat();
  }

  @override
  void didUpdateWidget(_BreathCover old) {
    super.didUpdateWidget(old);
    if (widget.playing && !_controller.isAnimating) {
      _controller.repeat();
    } else if (!widget.playing && _controller.isAnimating) {
      _controller.stop();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    return AnimatedBuilder(
      animation: _controller,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.25),
              blurRadius: 20,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: CoverImage(
          semanticLabel: widget.title,
          size: 86,
          borderRadius: BorderRadius.circular(18),
          image: widget.coverUrl != null
              ? NetworkImage(widget.coverUrl!)
              : null,
          gradientColors: [tokens.colors.accent, tokens.colors.accentSubtle],
          title: widget.title,
        ),
      ),
      builder: (context, child) {
        final t = _controller.value;
        final eased = Curves.easeInOut.transform(t < 0.5 ? t * 2 : (1 - t) * 2);
        return Transform.scale(scale: 1 + 0.03 * eased, child: child);
      },
    );
  }
}

/// 同步指示点：1.6s 呼吸脉冲。
class _PulseDot extends StatefulWidget {
  const _PulseDot({required this.color});

  final Color color;

  @override
  State<_PulseDot> createState() => _PulseDotState();
}

class _PulseDotState extends State<_PulseDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      child: Container(
        width: 7,
        height: 7,
        decoration: BoxDecoration(
          color: widget.color,
          shape: BoxShape.circle,
          boxShadow: [BoxShadow(color: widget.color, blurRadius: 8)],
        ),
      ),
      builder: (context, child) {
        final t = _controller.value;
        final eased = Curves.easeInOut.transform(t < 0.5 ? t * 2 : (1 - t) * 2);
        return Opacity(
          opacity: 1 - 0.6 * eased,
          child: Transform.scale(scale: 1 - 0.25 * eased, child: child),
        );
      },
    );
  }
}

/// 本机同步状态指示器：脉冲点 + 一行状态文字，出错时变红并带重试。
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
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final color = hasError ? tokens.colors.danger : tokens.colors.accentSubtle;

    return Row(
      children: [
        _PulseDot(color: color),
        const SizedBox(width: 7),
        Expanded(
          child: Text(
            statusText,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 11, color: tokens.colors.textSecondary),
          ),
        ),
        if (hasError && onRetry != null)
          GestureDetector(
            onTap: onRetry,
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: Icon(Icons.refresh, size: 15, color: tokens.colors.danger),
            ),
          ),
      ],
    );
  }
}

/// 成员头像条
class RoomMemberStrip extends StatelessWidget {
  const RoomMemberStrip({super.key, required this.members});

  final List<RoomMember> members;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 80,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 4),
        itemCount: members.length,
        separatorBuilder: (_, _) => const SizedBox(width: 13),
        itemBuilder: (context, index) => _MemberItem(member: members[index]),
      ),
    );
  }
}

class _MemberItem extends StatelessWidget {
  const _MemberItem({required this.member});

  final RoomMember member;

  List<Color> _fallbackGradient(String name) {
    final hash = name.hashCode.abs();
    final hue = (hash % 360).toDouble();
    return [
      HSLColor.fromAHSL(1, hue, 0.7, 0.5).toColor(),
      HSLColor.fromAHSL(1, (hue + 30) % 360, 0.7, 0.6).toColor(),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final background = Theme.of(context).scaffoldBackgroundColor;

    Widget avatar = Container(
      width: 46,
      height: 46,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: member.color,
        gradient: member.color == null
            ? LinearGradient(
                colors: _fallbackGradient(member.name),
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              )
            : null,
      ),
      alignment: Alignment.center,
      child: Text(
        member.name.characters.firstOrNull ?? '?',
        style: const TextStyle(
          color: Colors.white,
          fontSize: 17,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
    if (!member.online) {
      avatar = Opacity(opacity: 0.5, child: avatar);
    }

    return SizedBox(
      width: 52,
      child: Column(
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              avatar,
              if (member.isOwner)
                Positioned(
                  top: -3,
                  right: -3,
                  child: Container(
                    width: 16,
                    height: 16,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [Color(0xFFF6C453), Color(0xFFE8940A)],
                      ),
                      shape: BoxShape.circle,
                      border: Border.all(color: background, width: 2),
                    ),
                    alignment: Alignment.center,
                    child: const Icon(
                      Icons.workspace_premium,
                      size: 9,
                      color: Colors.white,
                    ),
                  ),
                ),
              Positioned(
                bottom: -2,
                right: -2,
                child: Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    color: member.online ? tokens.colors.success : tokens.colors.textSecondary,
                    shape: BoxShape.circle,
                    border: Border.all(color: background, width: 2),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          Text(
            member.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 10, color: tokens.colors.textSecondary),
          ),
        ],
      ),
    );
  }
}

/// 房间成员数据模型
class RoomMember {
  const RoomMember({
    required this.name,
    this.color,
    this.isOwner = false,
    this.online = true,
  });

  final String name;
  final Color? color;
  final bool isOwner;
  final bool online;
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
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: Row(
        children: [
          IconButton(
            icon: Icon(
              expanded
                  ? Icons.keyboard_arrow_up_rounded
                  : Icons.keyboard_arrow_down_rounded,
            ),
            tooltip: expanded ? '收起播放区' : '展开播放区',
            color: tokens.colors.textSecondary,
            onPressed: onToggleExpand,
          ),
          const Spacer(),
          RoomGradientPillButton(
            icon: Icons.add,
            label: '点歌',
            enabled: enabled,
            onTap: onAddSong,
          ),
          const SizedBox(width: 6),
        ],
      ),
    );
  }
}

/// 渐变胶囊按钮：房间内的主操作（点歌等）。
class RoomGradientPillButton extends StatelessWidget {
  const RoomGradientPillButton({
    super.key,
    required this.label,
    required this.onTap,
    this.icon,
    this.enabled = true,
  });

  final String label;
  final VoidCallback onTap;
  final IconData? icon;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    return Opacity(
      opacity: enabled ? 1 : 0.5,
      child: Material(
        borderRadius: BorderRadius.circular(999),
        clipBehavior: Clip.antiAlias,
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(999),
          onTap: enabled ? onTap : null,
          child: Ink(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            decoration: BoxDecoration(
              gradient: LinearGradient(colors: [tokens.colors.accent, tokens.colors.accent]),
              borderRadius: BorderRadius.circular(999),
              boxShadow: [
                BoxShadow(
                  color: tokens.colors.accent.withValues(alpha: 0.3),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 16, color: Colors.white),
                  const SizedBox(width: 4),
                ],
                Text(
                  label,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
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

/// 分段切换控件，配合 [DefaultTabController] 使用。
///
/// 样式参照原型：浅色胶囊轨道 + 渐变选中段，审批角标为红色。
class RoomSegmentedTabs extends StatelessWidget {
  const RoomSegmentedTabs({super.key, required this.items});

  /// (标签, 角标数量, 角标是否为警示色)
  final List<(String, int, bool)> items;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final controller = DefaultTabController.of(context);

    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        return Container(
          margin: const EdgeInsets.fromLTRB(18, 6, 18, 6),
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            color: Color.alphaBlend(
              tokens.colors.surfaceVariant.withValues(alpha: 0.55),
              tokens.colors.surface,
            ),
            borderRadius: BorderRadius.circular(13),
            border: Border.all(color: tokens.colors.hairline),
          ),
          child: Row(
            children: [
              for (var i = 0; i < items.length; i++)
                Expanded(child: _segment(context, controller, i, tokens)),
            ],
          ),
        );
      },
    );
  }

  Widget _segment(
    BuildContext context,
    TabController controller,
    int index,
    NoraThemeTokens tokens,
  ) {
    final (label, badge, alert) = items[index];
    final active = controller.index == index;

    final Color badgeColor;
    final Color badgeTextColor;
    if (alert && badge > 0) {
      badgeColor = tokens.colors.danger;
      badgeTextColor = Colors.white;
    } else if (active) {
      badgeColor = Colors.white.withValues(alpha: 0.25);
      badgeTextColor = Colors.white;
    } else {
      badgeColor = tokens.colors.surfaceVariant;
      badgeTextColor = tokens.colors.textSecondary;
    }

    return GestureDetector(
      onTap: () => controller.animateTo(index),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          gradient: active
              ? LinearGradient(colors: [tokens.colors.accent, tokens.colors.accent])
              : null,
          borderRadius: BorderRadius.circular(10),
          boxShadow: active
              ? [
                  BoxShadow(
                    color: tokens.colors.accent.withValues(alpha: 0.3),
                    blurRadius: 10,
                    offset: const Offset(0, 3),
                  ),
                ]
              : null,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: active ? Colors.white : tokens.colors.textSecondary,
              ),
            ),
            if (badge > 0)
              Container(
                margin: const EdgeInsets.only(left: 5),
                constraints: const BoxConstraints(minWidth: 16),
                height: 16,
                padding: const EdgeInsets.symmetric(horizontal: 5),
                decoration: BoxDecoration(
                  color: badgeColor,
                  borderRadius: BorderRadius.circular(999),
                ),
                alignment: Alignment.center,
                child: Text(
                  '$badge',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: badgeTextColor,
                    height: 1.2,
                  ),
                ),
              ),
          ],
        ),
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
    this.action,
  });

  final IconData icon;
  final String title;
  final String? description;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 64,
              color: tokens.colors.textSecondary.withValues(alpha: 0.5),
            ),
            const SizedBox(height: 16),
            Text(
              title,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: tokens.colors.textSecondary,
              ),
            ),
            if (description != null) ...[
              const SizedBox(height: 8),
              Text(
                description!,
                style: TextStyle(
                  fontSize: 13,
                  color: tokens.colors.textSecondary.withValues(alpha: 0.7),
                ),
                textAlign: TextAlign.center,
              ),
            ],
            if (action != null) ...[const SizedBox(height: 18), action!],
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
