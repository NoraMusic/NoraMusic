import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:noramusic/designsystem/animations/pressable_widget.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// 播放模式对应的图标,封面页与歌词页共用。
IconData playbackModeIcon(PlaybackMode mode) => switch (mode) {
  PlaybackMode.sequence => Icons.repeat_one_rounded,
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

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        _TransportButton(
          tooltip: '播放模式',
          icon: playbackModeIcon(mode),
          color: secondaryColor,
          size: playerTokens.sideButtonSize,
          iconSize: playerTokens.sideIconSize,
          onTap: enabled ? onCycleMode : null,
        ),
        _TransportButton(
          tooltip: '上一首',
          icon: Icons.skip_previous_rounded,
          color: primaryColor,
          size: playerTokens.sideButtonSize,
          iconSize: playerTokens.sideIconSize,
          onTap: canSeek ? onPrevious : null,
        ),
        PressableWidget(
          enabled: canSeek,
          onTap: canSeek
              ? () {
                  HapticFeedback.mediumImpact();
                  onTogglePlay?.call();
                }
              : null,
          child: Container(
            width: playerTokens.playButtonSize,
            height: playerTokens.playButtonSize,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color.lerp(accent, Colors.white, 0.08)!,
                  Color.lerp(accent, Colors.black, 0.1)!,
                ],
              ),
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: accent.withValues(
                    alpha: playerTokens.playButtonShadowOpacity,
                  ),
                  blurRadius: playerTokens.playButtonShadowBlur,
                  offset: Offset(0, playerTokens.playButtonShadowOffsetY),
                ),
              ],
            ),
            alignment: Alignment.center,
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
                    duration: const Duration(milliseconds: 200),
                    transitionBuilder: (child, animation) =>
                        ScaleTransition(scale: animation, child: child),
                    child: Icon(
                      isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                      key: ValueKey(isPlaying),
                      size: playerTokens.playIconSize,
                      color: Colors.white,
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
          onTap: canSeek ? onNext : null,
        ),
        _TransportButton(
          tooltip: '播放队列',
          icon: Icons.queue_music_rounded,
          color: secondaryColor,
          size: playerTokens.sideButtonSize,
          iconSize: playerTokens.sideIconSize,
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

/// 控制栏两侧的图标按钮:统一处理尺寸、颜色、禁用态与无障碍标签。
class _TransportButton extends StatelessWidget {
  /// 创建侧按钮;[onTap] 为空即表示禁用(图标降透明度)。
  const _TransportButton({
    required this.tooltip,
    required this.icon,
    required this.color,
    required this.size,
    required this.iconSize,
    required this.onTap,
  });

  final String tooltip;
  final IconData icon;
  final Color color;
  final double size;
  final double iconSize;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: tooltip,
      child: PressableWidget(
        enabled: onTap != null,
        onTap: onTap,
        child: SizedBox(
          width: size,
          height: size,
          child: Icon(
            icon,
            size: iconSize,
            color: onTap == null ? color.withValues(alpha: 0.38) : color,
          ),
        ),
      ),
    );
  }
}
