import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';
import 'package:noramusic/designsystem/glass/glass_card.dart';

class PlayerLyricsStatus extends StatefulWidget {
  const PlayerLyricsStatus({
    super.key,
    required this.message,
    required this.onRetry,
  });

  final String message;
  final VoidCallback onRetry;

  @override
  State<PlayerLyricsStatus> createState() => _PlayerLyricsStatusState();
}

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
      padding: const EdgeInsets.symmetric(vertical: 80, horizontal: 24),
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
