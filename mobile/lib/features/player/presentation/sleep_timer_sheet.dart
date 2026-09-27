import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/designsystem/glass/glass_card.dart';
import 'package:noramusic/designsystem/nora_theme.dart';

/// Sleep timer bottom sheet
void showSleepTimerSheet(BuildContext context) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (context) => const _SleepTimerSheet(),
  );
}

class _SleepTimerSheet extends ConsumerStatefulWidget {
  const _SleepTimerSheet();

  @override
  ConsumerState<_SleepTimerSheet> createState() => _SleepTimerSheetState();
}

class _SleepTimerSheetState extends ConsumerState<_SleepTimerSheet>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  Timer? _countdownTimer;
  int? _remainingSeconds;
  int _selectedMinutes = 30;

  final _presetMinutes = [15, 30, 45, 60, 90];

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 400),
    );
    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    _countdownTimer?.cancel();
    super.dispose();
  }

  void _startTimer() {
    HapticFeedback.mediumImpact();
    setState(() {
      _remainingSeconds = _selectedMinutes * 60;
    });

    _countdownTimer?.cancel();
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }

      setState(() {
        if (_remainingSeconds! > 0) {
          _remainingSeconds = _remainingSeconds! - 1;
        } else {
          timer.cancel();
          _remainingSeconds = null;
          // TODO: Stop playback
          Navigator.pop(context);
        }
      });
    });
  }

  void _cancelTimer() {
    HapticFeedback.lightImpact();
    _countdownTimer?.cancel();
    setState(() {
      _remainingSeconds = null;
    });
  }

  String _formatTime(int seconds) {
    final minutes = seconds ~/ 60;
    final secs = seconds % 60;
    return '${minutes.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    final isActive = _remainingSeconds != null;

    return SlideTransition(
      position: Tween<Offset>(
        begin: const Offset(0, 1),
        end: Offset.zero,
      ).animate(CurvedAnimation(
        parent: _controller,
        curve: Curves.easeOutCubic,
      )),
      child: Container(
        decoration: BoxDecoration(
          color: ext.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Drag handle
                Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: ext.surfaceVariant,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(height: 20),
                // Title
                Row(
                  children: [
                    ShaderMask(
                      shaderCallback: (bounds) => LinearGradient(
                        colors: [ext.accent, ext.accentSecondary],
                      ).createShader(bounds),
                      child: const Icon(
                        Icons.bedtime,
                        size: 28,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      '睡眠定时',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        color: ext.textPrimary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                // Active timer display
                if (isActive) ...[
                  GlassCard(
                    intensity: GlassIntensity.medium,
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        children: [
                          Text(
                            '剩余时间',
                            style: TextStyle(
                              fontSize: 14,
                              color: ext.textSecondary,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            _formatTime(_remainingSeconds!),
                            style: TextStyle(
                              fontSize: 48,
                              fontWeight: FontWeight.w700,
                              foreground: Paint()
                                ..shader = LinearGradient(
                                  colors: [ext.accent, ext.accentSecondary],
                                ).createShader(const Rect.fromLTWH(0, 0, 200, 60)),
                            ),
                          ),
                          const SizedBox(height: 20),
                          _buildActionButton(
                            ext,
                            label: '取消定时',
                            icon: Icons.cancel_outlined,
                            onTap: _cancelTimer,
                            gradient: false,
                          ),
                        ],
                      ),
                    ),
                  ),
                ] else ...[
                  // Preset selection
                  Text(
                    '选择时长',
                    style: TextStyle(
                      fontSize: 14,
                      color: ext.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    alignment: WrapAlignment.center,
                    children: _presetMinutes.map((minutes) {
                      final selected = _selectedMinutes == minutes;
                      return _TimeChip(
                        label: '$minutes分钟',
                        selected: selected,
                        onTap: () {
                          HapticFeedback.selectionClick();
                          setState(() => _selectedMinutes = minutes);
                        },
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 24),
                  // Custom time slider
                  GlassCard(
                    intensity: GlassIntensity.light,
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                '自定义时长',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: ext.textPrimary,
                                ),
                              ),
                              Text(
                                '$_selectedMinutes分钟',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  foreground: Paint()
                                    ..shader = LinearGradient(
                                      colors: [ext.accent, ext.accentSecondary],
                                    ).createShader(const Rect.fromLTWH(0, 0, 100, 20)),
                                ),
                              ),
                            ],
                          ),
                          SliderTheme(
                            data: SliderThemeData(
                              trackHeight: 4,
                              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 8),
                              overlayShape: const RoundSliderOverlayShape(overlayRadius: 16),
                              activeTrackColor: ext.accent,
                              inactiveTrackColor: ext.surfaceVariant,
                              thumbColor: Colors.white,
                              overlayColor: ext.accent.withValues(alpha: 0.2),
                            ),
                            child: Slider(
                              value: _selectedMinutes.toDouble(),
                              min: 5,
                              max: 120,
                              divisions: 23,
                              onChanged: (value) {
                                HapticFeedback.selectionClick();
                                setState(() => _selectedMinutes = value.round());
                              },
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                  // Start button
                  _buildActionButton(
                    ext,
                    label: '开始定时',
                    icon: Icons.check,
                    onTap: _startTimer,
                    gradient: true,
                  ),
                ],
                const SizedBox(height: 8),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildActionButton(
    NoraThemeExtension ext, {
    required String label,
    required IconData icon,
    required VoidCallback onTap,
    required bool gradient,
  }) {
    return _PressableButton(
      onTap: onTap,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 16),
        decoration: BoxDecoration(
          gradient: gradient
              ? LinearGradient(
                  colors: [ext.accent, ext.accentSecondary],
                )
              : null,
          color: gradient ? null : ext.surfaceVariant.withValues(alpha: 0.5),
          borderRadius: BorderRadius.circular(16),
          boxShadow: gradient
              ? [
                  BoxShadow(
                    color: ext.accent.withValues(alpha: 0.3),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ]
              : null,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 20,
              color: gradient ? Colors.white : ext.textPrimary,
            ),
            const SizedBox(width: 8),
            Text(
              label,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: gradient ? Colors.white : ext.textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TimeChip extends StatefulWidget {
  const _TimeChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_TimeChip> createState() => _TimeChipState();
}

class _TimeChipState extends State<_TimeChip>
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
    _scaleAnimation = Tween<double>(begin: 1.0, end: 0.94).animate(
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
    final ext = NoraThemeExtension.of(context);

    return GestureDetector(
      onTapDown: (_) => _controller.forward(),
      onTapUp: (_) => _controller.reverse(),
      onTapCancel: () => _controller.reverse(),
      onTap: widget.onTap,
      child: ScaleTransition(
        scale: _scaleAnimation,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          decoration: BoxDecoration(
            gradient: widget.selected
                ? LinearGradient(
                    colors: [ext.accent, ext.accentSecondary],
                  )
                : null,
            color: widget.selected
                ? null
                : ext.surfaceVariant.withValues(alpha: 0.5),
            borderRadius: BorderRadius.circular(20),
            boxShadow: widget.selected
                ? [
                    BoxShadow(
                      color: ext.accent.withValues(alpha: 0.3),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ]
                : null,
          ),
          child: Text(
            widget.label,
            style: TextStyle(
              fontSize: 15,
              fontWeight: widget.selected ? FontWeight.w700 : FontWeight.w600,
              color: widget.selected ? Colors.white : ext.textPrimary,
            ),
          ),
        ),
      ),
    );
  }
}

class _PressableButton extends StatefulWidget {
  const _PressableButton({
    required this.onTap,
    required this.child,
  });

  final VoidCallback onTap;
  final Widget child;

  @override
  State<_PressableButton> createState() => _PressableButtonState();
}

class _PressableButtonState extends State<_PressableButton>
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
    return GestureDetector(
      onTapDown: (_) => _controller.forward(),
      onTapUp: (_) => _controller.reverse(),
      onTapCancel: () => _controller.reverse(),
      onTap: widget.onTap,
      child: ScaleTransition(
        scale: _scaleAnimation,
        child: widget.child,
      ),
    );
  }
}
