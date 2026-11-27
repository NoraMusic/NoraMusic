import 'dart:math' as math;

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

/// 封面播放页的歌曲操作与五键播控共用的列尺寸。
class PlayerControlLayout {
  const PlayerControlLayout._({
    required this.buttonRowInset,
    required this.tapOutset,
    required this.sideButtonSize,
    required this.playButtonSize,
    required this.sideGap,
  });

  static const _sideDiameter = 44.0;
  static const _playDiameter = 66.0;
  static const _buttonsWidth = 4 * _sideDiameter + _playDiameter;

  factory PlayerControlLayout.forWidth(double width, NoraTokens tokens) {
    final inset = tokens.space.xxl + tokens.space.xs;
    final tapOutset = ((tokens.heights.touchTarget - _sideDiameter) / 2).clamp(
      0.0,
      inset,
    );
    // 四段间距要留出相邻按钮的透明触控边缘。极窄时同比缩小整组尺寸。
    final minimumWidth = 2 * inset + _buttonsWidth + 8 * tapOutset;
    final scale = math.min(1.0, width / minimumWidth);
    final visualGap = (width - (2 * inset + _buttonsWidth) * scale) / 4;
    return PlayerControlLayout._(
      buttonRowInset: (inset - tapOutset) * scale,
      tapOutset: tapOutset * scale,
      sideButtonSize: _sideDiameter * scale,
      playButtonSize: _playDiameter * scale,
      sideGap: math.max(0.0, visualGap - 2 * tapOutset * scale),
    );
  }

  /// 两侧的布局边距，留出透明触区，玻璃圆面落在内容基准线上。
  final double buttonRowInset;
  final double tapOutset;
  final double sideButtonSize;
  final double playButtonSize;
  final double sideGap;

  double get sideTapSize => sideButtonSize + 2 * tapOutset;

  Widget buttonPair(Widget first, Widget second) => Row(
    mainAxisSize: MainAxisSize.min,
    spacing: sideGap,
    children: [first, second],
  );
}

/// 播放控制栏:播放模式 / 上一首 / 播放暂停 / 下一首 / 播放队列。
///
/// 封面页通过 [layout] 将右侧两键与歌曲操作对齐，全屏歌词页使用主题尺寸。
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
    this.layout,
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

  /// 封面页的共用列尺寸。
  final PlayerControlLayout? layout;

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
    final tokens = NoraTokens.of(context);
    final playerTokens = tokens.player;
    final layout = this.layout;
    final sideSize = layout?.sideButtonSize ?? playerTokens.sideButtonSize;
    final sideTapSize = layout?.sideTapSize ?? 48.0;
    final playSize = layout?.playButtonSize ?? playerTokens.playButtonSize;
    final accent = tokens.colors.accent;
    final canSeek = enabled && !isLoading;
    final isDark = darkBackdrop ?? (tokens.brightness == Brightness.dark);

    final modeButton = _TransportButton(
      tooltip: '播放模式',
      icon: playbackModeIcon(mode),
      color: secondaryColor,
      size: sideSize,
      minTapSize: sideTapSize,
      iconSize: playerTokens.sideIconSize,
      darkBackdrop: isDark,
      lighter: layout != null,
      onTap: enabled ? onCycleMode : null,
    );
    final previousButton = _TransportButton(
      tooltip: '上一首',
      icon: Icons.skip_previous_rounded,
      color: primaryColor,
      size: sideSize,
      minTapSize: sideTapSize,
      iconSize: playerTokens.sideIconSize,
      darkBackdrop: isDark,
      onTap: canSeek ? onPrevious : null,
    );
    final playButton = Semantics(
      button: true,
      enabled: canSeek,
      label: isPlaying ? '暂停' : '播放',
      child: NoraLiquidGlassSurface(
        intensity: GlassIntensity.medium,
        isPill: true,
        width: playSize,
        height: playSize,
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
                      transitionBuilder: (child, animation) => FadeTransition(
                        opacity: animation,
                        child: ScaleTransition(
                          scale: Tween<double>(begin: 0.82, end: 1.0).animate(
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
    );
    final nextButton = _TransportButton(
      tooltip: '下一首',
      icon: Icons.skip_next_rounded,
      color: primaryColor,
      size: sideSize,
      minTapSize: sideTapSize,
      iconSize: playerTokens.sideIconSize,
      darkBackdrop: isDark,
      onTap: canSeek ? onNext : null,
    );
    final queueButton = _TransportButton(
      tooltip: '播放队列',
      icon: Icons.queue_music_rounded,
      color: secondaryColor,
      size: sideSize,
      minTapSize: sideTapSize,
      iconSize: playerTokens.sideIconSize,
      darkBackdrop: isDark,
      lighter: layout != null,
      onTap: enabled ? onShowQueue : null,
    );

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: layout == null
          ? [modeButton, previousButton, playButton, nextButton, queueButton]
          : [
              layout.buttonPair(modeButton, previousButton),
              playButton,
              layout.buttonPair(nextButton, queueButton),
            ],
    );
  }
}

/// 全屏歌词页底部控制区：进度条与播放控制栏。
class PlayerControlsSection extends StatelessWidget {
  /// 创建底部控制区;[progress] 与 [controls] 由调用方按页面主题提供。
  const PlayerControlsSection({
    super.key,
    required this.progress,
    required this.controls,
  });

  /// 进度条部件。
  final Widget progress;

  /// 播放控制栏,通常是 [PlayerTransportControls]。
  final Widget controls;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraTokens.of(context);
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
    required this.minTapSize,
    required this.iconSize,
    required this.darkBackdrop,
    required this.onTap,
    this.lighter = false,
  });

  final String tooltip;
  final IconData icon;
  final Color color;
  final double size;
  final double minTapSize;
  final double iconSize;
  final bool darkBackdrop;
  final VoidCallback? onTap;
  final bool lighter;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraTokens.of(context);
    final tintOpacity = darkBackdrop ? 0.10 : 0.50;
    return NoraGlassIconButton(
      icon: icon,
      size: size,
      minTapSize: minTapSize,
      iconSize: iconSize,
      excludeFromBatch: true,
      tooltip: tooltip,
      semanticLabel: tooltip,
      tint: Colors.white.withValues(alpha: tintOpacity * (lighter ? 0.4 : 1)),
      shadows: lighter
          ? [
              BoxShadow(
                color: tokens.colors.shadow.withValues(
                  alpha: tokens.colors.shadow.a * 0.25,
                ),
                blurRadius: tokens.space.xs,
                offset: Offset(0, tokens.space.xxs),
              ),
            ]
          : null,
      color: onTap == null ? color.withValues(alpha: 0.38) : color,
      onTap: onTap,
    );
  }
}

/// 播放页与歌词页共用的进度条，拖动时预览目标时间。
class PlayerProgressBar extends StatefulWidget {
  /// 创建统一进度条。
  const PlayerProgressBar({
    super.key,
    required this.current,
    required this.duration,
    required this.onSeek,
    this.enabled = true,
    this.darkBackdrop,
    this.stacked = false,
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

  /// 在轨道下方分列时间，轨道占满整行。
  final bool stacked;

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
    final tokens = NoraTokens.of(context);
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

    final timeStyle = tokens.typo.label.copyWith(
      fontSize: widget.stacked ? null : 13,
      color: timeColor,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final elapsed = Text(
      _fmt(displayTime),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: timeStyle,
    );
    final total = Text(
      widget.duration > 0 ? _fmt(widget.duration) : '--:--',
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      textAlign: TextAlign.right,
      style: timeStyle,
    );
    final track = SizedBox(
      height: widget.stacked ? tokens.heights.touchTarget : 48,
      child: LayoutBuilder(
        builder: (context, cons) {
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (d) {
              final progress = (d.localPosition.dx / cons.maxWidth).clamp(
                0.0,
                1.0,
              );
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
              final progress = (d.localPosition.dx / cons.maxWidth).clamp(
                0.0,
                1.0,
              );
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
            child: Align(
              alignment: widget.stacked
                  ? const Alignment(0, 0.5)
                  : Alignment.center,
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
                          (cons.maxWidth * currentProgress - thumbDiameter / 2)
                              .clamp(
                                0.0,
                                (cons.maxWidth - thumbDiameter).clamp(
                                  0.0,
                                  double.infinity,
                                ),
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
                          border: Border.all(color: Colors.white, width: 2.0),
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
    );

    return IgnorePointer(
      ignoring: !canInteract,
      child: Column(
        children: [
          if (widget.stacked) ...[
            track,
            Row(
              children: [
                Expanded(child: elapsed),
                Expanded(child: total),
              ],
            ),
          ] else ...[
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
                          borderRadius: BorderRadius.circular(
                            tokens.shape.pill,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: tokens.colors.accent.withValues(
                                alpha: 0.30,
                              ),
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
                elapsed,
                SizedBox(width: tokens.space.sm),
                Expanded(child: track),
                SizedBox(width: tokens.space.sm),
                total,
              ],
            ),
          ],
        ],
      ),
    );
  }
}
