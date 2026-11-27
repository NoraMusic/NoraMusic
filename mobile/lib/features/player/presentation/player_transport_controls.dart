import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:noramusic/designsystem/glass/nora_liquid_glass.dart';
import 'package:noramusic/designsystem/nora_buttons.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// 播放模式对应的图标,封面页与歌词页共用。
IconData playbackModeIcon(PlaybackMode mode) => switch (mode) {
  PlaybackMode.sequence => Icons.playlist_play_rounded,
  PlaybackMode.listLoop => Icons.repeat_rounded,
  PlaybackMode.shuffle => Icons.shuffle_rounded,
  PlaybackMode.singleLoop => Icons.repeat_one_rounded,
};

/// 播放控制栏:播放模式 / 上一首 / 播放暂停 / 下一首 / 播放队列。
///
/// 封面页与全屏歌词页共用同一份实现;按钮尺寸、图标大小与播放键阴影
/// 全部读取 [NoraPlayerTokens](playButtonSize / sideButtonSize /
/// playIconSize / sideIconSize / playButtonShadow*),主题在任意一处
/// (内置主题表、JSON 主题包)覆盖这些参数时两页同时生效。
/// 颜色由调用方按各自背景明暗传入。
class PlayerTransportControls extends StatelessWidget {
  /// 创建播放控制栏;回调为空或 [enabled] 为 false 时对应按钮禁用。
  const PlayerTransportControls({
    super.key,
    required this.mode,
    required this.isPlaying,
    required this.primaryColor,
    required this.secondaryColor,
    this.darkBackdrop,
    this.isLoading = false,
    this.enabled = true,
    this.onCycleMode,
    this.onPrevious,
    this.onTogglePlay,
    this.onNext,
    this.onShowQueue,
  });

  /// 当前播放模式,决定播放模式按钮的图标。
  final PlaybackMode mode;
  /// 是否正在播放,决定中央按钮显示暂停还是播放图标。
  final bool isPlaying;
  /// 音频是否加载中;为 true 时中央按钮转为转圈指示并禁止切换。
  final bool isLoading;

  /// 是否有可操作的播放内容;为 false 时所有按钮禁用。
  final bool enabled;

  /// 主控件颜色(上一首/下一首)。
  final Color primaryColor;

  /// 次控件颜色(播放模式/播放队列)。
  final Color secondaryColor;

  /// 背景是否偏暗；为空时跟随当前主题亮度。
  final bool? darkBackdrop;

  /// 播放模式切换回调。
  final VoidCallback? onCycleMode;
  /// 上一首回调。
  final VoidCallback? onPrevious;
  /// 播放/暂停切换回调。
  final VoidCallback? onTogglePlay;
  /// 下一首回调。
  final VoidCallback? onNext;
  /// 打开播放队列回调。
  final VoidCallback? onShowQueue;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final playerTokens = tokens.player;
    final accent = tokens.colors.accent;
    final canSeek = enabled && !isLoading;
    final isDark = darkBackdrop ?? (tokens.brightness == Brightness.dark);

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        _TransportButton(
          tooltip: '播放模式',
          icon: playbackModeIcon(mode),
          color: secondaryColor,
          size: playerTokens.sideButtonSize,
          iconSize: playerTokens.sideIconSize,
          darkBackdrop: isDark,
          onTap: enabled ? onCycleMode : null,
        ),
        _TransportButton(
          tooltip: '上一首',
          icon: Icons.skip_previous_rounded,
          color: primaryColor,
          size: playerTokens.sideButtonSize,
          iconSize: playerTokens.sideIconSize,
          darkBackdrop: isDark,
          onTap: canSeek ? onPrevious : null,
        ),
        Semantics(
          button: true,
          enabled: canSeek,
          label: isPlaying ? '暂停' : '播放',
          child: NoraLiquidGlassSurface(
            intensity: GlassIntensity.medium,
            isPill: true,
            width: playerTokens.playButtonSize,
            height: playerTokens.playButtonSize,
            lite: !canSeek,
            interactiveTouch: canSeek,
            excludeFromBatch: true,
            refractionBoost: 0.03,
            tint: canSeek
                ? accent.withValues(alpha: isDark ? 0.84 : 0.90)
                : tokens.colors.surfaceSunken.withValues(alpha: 0.55),
            shadows: [
              BoxShadow(
                color: accent.withValues(alpha: isDark ? 0.30 : 0.20),
                blurRadius: 16,
                offset: const Offset(0, 6),
              ),
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.26 : 0.08),
                blurRadius: 5,
                offset: const Offset(0, 2),
              ),
            ],
            child: Material(
              type: MaterialType.transparency,
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: canSeek
                    ? () {
                        HapticFeedback.mediumImpact();
                        onTogglePlay?.call();
                      }
                    : null,
                child: Center(
                  child: isLoading
                      ? SizedBox(
                          width: playerTokens.playIconSize - 4,
                          height: playerTokens.playIconSize - 4,
                          child: const CircularProgressIndicator(
                            strokeWidth: 2.5,
                            valueColor: AlwaysStoppedAnimation(Colors.white),
                          ),
                        )
                      : AnimatedSwitcher(
                          duration: const Duration(milliseconds: 160),
                          transitionBuilder: (child, animation) =>
                              FadeTransition(
                                opacity: animation,
                                child: ScaleTransition(
                                  scale: Tween<double>(begin: 0.82, end: 1.0)
                                      .animate(
                                        CurvedAnimation(
                                          parent: animation,
                                          curve: Curves.easeOutCubic,
                                        ),
                                      ),
                                  child: child,
                                ),
                              ),
                          child: Icon(
                            isPlaying
                                ? Icons.pause_rounded
                                : Icons.play_arrow_rounded,
                            key: ValueKey(isPlaying),
                            size: playerTokens.playIconSize,
                            color: Colors.white,
                          ),
                        ),
                ),
              ),
            ),
          ),
        ),
        _TransportButton(
          tooltip: '下一首',
          icon: Icons.skip_next_rounded,
          color: primaryColor,
          size: playerTokens.sideButtonSize,
          iconSize: playerTokens.sideIconSize,
          darkBackdrop: isDark,
          onTap: canSeek ? onNext : null,
        ),
        _TransportButton(
          tooltip: '播放队列',
          icon: Icons.queue_music_rounded,
          color: secondaryColor,
          size: playerTokens.sideButtonSize,
          iconSize: playerTokens.sideIconSize,
          darkBackdrop: isDark,
          onTap: enabled ? onShowQueue : null,
        ),
      ],
    );
  }
}

/// 播放页底部控制区:进度条 + 播放控制栏。
///
/// 封面页与全屏歌词页共用同一份布局,左右边距、进度条与按钮的间距、
/// 底部留白完全一致;控件应钉在页面底部(上方内容用 Expanded 撑开)。
class PlayerControlsSection extends StatelessWidget {
  /// 创建底部控制区;[progress] 与 [controls] 由调用方按页面主题提供。
  const PlayerControlsSection({
    super.key,
    required this.progress,
    required this.controls,
  });

  /// 进度条部件(封面页与歌词页样式可不同,位置与间距一致)。
  final Widget progress;

  /// 播放控制栏,通常是 [PlayerTransportControls]。
  final Widget controls;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final playerTokens = tokens.player;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        tokens.space.lg,
        tokens.space.sm,
        tokens.space.lg,
        playerTokens.topBarPaddingBottom + tokens.space.huge + tokens.space.xs,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          progress,
          SizedBox(height: tokens.space.sm),
          controls,
        ],
      ),
    );
  }
}

/// 控制栏两侧的液态玻璃图标按钮:统一处理尺寸、颜色、禁用态与无障碍标签。
class _TransportButton extends StatelessWidget {
  /// 创建侧按钮;[onTap] 为空即表示禁用(图标降透明度)。
  const _TransportButton({
    required this.tooltip,
    required this.icon,
    required this.color,
    required this.size,
    required this.iconSize,
    required this.darkBackdrop,
    required this.onTap,
  });

  final String tooltip;
  final IconData icon;
  final Color color;
  final double size;
  final double iconSize;
  final bool darkBackdrop;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return NoraGlassIconButton(
      icon: icon,
      size: size,
      minTapSize: 48,
      iconSize: iconSize,
      excludeFromBatch: true,
      tooltip: tooltip,
      semanticLabel: tooltip,
      tint: darkBackdrop
          ? Colors.white.withValues(alpha: 0.10)
          : Colors.white.withValues(alpha: 0.50),
      color: onTap == null ? color.withValues(alpha: 0.38) : color,
      onTap: onTap,
    );
  }
}

/// 播放页与歌词页共用的统一进度条:
/// 胶囊轨道 + 实心红宝石白边滑块 + 拖动时间气泡 + 等宽数字时间戳。
class PlayerProgressBar extends StatefulWidget {
  /// 创建统一进度条。
  const PlayerProgressBar({
    super.key,
    required this.current,
    required this.duration,
    required this.onSeek,
    this.enabled = true,
    this.darkBackdrop,
  });

  /// 当前播放进度(秒)。
  final int current;

  /// 全曲时长(秒)。
  final int duration;

  /// 松手后的 seek 回调,参数为目标进度比例(0–1)。
  final ValueChanged<double> onSeek;

  /// 是否允许拖拽/点按 seek。
  final bool enabled;

  /// 背景是否偏暗；为空时跟随当前主题亮度。
  final bool? darkBackdrop;

  @override
  State<PlayerProgressBar> createState() => _PlayerProgressBarState();
}

class _PlayerProgressBarState extends State<PlayerProgressBar> {
  bool _isDragging = false;
  double? _dragProgress;

  String _fmt(int sec) {
    final safe = sec < 0 ? 0 : sec;
    final m = safe ~/ 60;
    final s = safe % 60;
    return '$m:${s.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final isDark =
        widget.darkBackdrop ?? (tokens.brightness == Brightness.dark);
    final currentProgress =
        _dragProgress ??
        (widget.duration <= 0
            ? 0.0
            : (widget.current / widget.duration).clamp(0.0, 1.0));
    final displayTime = _isDragging
        ? (widget.duration * currentProgress).round()
        : widget.current;
    final timeColor = isDark
        ? const Color(0xFFD4D6DB)
        : tokens.colors.textSecondary;
    final inactiveTrack = isDark
        ? Colors.white.withValues(alpha: 0.20)
        : Colors.black.withValues(alpha: 0.12);
    final thumbDiameter = _isDragging ? 14.0 : 10.0;
    final trackHeight = _isDragging ? 6.0 : 4.0;
    final canInteract = widget.enabled && widget.duration > 0;

    return IgnorePointer(
      ignoring: !canInteract,
      child: Column(
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            curve: Curves.easeOutCubic,
            height: _isDragging ? 30 : 0,
            child: _isDragging
                ? Center(
                    child: Container(
                      padding: EdgeInsets.symmetric(
                        horizontal: tokens.space.md,
                        vertical: tokens.space.xs,
                      ),
                      decoration: BoxDecoration(
                        color: tokens.colors.accent,
                        borderRadius: BorderRadius.circular(tokens.shape.pill),
                        boxShadow: [
                          BoxShadow(
                            color: tokens.colors.accent.withValues(alpha: 0.30),
                            blurRadius: 12,
                            offset: const Offset(0, 3),
                          ),
                        ],
                      ),
                      child: Text(
                        _fmt(displayTime),
                        style: tokens.typo.caption.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w600,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  )
                : const SizedBox.shrink(),
          ),
          Row(
            children: [
              Text(
                _fmt(displayTime),
                style: tokens.typo.label.copyWith(
                  fontSize: 13,
                  color: timeColor,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              SizedBox(width: tokens.space.sm),
              Expanded(
                child: SizedBox(
                  height: 48,
                  child: LayoutBuilder(
                    builder: (context, cons) {
                      return GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTapDown: (d) {
                          final progress = (d.localPosition.dx / cons.maxWidth)
                              .clamp(0.0, 1.0);
                          setState(() {
                            _isDragging = true;
                            _dragProgress = progress;
                          });
                          HapticFeedback.lightImpact();
                        },
                        onTapUp: (d) {
                          final progress = _dragProgress ?? 0.0;
                          widget.onSeek(progress);
                          setState(() {
                            _isDragging = false;
                            _dragProgress = null;
                          });
                          HapticFeedback.mediumImpact();
                        },
                        onTapCancel: () {
                          setState(() {
                            _isDragging = false;
                            _dragProgress = null;
                          });
                        },
                        onHorizontalDragStart: (d) {
                          setState(() => _isDragging = true);
                          HapticFeedback.lightImpact();
                        },
                        onHorizontalDragUpdate: (d) {
                          final progress = (d.localPosition.dx / cons.maxWidth)
                              .clamp(0.0, 1.0);
                          setState(() => _dragProgress = progress);
                        },
                        onHorizontalDragEnd: (d) {
                          final progress = _dragProgress ?? 0.0;
                          widget.onSeek(progress);
                          setState(() {
                            _isDragging = false;
                            _dragProgress = null;
                          });
                          HapticFeedback.mediumImpact();
                        },
                        child: Center(
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 150),
                            height: trackHeight,
                            child: Stack(
                              clipBehavior: Clip.none,
                              children: [
                                Container(
                                  decoration: BoxDecoration(
                                    color: inactiveTrack,
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                ),
                                FractionallySizedBox(
                                  widthFactor: currentProgress,
                                  child: Container(
                                    decoration: BoxDecoration(
                                      color: tokens.colors.accent,
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                  ),
                                ),
                                Positioned(
                                  left:
                                      (cons.maxWidth * currentProgress -
                                              thumbDiameter / 2)
                                          .clamp(
                                            0.0,
                                            (cons.maxWidth - thumbDiameter)
                                                .clamp(0.0, double.infinity),
                                          ),
                                  top: (trackHeight - thumbDiameter) / 2,
                                  child: AnimatedContainer(
                                    duration: const Duration(milliseconds: 150),
                                    key: const ValueKey('progress-thumb'),
                                    width: thumbDiameter,
                                    height: thumbDiameter,
                                    decoration: BoxDecoration(
                                      color: tokens.colors.accent,
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                        color: Colors.white,
                                        width: 2.0,
                                      ),
                                      boxShadow: const [
                                        BoxShadow(
                                          color: Color(0x2E000000),
                                          blurRadius: 4,
                                          offset: Offset(0, 1),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
              SizedBox(width: tokens.space.sm),
              Text(
                widget.duration > 0 ? _fmt(widget.duration) : '--:--',
                style: tokens.typo.label.copyWith(
                  fontSize: 13,
                  color: timeColor,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
