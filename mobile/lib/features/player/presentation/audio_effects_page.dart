import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/designsystem/nora_backdrop.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';
import 'package:noramusic/domain/models/audio_effect_settings.dart';
import 'package:noramusic/features/settings/application/audio_effects_controller.dart';
import 'package:noramusic/infrastructure/audio/audio_effect_gateway.dart';

/// Temporary player effects. These settings are applied to the current
/// just_audio session and are intentionally not persisted.
class AudioEffectsPage extends ConsumerStatefulWidget {
  const AudioEffectsPage({super.key});

  @override
  ConsumerState<AudioEffectsPage> createState() => _AudioEffectsPageState();
}

class _AudioEffectsPageState extends ConsumerState<AudioEffectsPage>
    with SingleTickerProviderStateMixin {
  late final AnimationController _entranceController;
  AudioEffectsState get _effects => ref.read(audioEffectsProvider);
  AudioEffectSettings get _settings =>
      _effects.temporarySettings ?? _effects.settings;
  AudioEffectCapabilities get _capabilities => _effects.capabilities;
  int? get _sessionId => _effects.sessionId;

  @override
  void initState() {
    super.initState();
    _entranceController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 400),
    )..forward();
  }

  @override
  void dispose() {
    _entranceController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(audioEffectsProvider);
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;

    return Scaffold(
      body: NoraPageBackdrop(
        child: SafeArea(
          child: FadeTransition(
            opacity: _entranceController,
            child: Column(
              children: [
                _buildHeader(context, tokens),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 100),
                    children: [
                      _status(tokens),
                      _buildPresets(tokens),
                      const SizedBox(height: 24),
                      _buildEqualizer(tokens),
                      const SizedBox(height: 24),
                      _buildAudioEffects(tokens),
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

  Widget _status(NoraThemeTokens tokens) {
    final text =
        _effects.applyError ??
        (_sessionId == null
            ? '播放歌曲后即可调节 · 仅作用当前歌曲'
            : _effects.pending
            ? '正在应用到当前歌曲…'
            : _capabilities.equalizer
            ? '仅作用当前歌曲 · 切歌后恢复全局音效'
            : '当前设备不支持音效处理');
    return Align(
      alignment: Alignment.centerLeft,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              text,
              style: TextStyle(fontSize: 12, color: tokens.colors.textSecondary),
            ),
            if (_effects.applyError != null)
              TextButton(
                onPressed: () =>
                    ref.read(audioEffectsProvider.notifier).retry(),
                child: const Text('重试应用'),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context, NoraThemeTokens tokens) {
    return Padding(
      padding: const EdgeInsets.all(16),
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
              '当前歌曲音效',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: tokens.colors.textPrimary,
              ),
            ),
          ),
          _PressableIcon(icon: Icons.refresh, size: 40, onTap: _resetAll),
        ],
      ),
    );
  }

  Widget _buildPresets(NoraThemeTokens tokens) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionTitle(tokens, '临时预设'),
        const SizedBox(height: 12),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final preset in ['流行', '摇滚', '古典', '人声', '平直'])
              _PresetChip(
                label: preset,
                selected: preset == '平直'
                    ? _settings.preset == '自定义' &&
                          _settings.bands.every((value) => value == 0)
                    : _settings.preset == preset,
                onTap: _sessionId == null || !_capabilities.equalizer
                    ? null
                    : () => preset == '平直'
                          ? _update(
                              _settings.copyWith(
                                preset: '自定义',
                                bands: List.filled(10, 0),
                              ),
                            )
                          : _update(
                              _settings.copyWith(
                                preset: preset,
                                bands: equalizerPresets[preset],
                              ),
                            ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildEqualizer(NoraThemeTokens tokens) {
    return _Panel(
      tokens: tokens,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionTitle(tokens, '十段均衡器'),
          const SizedBox(height: 20),
          SizedBox(
            height: 200,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (var i = 0; i < equalizerFrequencies.length; i++)
                  _EqSlider(
                    label: equalizerFrequencies[i],
                    value: _settings.bands[i],
                    enabled: _sessionId != null && _capabilities.equalizer,
                    onChanged: (value) {
                      final bands = List<int>.of(_settings.bands)..[i] = value;
                      _update(_settings.copyWith(preset: '自定义', bands: bands));
                    },
                    tokens: tokens,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAudioEffects(NoraThemeTokens tokens) {
    return _Panel(
      tokens: tokens,
      child: Column(
        children: [
          _EffectRow(
            title: '低音增强',
            description: '强化低频下潜与弹性',
            value: _settings.bass,
            enabled: _sessionId != null && _capabilities.equalizer,
            onChanged: (value) => _update(_settings.copyWith(bass: value)),
          ),
          _EffectRow(
            title: '环绕混响',
            description: '模拟厅堂空间感',
            value: _settings.reverb,
            enabled: _sessionId != null && _capabilities.reverb,
            onChanged: (value) => _update(_settings.copyWith(reverb: value)),
          ),
          _EffectRow(
            title: '动态压缩',
            description: '减小强弱音之间的响度差',
            value: _settings.compressor,
            enabled: _sessionId != null && _capabilities.compressor,
            onChanged: (value) =>
                _update(_settings.copyWith(compressor: value)),
          ),
        ],
      ),
    );
  }

  Widget _sectionTitle(NoraThemeTokens tokens, String title) => Text(
    title,
    style: TextStyle(
      fontSize: 16,
      fontWeight: FontWeight.w700,
      color: tokens.colors.textPrimary,
    ),
  );

  void _update(AudioEffectSettings settings) =>
      ref.read(audioEffectsProvider.notifier).setTemporary(settings);

  void _resetAll() => ref.read(audioEffectsProvider.notifier).resetTemporary();
}

class _Panel extends StatelessWidget {
  const _Panel({required this.tokens, required this.child});

  final NoraThemeTokens tokens;
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(20),
    decoration: BoxDecoration(
      color: tokens.colors.surface,
      borderRadius: BorderRadius.circular(tokens.shape.md),
      border: Border.all(color: tokens.colors.hairline),
      boxShadow: tokens.elevation.raised,
    ),
    child: child,
  );
}

class _EffectRow extends StatelessWidget {
  const _EffectRow({
    required this.title,
    required this.description,
    required this.value,
    required this.enabled,
    required this.onChanged,
  });

  final String title;
  final String description;
  final bool value;
  final bool enabled;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    return Row(
      children: [
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: TextStyle(color: tokens.colors.textPrimary)),
                const SizedBox(height: 3),
                Text(
                  enabled ? description : '当前设备不可用',
                  style: TextStyle(fontSize: 12, color: tokens.colors.textSecondary),
                ),
              ],
            ),
          ),
        ),
        Switch(value: value, onChanged: enabled ? onChanged : null),
      ],
    );
  }
}

class _EqSlider extends StatelessWidget {
  const _EqSlider({
    required this.label,
    required this.value,
    required this.enabled,
    required this.onChanged,
    required this.tokens,
  });

  final String label;
  final int value;
  final bool enabled;
  final ValueChanged<int> onChanged;
  final NoraThemeTokens tokens;

  @override
  Widget build(BuildContext context) => Semantics(
    label: '$label Hz',
    value: '$value dB',
    child: SizedBox(
      width: 27,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          Text(
            value > 0 ? '+$value' : '$value',
            style: TextStyle(fontSize: 9, color: tokens.colors.accent),
          ),
          Expanded(
            child: RotatedBox(
              quarterTurns: 3,
              child: Slider(
                value: value.toDouble(),
                min: -12,
                max: 12,
                divisions: 24,
                onChanged: enabled ? (v) => onChanged(v.round()) : null,
              ),
            ),
          ),
          Text(label, style: TextStyle(fontSize: 9, color: tokens.colors.textSecondary)),
        ],
      ),
    ),
  );
}

class _PressableIcon extends StatelessWidget {
  const _PressableIcon({
    required this.icon,
    required this.size,
    required this.onTap,
  });

  final IconData icon;
  final double size;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: icon == Icons.arrow_back ? '返回' : '重置临时音效',
    onPressed: onTap,
    icon: Icon(icon),
    iconSize: 22,
    constraints: BoxConstraints.tightFor(width: size, height: size),
  );
}

class _PresetChip extends StatelessWidget {
  const _PresetChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? tokens.colors.accent : tokens.colors.surfaceVariant,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: selected ? Colors.white : tokens.colors.textSecondary,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}
