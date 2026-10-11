import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/designsystem/nora_backdrop.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';
import 'package:noramusic/domain/models/audio_effect_settings.dart';
import 'package:noramusic/features/settings/application/audio_effects_controller.dart';
import 'package:noramusic/infrastructure/audio/audio_effect_gateway.dart';

/// 播放界面进入的临时音效页。此处的设置只作用于当前 just_audio 会话,
/// 刻意不做持久化。
class AudioEffectsPage extends ConsumerStatefulWidget {
  /// 创建当前歌曲音效页。
  const AudioEffectsPage({super.key});

  /// 创建音效页状态。
  @override
  ConsumerState<AudioEffectsPage> createState() => _AudioEffectsPageState();
}

/// 音效页状态：读取音效控制器并把临时设置回写到当前播放会话。
class _AudioEffectsPageState extends ConsumerState<AudioEffectsPage>
    with SingleTickerProviderStateMixin {
  /// 页面入场淡入动画。
  late final AnimationController _entranceController;
  /// 音效业务状态（能力、路由、临时设置等）。
  AudioEffectsState get _effects => ref.read(audioEffectsProvider);
  /// 面板展示的生效设置：临时设置优先于全局设置。
  AudioEffectSettings get _settings =>
      _effects.temporarySettings ?? _effects.settings;
  /// 当前设备支持的处理能力，决定各控件可用性。
  AudioEffectCapabilities get _capabilities => _effects.capabilities;
  /// 当前音频会话 id；为空表示未在播放，音效不可调。
  int? get _sessionId => _effects.sessionId;

  /// 启动入场动画。
  @override
  void initState() {
    super.initState();
    _entranceController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 400),
    )..forward();
  }

  /// 释放入场动画控制器。
  @override
  void dispose() {
    _entranceController.dispose();
    super.dispose();
  }

  /// 监听音效状态变化并重建面板；任何设置改动都会即时应用到当前歌曲。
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
                      _buildRouteSummary(tokens),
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

  /// 顶部状态文案：应用错误优先展示并附重试,其余按会话/能力给出提示。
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
              style: TextStyle(
                fontSize: 12,
                color: tokens.colors.textSecondary,
              ),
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

  /// 页面标题栏：返回按钮、标题与全部重置按钮。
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

  /// 均衡器预设与输出档案快捷入口；无会话或设备不支持均衡器时禁用。
  Widget _buildPresets(NoraThemeTokens tokens) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionTitle(tokens, '切换档案'),
        const SizedBox(height: 12),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final preset in ['流行', '摇滚', '古典', '人声', '平直'])
              _PresetChip(
                label: preset,
                selected: _isSelected(preset),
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
            for (final profile in [
              AudioProfileId.phoneSpeaker,
              AudioProfileId.bluetoothHeadphone,
              AudioProfileId.harmanSpeaker,
              AudioProfileId.sagitarCar,
            ])
              _PresetChip(
                label: profile.label,
                selected: _effects.activeProfile == profile,
                onTap: _sessionId == null || !_capabilities.equalizer
                    ? null
                    : () => _updateProfile(profile),
              ),
          ],
        ),
      ],
    );
  }

  /// 当前输出设备与生效档案摘要，远程路由时提示由对端处理。
  Widget _buildRouteSummary(NoraThemeTokens tokens) {
    final route = _effects.route;
    final output = route?.name ?? '等待播放输出';
    final profile = _effects.activeProfile.label;
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: tokens.colors.surface,
          borderRadius: BorderRadius.circular(tokens.shape.md),
          border: Border.all(color: tokens.colors.hairline),
        ),
        child: Row(
          children: [
            Icon(
              Icons.volume_up_outlined,
              size: 19,
              color: tokens.colors.accent,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('当前输出：$output'),
                  const SizedBox(height: 3),
                  Text(
                    '${_effects.profileSource} · $profile',
                    style: TextStyle(
                      fontSize: 12,
                      color: tokens.colors.textSecondary,
                    ),
                  ),
                  if (route?.isRemote == true)
                    Text(
                      '由远程设备处理',
                      style: TextStyle(
                        fontSize: 12,
                        color: tokens.colors.textSecondary,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 十段均衡器面板；手动拖动任一频段后档案标记为自定义。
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

  /// 低音/混响/压缩开关面板，按设备能力逐项启用。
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

  /// 分区标题文本。
  Widget _sectionTitle(NoraThemeTokens tokens, String title) => Text(
    title,
    style: TextStyle(
      fontSize: 16,
      fontWeight: FontWeight.w700,
      color: tokens.colors.textPrimary,
    ),
  );

  /// 把改动写回控制器作为临时设置，仅作用于当前会话。
  void _update(AudioEffectSettings settings) =>
      ref.read(audioEffectsProvider.notifier).setTemporary(settings);

  /// 预设是否选中；"平直"没有独立档案名，按全 0 频段判断。
  bool _isSelected(String preset) {
    if (preset == '平直') {
      return _settings.bands.every((value) => value == 0);
    }
    return _settings.preset == preset;
  }

  /// 应用输出档案的补偿设置；档案本身不是均衡器预设，故标为自定义。
  void _updateProfile(AudioProfileId profile) {
    final settings = _effects.preferences.resolve(profile);
    _update(settings.copyWith(preset: '自定义'));
  }

  /// 清空临时设置，恢复到全局音效。
  void _resetAll() => ref.read(audioEffectsProvider.notifier).resetTemporary();
}

/// 音效页通用卡片容器，统一表面色、圆角与描边。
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

/// 单个音效开关行：标题、说明与开关；设备不支持时禁用并改文案。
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
                  style: TextStyle(
                    fontSize: 12,
                    color: tokens.colors.textSecondary,
                  ),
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

/// 竖排均衡器滑杆（用 RotatedBox 实现），显示频段标签与当前增益 dB。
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
          Text(
            label,
            style: TextStyle(fontSize: 9, color: tokens.colors.textSecondary),
          ),
        ],
      ),
    ),
  );
}

/// 音效页头部的图标按钮，带语义化 tooltip。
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

/// 预设/档案选择胶囊，选中态用强调色并带短过渡动画。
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
      borderRadius: tokens.shape.rPill,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? tokens.colors.accent : tokens.colors.surfaceVariant,
          borderRadius: tokens.shape.rPill,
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
