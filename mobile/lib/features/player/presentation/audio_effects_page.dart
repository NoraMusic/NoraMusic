import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/designsystem/glass/glass_card.dart';
import 'package:noramusic/designsystem/nora_backdrop.dart';
import 'package:noramusic/designsystem/nora_theme.dart';

/// Audio effects page with equalizer and audio enhancements
class AudioEffectsPage extends ConsumerStatefulWidget {
  const AudioEffectsPage({super.key});

  @override
  ConsumerState<AudioEffectsPage> createState() => _AudioEffectsPageState();
}

class _AudioEffectsPageState extends ConsumerState<AudioEffectsPage>
    with SingleTickerProviderStateMixin {
  late AnimationController _entranceController;

  // EQ bands (Hz, dB)
  final _eqBands = <String, double>{
    '60': 0.0,
    '230': 0.0,
    '910': 0.0,
    '3.6k': 0.0,
    '14k': 0.0,
  };

  // Audio effects
  double _bassBoost = 0.0;
  double _virtualizer = 0.0;
  bool _loudnessEnhancer = false;

  @override
  void initState() {
    super.initState();
    _entranceController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 400),
    );
    _entranceController.forward();
  }

  @override
  void dispose() {
    _entranceController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);

    return Scaffold(
      body: NoraPageBackdrop(
        child: SafeArea(
          child: FadeTransition(
            opacity: _entranceController,
            child: Column(
              children: [
                // Header
                _buildHeader(context, ext),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 100),
                    children: [
                      // EQ Presets
                      _buildPresets(ext),
                      const SizedBox(height: 24),
                      // EQ Sliders
                      _buildEqualizer(ext),
                      const SizedBox(height: 24),
                      // Audio Effects
                      _buildAudioEffects(ext),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context, NoraThemeExtension ext) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: GlassCard(
        intensity: GlassIntensity.medium,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            children: [
              _PressableIcon(
                icon: Icons.arrow_back,
                size: 40,
                onTap: () => Navigator.pop(context),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  '音效设置',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: ext.textPrimary,
                  ),
                ),
              ),
              _PressableIcon(
                icon: Icons.refresh,
                size: 40,
                onTap: _resetAll,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPresets(NoraThemeExtension ext) {
    final presets = ['流行', '摇滚', '爵士', '古典', '电子', '嘻哈'];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 12),
          child: Text(
            '预设',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: ext.textPrimary,
            ),
          ),
        ),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: presets.map((preset) {
            return _PresetChip(
              label: preset,
              selected: false,
              onTap: () => _applyPreset(preset),
            );
          }).toList(),
        ),
      ],
    );
  }

  Widget _buildEqualizer(NoraThemeExtension ext) {
    return GlassCard(
      intensity: GlassIntensity.medium,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                ShaderMask(
                  shaderCallback: (bounds) => LinearGradient(
                    colors: [ext.accent, ext.accentSecondary],
                  ).createShader(bounds),
                  child: const Icon(
                    Icons.graphic_eq,
                    size: 24,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  '均衡器',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: ext.textPrimary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),
            SizedBox(
              height: 200,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: _eqBands.entries.map((entry) {
                  return _EQSlider(
                    label: entry.key,
                    value: entry.value,
                    onChanged: (val) {
                      HapticFeedback.selectionClick();
                      setState(() => _eqBands[entry.key] = val);
                    },
                    ext: ext,
                  );
                }).toList(),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAudioEffects(NoraThemeExtension ext) {
    return Column(
      children: [
        // Bass Boost
        _buildEffectCard(
          ext,
          icon: Icons.music_note,
          title: '低音增强',
          value: _bassBoost,
          onChanged: (val) {
            HapticFeedback.selectionClick();
            setState(() => _bassBoost = val);
          },
        ),
        const SizedBox(height: 12),
        // Virtualizer
        _buildEffectCard(
          ext,
          icon: Icons.surround_sound,
          title: '环绕音效',
          value: _virtualizer,
          onChanged: (val) {
            HapticFeedback.selectionClick();
            setState(() => _virtualizer = val);
          },
        ),
        const SizedBox(height: 12),
        // Loudness Enhancer
        _buildEffectToggle(
          ext,
          icon: Icons.volume_up,
          title: '响度增强',
          description: '提升整体音量和动态',
          value: _loudnessEnhancer,
          onChanged: (val) {
            HapticFeedback.lightImpact();
            setState(() => _loudnessEnhancer = val);
          },
        ),
      ],
    );
  }

  Widget _buildEffectCard(
    NoraThemeExtension ext, {
    required IconData icon,
    required String title,
    required double value,
    required ValueChanged<double> onChanged,
  }) {
    return GlassCard(
      intensity: GlassIntensity.light,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                ShaderMask(
                  shaderCallback: (bounds) => LinearGradient(
                    colors: [ext.accent, ext.accentSecondary],
                  ).createShader(bounds),
                  child: Icon(
                    icon,
                    size: 20,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: ext.textPrimary,
                  ),
                ),
                const Spacer(),
                Text(
                  '${(value * 100).round()}%',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    foreground: Paint()
                      ..shader = LinearGradient(
                        colors: [ext.accent, ext.accentSecondary],
                      ).createShader(const Rect.fromLTWH(0, 0, 100, 20)),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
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
                value: value,
                onChanged: onChanged,
                min: 0.0,
                max: 1.0,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEffectToggle(
    NoraThemeExtension ext, {
    required IconData icon,
    required String title,
    required String description,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return GlassCard(
      intensity: GlassIntensity.light,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            ShaderMask(
              shaderCallback: (bounds) => LinearGradient(
                colors: [ext.accent, ext.accentSecondary],
              ).createShader(bounds),
              child: Icon(
                icon,
                size: 24,
                color: Colors.white,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: ext.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    description,
                    style: TextStyle(
                      fontSize: 12,
                      color: ext.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            Switch(
              value: value,
              onChanged: onChanged,
              activeColor: ext.accent,
            ),
          ],
        ),
      ),
    );
  }

  void _applyPreset(String preset) {
    HapticFeedback.mediumImpact();
    setState(() {
      // Preset EQ values
      switch (preset) {
        case '流行':
          _eqBands['60'] = 0.2;
          _eqBands['230'] = 0.3;
          _eqBands['910'] = 0.0;
          _eqBands['3.6k'] = 0.2;
          _eqBands['14k'] = 0.4;
          break;
        case '摇滚':
          _eqBands['60'] = 0.4;
          _eqBands['230'] = 0.2;
          _eqBands['910'] = -0.1;
          _eqBands['3.6k'] = 0.3;
          _eqBands['14k'] = 0.5;
          break;
        case '爵士':
          _eqBands['60'] = 0.3;
          _eqBands['230'] = 0.2;
          _eqBands['910'] = 0.1;
          _eqBands['3.6k'] = 0.2;
          _eqBands['14k'] = 0.3;
          break;
        case '古典':
          _eqBands['60'] = 0.2;
          _eqBands['230'] = 0.1;
          _eqBands['910'] = 0.0;
          _eqBands['3.6k'] = 0.2;
          _eqBands['14k'] = 0.4;
          break;
        case '电子':
          _eqBands['60'] = 0.5;
          _eqBands['230'] = 0.3;
          _eqBands['910'] = 0.0;
          _eqBands['3.6k'] = 0.1;
          _eqBands['14k'] = 0.6;
          break;
        case '嘻哈':
          _eqBands['60'] = 0.6;
          _eqBands['230'] = 0.4;
          _eqBands['910'] = 0.1;
          _eqBands['3.6k'] = 0.0;
          _eqBands['14k'] = 0.3;
          break;
      }
    });
  }

  void _resetAll() {
    HapticFeedback.mediumImpact();
    setState(() {
      _eqBands.updateAll((key, value) => 0.0);
      _bassBoost = 0.0;
      _virtualizer = 0.0;
      _loudnessEnhancer = false;
    });
  }
}

class _PressableIcon extends StatefulWidget {
  const _PressableIcon({
    required this.icon,
    required this.size,
    required this.onTap,
  });

  final IconData icon;
  final double size;
  final VoidCallback onTap;

  @override
  State<_PressableIcon> createState() => _PressableIconState();
}

class _PressableIconState extends State<_PressableIcon>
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
    _scaleAnimation = Tween<double>(begin: 1.0, end: 0.92).animate(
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
      onTapDown: (_) {
        HapticFeedback.lightImpact();
        _controller.forward();
      },
      onTapUp: (_) => _controller.reverse(),
      onTapCancel: () => _controller.reverse(),
      onTap: widget.onTap,
      child: ScaleTransition(
        scale: _scaleAnimation,
        child: Container(
          width: widget.size,
          height: widget.size,
          decoration: BoxDecoration(
            color: ext.surfaceVariant.withValues(alpha: 0.5),
            shape: BoxShape.circle,
          ),
          child: Icon(
            widget.icon,
            size: 20,
            color: ext.textPrimary,
          ),
        ),
      ),
    );
  }
}

class _PresetChip extends StatefulWidget {
  const _PresetChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_PresetChip> createState() => _PresetChipState();
}

class _PresetChipState extends State<_PresetChip>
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
    _scaleAnimation = Tween<double>(begin: 1.0, end: 0.95).animate(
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
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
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
              fontSize: 14,
              fontWeight: widget.selected ? FontWeight.w700 : FontWeight.w500,
              color: widget.selected ? Colors.white : ext.textPrimary,
            ),
          ),
        ),
      ),
    );
  }
}

class _EQSlider extends StatelessWidget {
  const _EQSlider({
    required this.label,
    required this.value,
    required this.onChanged,
    required this.ext,
  });

  final String label;
  final double value;
  final ValueChanged<double> onChanged;
  final NoraThemeExtension ext;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          '+12',
          style: TextStyle(
            fontSize: 10,
            color: ext.textSecondary.withValues(alpha: 0.6),
          ),
        ),
        const SizedBox(height: 4),
        SizedBox(
          height: 140,
          child: RotatedBox(
            quarterTurns: 3,
            child: SliderTheme(
              data: SliderThemeData(
                trackHeight: 3,
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
                activeTrackColor: ext.accent,
                inactiveTrackColor: ext.surfaceVariant,
                thumbColor: Colors.white,
                overlayColor: ext.accent.withValues(alpha: 0.2),
              ),
              child: Slider(
                value: (value + 1.0) / 2.0, // Map -1..1 to 0..1
                onChanged: (v) => onChanged(v * 2.0 - 1.0), // Map back
                min: 0.0,
                max: 1.0,
              ),
            ),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          '-12',
          style: TextStyle(
            fontSize: 10,
            color: ext.textSecondary.withValues(alpha: 0.6),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: ext.textPrimary,
          ),
        ),
      ],
    );
  }
}
