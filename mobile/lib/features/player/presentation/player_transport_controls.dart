import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:noramusic/designsystem/glass/nora_liquid_glass.dart';
import 'package:noramusic/designsystem/nora_buttons.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// 播放模式提示浮层的图标。
IconData playbackModeIcon(PlaybackMode mode) => switch (mode) {
  PlaybackMode.sequence => Icons.playlist_play_rounded,
  PlaybackMode.listLoop => Icons.repeat_rounded,
  PlaybackMode.shuffle => Icons.shuffle_rounded,
  PlaybackMode.singleLoop => Icons.repeat_one_rounded,
};

/// 控制区的前景跟随播放场景，场景可以独立于应用主题选择明暗。
Color playerControlForeground(NoraTokens tokens, bool darkBackdrop) {
  if (darkBackdrop) return Colors.white;
  return tokens.brightness == Brightness.light
      ? tokens.colors.textPrimary
      : NoraTokens.lightFallback.colors.textPrimary;
}

Color classicPlayerControlColor(bool darkBackdrop, {bool secondary = false}) {
  if (darkBackdrop) {
    return secondary ? const Color(0xFFAEB3BB) : const Color(0xFFE2E4E8);
  }
  return secondary ? const Color(0xFF555A61) : const Color(0xFF202328);
}

/// 控件的触区可以伸进内容边距，让两端的图标和进度条对齐。
class PlayerControlLayout {
  const PlayerControlLayout._({
    required this.buttonRowInset,
    required this.contentOutset,
    required this.sideTapSize,
    required this.playButtonSize,
    required this.buttonGap,
    required this.trackActionGap,
    this.glassButtonSize,
  });

  factory PlayerControlLayout.forWidth(double width, NoraTokens tokens) {
    final player = tokens.player;
    final playDiameter = player.playButtonSize.clamp(64.0, 68.0);
    final sideTarget = math.min(
      math.max(44.0, tokens.heights.touchTarget),
      math.max(44.0, (width - playDiameter) / 4),
    );
    final buttonsWidth = 4 * sideTarget + playDiameter;
    final scale = math.min(1.0, width / buttonsWidth);
    final sideTapSize = sideTarget * scale;
    final inset = math.min(tokens.space.xxl + tokens.space.xs, width / 4);
    final iconInset = math.max(0.0, (sideTapSize - player.sideIconSize) / 2);
    final freeSpace = math.max(0.0, width - buttonsWidth);
    final rowInset = (inset - iconInset).clamp(0.0, freeSpace / 2);
    final groupSpace = freeSpace - 2 * rowInset;
    // 中央组按可见图标留白计算，剩余空间平分到两侧。
    final coreGap = player.controlGap - (sideTapSize - player.playIconSize) / 2;
    final buttonGap = coreGap.clamp(0.0, groupSpace / 6);
    return PlayerControlLayout._(
      buttonRowInset: rowInset,
      contentOutset: inset - rowInset,
      sideTapSize: sideTapSize,
      playButtonSize: playDiameter * scale,
      buttonGap: buttonGap,
      trackActionGap: groupSpace / 2 - buttonGap,
    );
  }

  factory PlayerControlLayout.classic(double width, NoraTokens tokens) {
    const sideDiameter = 44.0;
    const playDiameter = 66.0;
    const buttonsWidth = 4 * sideDiameter + playDiameter;
    final inset = tokens.space.xxl + tokens.space.xs;
    final tapOutset = ((tokens.heights.touchTarget - sideDiameter) / 2).clamp(
      0.0,
      inset,
    );
    final minimumWidth = 2 * inset + buttonsWidth + 8 * tapOutset;
    final scale = math.min(1.0, width / minimumWidth);
    final visualGap = (width - (2 * inset + buttonsWidth) * scale) / 4;
    final buttonGap = math.max(0.0, visualGap - 2 * tapOutset * scale);
    return PlayerControlLayout._(
      buttonRowInset: (inset - tapOutset) * scale,
      contentOutset: tapOutset * scale,
      sideTapSize: (sideDiameter + 2 * tapOutset) * scale,
      playButtonSize: playDiameter * scale,
      buttonGap: buttonGap,
      trackActionGap: buttonGap,
      glassButtonSize: sideDiameter * scale,
    );
  }

  final double buttonRowInset;
  final double contentOutset;
  final double sideTapSize;
  final double playButtonSize;
  final double buttonGap;

  /// 下一首和播放队列触区之间的间距，用于对齐歌曲操作按钮。
  final double trackActionGap;
  final double? glassButtonSize;
}

/// 播放模式、中央三键与播放队列。
class PlayerTransportControls extends StatelessWidget {
  const PlayerTransportControls({
    super.key,
    required this.mode,
    required this.isPlaying,
    required this.darkBackdrop,
    required this.layout,
    this.isLoading = false,
    this.enabled = true,
    this.onCycleMode,
    this.onPrevious,
    this.onTogglePlay,
    this.onNext,
    this.onShowQueue,
  });

  final PlaybackMode mode;
  final bool isPlaying;
  final bool isLoading;
  final bool enabled;
  final bool darkBackdrop;
  final PlayerControlLayout layout;
  final VoidCallback? onCycleMode;
  final VoidCallback? onPrevious;
  final VoidCallback? onTogglePlay;
  final VoidCallback? onNext;
  final VoidCallback? onShowQueue;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraTokens.of(context);
    final player = tokens.player;
    final canSeek = enabled && !isLoading;
    final glassButtonSize = layout.glassButtonSize;
    final foreground = playerControlForeground(tokens, darkBackdrop);
    final accent = tokens.colors.accent;
    final onAccent = glassButtonSize == null
        ? tokens.colors.textOnAccent
        : Colors.white;
    final modeLabel = switch (mode) {
      PlaybackMode.sequence => '顺序播放',
      PlaybackMode.listLoop => '列表循环',
      PlaybackMode.shuffle => '随机播放',
      PlaybackMode.singleLoop => '单曲循环',
    };

    Widget sideButton(
      IconData icon,
      String tooltip,
      VoidCallback? onPressed, {
      bool secondary = false,
      bool sequence = false,
    }) {
      if (glassButtonSize != null) {
        final color = classicPlayerControlColor(
          darkBackdrop,
          secondary: secondary,
        );
        final tintOpacity = darkBackdrop ? 0.10 : 0.50;
        return NoraGlassIconButton(
          icon: icon,
          size: glassButtonSize,
          minTapSize: layout.sideTapSize,
          iconSize: player.sideIconSize,
          excludeFromBatch: true,
          tooltip: tooltip,
          tint: Colors.white.withValues(
            alpha: tintOpacity * (secondary ? 0.4 : 1),
          ),
          shadows: secondary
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
          color: onPressed == null ? color.withValues(alpha: 0.38) : color,
          onTap: onPressed,
        );
      }
      final iconSize = secondary ? player.sideIconSize : player.playIconSize;
      final color = foreground.withValues(
        alpha: onPressed == null ? 0.30 : (secondary ? 0.65 : 0.92),
      );
      return PlayerControlButton(
        tooltip: tooltip,
        size: layout.sideTapSize,
        foreground: foreground,
        onPressed: onPressed,
        icon: sequence
            ? CustomPaint(
                key: const ValueKey('sequence-playback-icon'),
                size: Size.square(iconSize),
                painter: _SequencePlaybackIconPainter(color),
              )
            : Icon(icon, size: iconSize, color: color),
      );
    }

    final playLabel = isLoading ? '正在加载音频' : (isPlaying ? '暂停' : '播放');
    final togglePlay = canSeek ? onTogglePlay : null;
    final playIcon = isLoading
        ? SizedBox.square(
            dimension: player.playIconSize - tokens.space.xs,
            child: CircularProgressIndicator(strokeWidth: 2.5, color: onAccent),
          )
        : AnimatedSwitcher(
            duration: MotionDurations.resolve(context, MotionDurations.micro),
            transitionBuilder: glassButtonSize == null
                ? AnimatedSwitcher.defaultTransitionBuilder
                : (child, animation) => FadeTransition(
                    opacity: animation,
                    child: ScaleTransition(
                      scale: animation.drive(
                        Tween<double>(
                          begin: 0.82,
                          end: 1.0,
                        ).chain(CurveTween(curve: MotionCurves.micro)),
                      ),
                      child: child,
                    ),
                  ),
            child: Icon(
              isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
              key: ValueKey(isPlaying),
              size: player.playIconSize,
              color: onAccent,
            ),
          );
    final playButton = glassButtonSize == null
        ? PlayerControlButton(
            tooltip: playLabel,
            size: layout.playButtonSize,
            foreground: onAccent,
            fill: enabled ? accent : tokens.colors.textSecondary,
            shadows: canSeek
                ? [
                    BoxShadow(
                      color: accent.withValues(
                        alpha: player.playButtonShadowOpacity,
                      ),
                      blurRadius: player.playButtonShadowBlur,
                      offset: Offset(0, player.playButtonShadowOffsetY),
                    ),
                  ]
                : null,
            onPressed: togglePlay,
            icon: playIcon,
          )
        : _buildGlassPlayButton(tokens, playLabel, playIcon, togglePlay);
    final modeButton = sideButton(
      mode == PlaybackMode.sequence
          ? Icons.east_rounded
          : playbackModeIcon(mode),
      '切换播放模式（$modeLabel）',
      enabled ? onCycleMode : null,
      secondary: true,
      sequence: mode == PlaybackMode.sequence,
    );
    final previousButton = sideButton(
      Icons.skip_previous_rounded,
      '上一首',
      canSeek ? onPrevious : null,
    );
    final nextButton = sideButton(
      Icons.skip_next_rounded,
      '下一首',
      canSeek ? onNext : null,
    );
    final queueButton = sideButton(
      Icons.queue_music_rounded,
      '播放队列',
      enabled ? onShowQueue : null,
      secondary: true,
    );
    Widget group(List<Widget> children) => Row(
      mainAxisSize: MainAxisSize.min,
      spacing: layout.buttonGap,
      children: children,
    );

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: glassButtonSize == null
          ? [
              modeButton,
              group([previousButton, playButton, nextButton]),
              queueButton,
            ]
          : [
              group([modeButton, previousButton]),
              playButton,
              group([nextButton, queueButton]),
            ],
    );
  }

  Widget _buildGlassPlayButton(
    NoraTokens tokens,
    String label,
    Widget icon,
    VoidCallback? onPressed,
  ) {
    final accent = tokens.colors.accent;
    return Semantics(
      button: true,
      enabled: onPressed != null,
      label: label,
      child: NoraLiquidGlassSurface(
        intensity: GlassIntensity.medium,
        isPill: true,
        width: layout.playButtonSize,
        height: layout.playButtonSize,
        lite: onPressed == null,
        interactiveTouch: onPressed != null,
        excludeFromBatch: true,
        refractionBoost: 0.03,
        tint: onPressed != null
            ? accent.withValues(alpha: darkBackdrop ? 0.84 : 0.90)
            : tokens.colors.surfaceSunken.withValues(alpha: 0.55),
        shadows: [
          BoxShadow(
            color: accent.withValues(alpha: darkBackdrop ? 0.30 : 0.20),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
          BoxShadow(
            color: Colors.black.withValues(alpha: darkBackdrop ? 0.26 : 0.08),
            blurRadius: 5,
            offset: const Offset(0, 2),
          ),
        ],
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onPressed == null
                ? null
                : () {
                    HapticFeedback.mediumImpact();
                    onPressed();
                  },
            child: Center(child: icon),
          ),
        ),
      ),
    );
  }
}

/// 按顺序播放图标的 SVG 路径在 24×24 坐标系内绘制。
class _SequencePlaybackIconPainter extends CustomPainter {
  const _SequencePlaybackIconPainter(this.color);

  final Color color;

  static final _path = Path()
    ..moveTo(4, 8)
    ..lineTo(19, 8)
    ..moveTo(16, 5)
    ..lineTo(19, 8)
    ..lineTo(16, 11)
    ..moveTo(4, 16)
    ..lineTo(19, 16)
    ..moveTo(16, 13)
    ..lineTo(19, 16)
    ..lineTo(16, 19);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.save();
    canvas.scale(size.width / 24, size.height / 24);
    canvas.drawPath(_path, paint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _SequencePlaybackIconPainter oldDelegate) =>
      color != oldDelegate.color;
}

/// 播放器下方的图标按钮，保留 Material 的焦点、语义和固定触区。
class PlayerControlButton extends StatelessWidget {
  const PlayerControlButton({
    super.key,
    required this.tooltip,
    required this.size,
    required this.foreground,
    required this.icon,
    required this.onPressed,
    this.isSelected,
    this.fill,
    this.shadows,
  });

  final String tooltip;
  final double size;
  final Color foreground;
  final Widget icon;
  final VoidCallback? onPressed;
  final bool? isSelected;
  final Color? fill;
  final List<BoxShadow>? shadows;

  @override
  Widget build(BuildContext context) {
    final onTap = onPressed;
    final button = IconButton(
      tooltip: tooltip,
      isSelected: isSelected,
      icon: icon,
      onPressed: onTap == null
          ? null
          : () {
              if (fill == null) {
                HapticFeedback.lightImpact();
              } else {
                HapticFeedback.mediumImpact();
              }
              onTap();
            },
      style: IconButton.styleFrom(
        fixedSize: Size.square(size),
        minimumSize: Size.zero,
        padding: EdgeInsets.zero,
        visualDensity: VisualDensity.standard,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        shape: const CircleBorder(),
        backgroundColor: fill,
        disabledBackgroundColor: fill,
        overlayColor: foreground.withValues(alpha: 0.14),
      ),
    );
    if (fill == null) return button;

    return NoraButtonScale(
      enabled: onTap != null,
      pressScale: MotionTokens.of(context).iconPressScale,
      child: DecoratedBox(
        decoration: BoxDecoration(shape: BoxShape.circle, boxShadow: shadows),
        child: button,
      ),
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
    this.classic = false,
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

  final bool classic;

  @override
  State<PlayerProgressBar> createState() => _PlayerProgressBarState();
}

class _PlayerProgressBarState extends State<PlayerProgressBar> {
  bool _isDragging = false;
  double? _dragProgress;

  void _clearDrag() => setState(() {
    _isDragging = false;
    _dragProgress = null;
  });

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
    final classic = widget.classic;
    final foreground = playerControlForeground(tokens, isDark);
    final inactiveTrack = classic
        ? (isDark
              ? Colors.white.withValues(alpha: 0.20)
              : Colors.black.withValues(alpha: 0.12))
        : foreground.withValues(alpha: 0.18);
    final thumbColor = classic || !isDark ? tokens.colors.accent : foreground;
    final thumbSize = classic
        ? 10.0
        : tokens.player.thumbSize.clamp(10.0, 12.0);
    final dragThumbSize = classic
        ? 14.0
        : (thumbSize + tokens.space.xs).clamp(14.0, 16.0);
    final thumbDiameter = _isDragging ? dragThumbSize : thumbSize;
    final thumbSlotSize = classic ? thumbDiameter : dragThumbSize;
    final trackHeight = classic
        ? (_isDragging ? 6.0 : 4.0)
        : tokens.player.progressThickness.clamp(3.0, 4.0);
    final trackRadius = BorderRadius.circular(trackHeight / 2);
    final thumbDuration = MotionDurations.resolve(
      context,
      classic ? const Duration(milliseconds: 150) : tokens.motion.fast,
    );
    final canInteract = widget.enabled && widget.duration > 0;
    final timeColor = classic
        ? (isDark ? const Color(0xFFD4D6DB) : tokens.colors.textSecondary)
        : foreground.withValues(alpha: isDark ? 0.50 : 0.62);

    final timeStyle = tokens.typo.label.copyWith(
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
    final thumb = AnimatedContainer(
      key: const ValueKey('progress-thumb'),
      duration: thumbDuration,
      curve: classic ? Curves.linear : MotionCurves.micro,
      width: thumbDiameter,
      height: thumbDiameter,
      decoration: BoxDecoration(
        color: thumbColor,
        shape: BoxShape.circle,
        border: Border.all(
          color: Colors.white.withValues(alpha: classic ? 1.0 : 0.65),
          width: classic ? 2.0 : 1.8,
        ),
        boxShadow: classic
            ? const [
                BoxShadow(
                  color: Color(0x2E000000),
                  blurRadius: 4,
                  offset: Offset(0, 1),
                ),
              ]
            : [
                BoxShadow(
                  color: thumbColor.withValues(alpha: _isDragging ? 0.36 : 0.24),
                  blurRadius: _isDragging ? tokens.space.sm : 6,
                  offset: const Offset(0, 2),
                ),
              ],
      ),
    );
    final track = SizedBox(
      height: tokens.heights.touchTarget,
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
              _clearDrag();
              HapticFeedback.mediumImpact();
            },
            onTapCancel: _clearDrag,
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
              _clearDrag();
              HapticFeedback.mediumImpact();
            },
            onHorizontalDragCancel: _clearDrag,
            child: Align(
              alignment: const Alignment(0, 0.5),
              child: AnimatedContainer(
                duration: classic ? thumbDuration : Duration.zero,
                height: trackHeight,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Container(
                      decoration: BoxDecoration(
                        color: inactiveTrack,
                        borderRadius: trackRadius,
                      ),
                    ),
                    FractionallySizedBox(
                      widthFactor: currentProgress,
                      child: Container(
                        decoration: BoxDecoration(
                          color: classic || isDark ? thumbColor : null,
                          gradient: classic || isDark
                              ? null
                              : LinearGradient(
                                  colors: [
                                    tokens.colors.accentPress,
                                    thumbColor,
                                  ],
                                ),
                          borderRadius: trackRadius,
                        ),
                      ),
                    ),
                    Positioned(
                      left:
                          (cons.maxWidth * currentProgress - thumbSlotSize / 2)
                              .clamp(
                                0.0,
                                math.max(0.0, cons.maxWidth - thumbSlotSize),
                              ),
                      top: (trackHeight - thumbSlotSize) / 2,
                      child: classic
                          ? thumb
                          : SizedBox.square(
                              dimension: thumbSlotSize,
                              child: Center(child: thumb),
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
          track,
          Row(
            children: [
              Expanded(child: elapsed),
              Expanded(child: total),
            ],
          ),
        ],
      ),
    );
  }
}
