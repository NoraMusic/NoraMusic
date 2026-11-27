import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';
import 'package:noramusic/designsystem/glass/glass_card.dart';

/// 歌词页的异常/空态提示:展示说明文字与一个带按压缩放反馈的重试按钮。
class PlayerLyricsStatus extends StatefulWidget {
  /// 创建歌词状态提示;[message] 为提示文案,[onRetry] 为点击重试的回调。
  const PlayerLyricsStatus({
    super.key,
    required this.message,
    required this.onRetry,
    this.padding = const EdgeInsets.symmetric(vertical: 80, horizontal: 24),
  });

  /// 提示文案(如"未找到歌词"或加载失败原因)。
  final String message;
  /// 点击重试按钮时触发的重新拉取歌词回调。
  final VoidCallback onRetry;

  /// 根据容纳提示的歌词视口调整留白。
  final EdgeInsetsGeometry padding;

  @override
  State<PlayerLyricsStatus> createState() => _PlayerLyricsStatusState();
}

/// [PlayerLyricsStatus] 的状态:驱动重试按钮按下/抬起时的缩放动画。
class _PlayerLyricsStatusState extends State<PlayerLyricsStatus>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _scaleAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 100),
    );
    _scaleAnimation = Tween<double>(begin: 1.0, end: 0.96).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeOut),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    return Padding(
      padding: widget.padding,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.music_note_outlined,
            size: 48,
            color: tokens.colors.textSecondary.withValues(alpha: 0.4),
          ),
          const SizedBox(height: 16),
          Text(
            widget.message,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 15,
              color: tokens.colors.textSecondary,
            ),
          ),
          const SizedBox(height: 20),
          GestureDetector(
            onTapDown: (_) {
              HapticFeedback.lightImpact();
              _controller.forward();
            },
            onTapUp: (_) => _controller.reverse(),
            onTapCancel: () => _controller.reverse(),
            onTap: widget.onRetry,
            child: ScaleTransition(
              scale: _scaleAnimation,
              child: GlassCard(
                intensity: GlassIntensity.medium,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 10,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ShaderMask(
                        shaderCallback: (bounds) => LinearGradient(
                          colors: [tokens.colors.accent, tokens.colors.accentPress],
                        ).createShader(bounds),
                        child: const Icon(
                          Icons.refresh,
                          size: 20,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '重试',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: tokens.colors.textPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
