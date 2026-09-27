import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/designsystem/nora_backdrop.dart';
import 'package:noramusic/designsystem/nora_theme.dart';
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
  AudioEffectSettings _settings = AudioEffectSettings();
  AudioEffectCapabilities _capabilities = const AudioEffectCapabilities();
  int? _sessionId;
  Timer? _debounce;
  int _revision = 0;
  bool _pending = false;
  String? _error;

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
    _debounce?.cancel();
    _entranceController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(audioEffectSessionProvider, (_, next) {
      final session = next.asData?.value;
      if (session == _sessionId) return;
      _sessionId = session;
      _scheduleApply();
    });
    final ext = NoraThemeExtension.of(context);

    return Scaffold(
      body: NoraPageBackdrop(
        child: SafeArea(
          child: FadeTransition(
            opacity: _entranceController,
            child: Column(
              children: [
                _buildHeader(context, ext),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 100),
                    children: [
                      _status(ext),
                      _buildPresets(ext),
                      const SizedBox(height: 24),
                      _buildEqualizer(ext),
                      const SizedBox(height: 24),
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

  Widget _status(NoraThemeExtension ext) {
    final text =
        _error ??
        (_sessionId == null
            ? '播放歌曲后即可试听，离开页面不会保存'
            : _pending
            ? '正在应用到当前播放会话…'
            : _capabilities.equalizer
            ? '已应用到当前播放会话 · 临时设置'
            : '当前设备不支持音效处理');
    return Align(
      alignment: Alignment.centerLeft,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Text(
          text,
          style: TextStyle(fontSize: 12, color: ext.textSecondary),
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context, NoraThemeExtension ext) {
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
                color: ext.textPrimary,
              ),
            ),
          ),
          _PressableIcon(icon: Icons.refresh, size: 40, onTap: _resetAll),
        ],
      ),
    );
  }

  Widget _buildPresets(NoraThemeExtension ext) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionTitle(ext, '临时预设'),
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
                onTap: () => preset == '平直'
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

  Widget _buildEqualizer(NoraThemeExtension ext) {
    return _Panel(
      ext: ext,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionTitle(ext, '十段均衡器'),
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
                    ext: ext,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAudioEffects(NoraThemeExtension ext) {
    return _Panel(
      ext: ext,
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

  Widget _sectionTitle(NoraThemeExtension ext, String title) => Text(
    title,
    style: TextStyle(
      fontSize: 16,
      fontWeight: FontWeight.w700,
      color: ext.textPrimary,
    ),
  );

  void _update(AudioEffectSettings settings) {
    setState(() {
      _settings = settings;
      _error = null;
      _pending = true;
    });
    _scheduleApply();
  }

  void _resetAll() => _update(AudioEffectSettings());

  void _scheduleApply() {
    final revision = ++_revision;
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 120), () {
      unawaited(_apply(revision));
    });
  }

  Future<void> _apply(int revision) async {
    if (!mounted || revision != _revision) return;
    final session = _sessionId;
    if (session == null) {
      if (mounted) setState(() => _pending = false);
      return;
    }
    try {
      final capabilities = await ref
          .read(audioEffectGatewayProvider)
          .apply(session, _settings);
      if (!mounted || revision != _revision || session != _sessionId) return;
      setState(() {
        _capabilities = capabilities;
        _pending = false;
        _error = null;
      });
    } catch (_) {
      if (!mounted || revision != _revision) return;
      setState(() {
        _pending = false;
        _error = '音效应用失败，请重试';
      });
    }
  }
}

class _Panel extends StatelessWidget {
  const _Panel({required this.ext, required this.child});

  final NoraThemeExtension ext;
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(20),
    decoration: BoxDecoration(
      color: ext.surface,
      borderRadius: NoraRadii.medium,
      border: Border.all(color: ext.border),
      boxShadow: NoraColors.cardShadow,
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
    final ext = NoraThemeExtension.of(context);
    return Row(
      children: [
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: TextStyle(color: ext.textPrimary)),
                const SizedBox(height: 3),
                Text(
                  enabled ? description : '当前设备不可用',
                  style: TextStyle(fontSize: 12, color: ext.textSecondary),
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
    required this.ext,
  });

  final String label;
  final int value;
  final bool enabled;
  final ValueChanged<int> onChanged;
  final NoraThemeExtension ext;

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
            style: TextStyle(fontSize: 9, color: ext.accent),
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
          Text(label, style: TextStyle(fontSize: 9, color: ext.textSecondary)),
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
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: NoraRadii.full,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? ext.accent : ext.surfaceVariant,
          borderRadius: NoraRadii.full,
        ),
        child: Text(
          label,
          style: TextStyle(
            color: selected ? Colors.white : ext.textSecondary,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}
