import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/designsystem/nora_backdrop.dart';
import 'package:noramusic/designsystem/nora_components.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';
import 'package:noramusic/routing/route_pages.dart';
import 'package:noramusic/domain/models/audio_effect_settings.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/features/settings/application/audio_effects_controller.dart';

const _profileOrder = [
  AudioProfileId.flat,
  AudioProfileId.phoneSpeaker,
  AudioProfileId.bluetoothHeadphone,
  AudioProfileId.harmanSpeaker,
  AudioProfileId.sagitarCar,
  AudioProfileId.custom,
];

const _legacyPresetOrder = ['流行', '摇滚', '古典', '人声'];

const _dspItems = [
  ('低音增强', '强化低频下潜与弹性'),
  ('环绕混响', '模拟厅堂空间感'),
  ('声道平衡', '校正左右声道偏差'),
  ('动态压缩', '减小强弱音之间的响度差'),
];

class AudioEffectsPage extends ConsumerStatefulWidget {
  const AudioEffectsPage({super.key, this.backFallback = '/settings'});

  final String backFallback;

  @override
  ConsumerState<AudioEffectsPage> createState() => _AudioEffectsPageState();
}

class _AudioEffectsPageState extends ConsumerState<AudioEffectsPage> {
  String? _promptedBindingRouteKey;

  AudioEffectsController get controller =>
      ref.read(audioEffectsProvider.notifier);

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final state = ref.watch(audioEffectsProvider);
    final settings = state.settings;
    final caps = state.capabilities;
    final dsp = [
      settings.bass,
      settings.reverb,
      settings.balanceEnabled,
      settings.compressor,
    ];
    final supported = [
      caps.equalizer,
      caps.reverb,
      caps.balance,
      caps.compressor,
    ];
    final ready = !state.loadError;
    _scheduleUnknownBluetoothPrompt(state);
    return Scaffold(
      body: NoraPageBackdrop(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 40),
            children: [
              _PageTop(
                title: '音质与音效',
                onBack: () => routeBack(context, widget.backFallback),
              ),
              if (state.loadError) const Text('音效设置读取失败，原有数据未覆盖。可使用“全部重置”恢复。'),
              if (state.saveError != null || state.applyError != null)
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        [
                          state.saveError,
                          state.applyError,
                        ].whereType<String>().join('\n'),
                      ),
                    ),
                    TextButton(
                      onPressed: controller.retry,
                      child: const Text('重试'),
                    ),
                  ],
                ),
              const Padding(
                padding: EdgeInsets.only(top: 4),
                child: SectionTitle('最高音质'),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  _qualityCard(
                    '流畅',
                    '128kbps',
                    '省流量,弱网首选',
                    AudioQuality.standard,
                  ),
                  const SizedBox(width: 10),
                  _qualityCard('高品', '320kbps', '兼顾音质与流量', AudioQuality.high),
                  const SizedBox(width: 10),
                  _qualityCard(
                    '无损',
                    'FLAC',
                    '建议 Wi-Fi 环境',
                    AudioQuality.lossless,
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  '播放与下载的音质上限 · 资源不可用时逐级尝试低音质',
                  style: TextStyle(
                    fontSize: 11,
                    color: tokens.colors.textSecondary,
                  ),
                ),
              ),
              const SizedBox(height: 18),
              _routeCard(context, tokens, state),
              const SizedBox(height: 24),
              SectionTitle(
                '设备音色',
                trailing: Text(
                  '自动按输出切换',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: tokens.colors.textSecondary,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  state.pending
                      ? '正在保存并应用…'
                      : state.applyError != null
                      ? '音效尚未生效'
                      : state.sessionId == null
                      ? '播放歌曲后检测设备音效能力'
                      : caps.equalizer
                      ? '音效已应用'
                      : '当前设备不支持十段均衡器',
                  style: TextStyle(
                    fontSize: 11,
                    color: tokens.colors.textSecondary,
                  ),
                ),
              ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final profile in _profileOrder)
                    _presetChip(profile.label),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                '兼容曲风（旧版）',
                style: TextStyle(
                  fontSize: 12,
                  color: tokens.colors.textSecondary,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [for (final p in _legacyPresetOrder) _presetChip(p)],
              ),
              const SizedBox(height: 20),
              SectionTitle(
                '高级均衡器',
                trailing: Text(
                  '十段 · ±12dB',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: tokens.colors.textSecondary,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.fromLTRB(8, 16, 8, 12),
                decoration: BoxDecoration(
                  color: tokens.colors.surface,
                  borderRadius: BorderRadius.circular(tokens.shape.md),
                  border: Border.all(color: tokens.colors.hairline),
                  boxShadow: tokens.elevation.raised,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    for (var i = 0; i < equalizerFrequencies.length; i++) ...[
                      if (i > 0) const SizedBox(width: 5),
                      Expanded(
                        child: _EqBand(
                          freq: equalizerFrequencies[i],
                          db: settings.bands[i],
                          onChanged: ready && caps.equalizer
                              ? (v) => controller.setBand(i, v)
                              : null,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 24),
              const SectionTitle('DSP 增强'),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: tokens.colors.surface,
                  borderRadius: BorderRadius.circular(tokens.shape.md),
                  border: Border.all(color: tokens.colors.hairline),
                  boxShadow: tokens.elevation.raised,
                ),
                child: Column(
                  children: [
                    for (var i = 0; i < _dspItems.length; i++)
                      _DspRow(
                        title: _dspItems[i].$1,
                        desc: supported[i]
                            ? _dspItems[i].$2
                            : state.sessionId == null
                            ? '等待播放会话'
                            : '当前设备不可用',
                        value: dsp[i],
                        onChanged: ready && supported[i]
                            ? (v) => controller.setDsp(i, v)
                            : null,
                      ),
                    if (settings.balanceEnabled && caps.balance)
                      Row(
                        children: [
                          const Text('左'),
                          Expanded(
                            child: Slider(
                              key: const ValueKey('audio-balance'),
                              value: settings.balance,
                              min: -1,
                              max: 1,
                              divisions: 20,
                              label: settings.balance == 0
                                  ? '居中'
                                  : '${(settings.balance.abs() * 100).round()}% ${settings.balance < 0 ? '左' : '右'}',
                              onChanged: ready ? controller.setBalance : null,
                            ),
                          ),
                          const Text('右'),
                        ],
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(top: 16),
                child: SizedBox(
                  width: double.infinity,
                  child: OutlinedButton(
                    onPressed: () async {
                      final confirmed = await showDialog<bool>(
                        context: context,
                        builder: (context) => AlertDialog(
                          title: const Text('重置音质与音效？'),
                          content: const Text('将恢复高品偏好、平直均衡器并关闭所有 DSP。'),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(context, false),
                              child: const Text('取消'),
                            ),
                            TextButton(
                              onPressed: () => Navigator.pop(context, true),
                              child: const Text('重置'),
                            ),
                          ],
                        ),
                      );
                      if (confirmed == true && mounted) controller.reset();
                    },
                    child: const Text('全部重置'),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(top: 16),
                child: _EntryRow(
                  icon: Icons.volume_up_outlined,
                  title: '输出设备 A/B 对比',
                  badge: const NoraBadge('开发中', kind: NoraBadgeKind.dev),
                  sub: '对比本机扬声器与蓝牙耳机的播放效果',
                  onTap: () => context.push('${widget.backFallback}/output'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _scheduleUnknownBluetoothPrompt(AudioEffectsState state) {
    final route = state.route;
    if (!state.needsBinding ||
        route == null ||
        _promptedBindingRouteKey == route.key) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final latest = ref.read(audioEffectsProvider);
      final latestRoute = latest.route;
      if (!latest.needsBinding ||
          latestRoute == null ||
          _promptedBindingRouteKey == latestRoute.key) {
        return;
      }
      _promptedBindingRouteKey = latestRoute.key;
      _showBindingDialog(context);
    });
  }

  Widget _qualityCard(
    String name,
    String line1,
    String line2,
    AudioQuality quality,
  ) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final state = ref.read(audioEffectsProvider);
    final active = state.settings.quality == quality;
    return Expanded(
      child: Semantics(
        button: true,
        selected: active,
        child: InkWell(
          onTap: state.loadError ? null : () => controller.setQuality(quality),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
            decoration: BoxDecoration(
              gradient: active
                  ? LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        tokens.colors.accent.withValues(alpha: 0.12),
                        tokens.colors.accent.withValues(alpha: 0.05),
                      ],
                    )
                  : null,
              color: active ? null : tokens.colors.surface,
              borderRadius: BorderRadius.circular(tokens.shape.md),
              border: Border.all(
                color: active ? tokens.colors.accent : tokens.colors.hairline,
                width: 1.5,
              ),
              boxShadow: active
                  ? [
                      BoxShadow(
                        color: tokens.colors.accent.withValues(alpha: 0.18),
                        blurRadius: 18,
                        offset: const Offset(0, 6),
                      ),
                    ]
                  : null,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: tokens.colors.textPrimary,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  '$line1\n$line2',
                  style: TextStyle(
                    fontSize: 10.5,
                    color: tokens.colors.textSecondary,
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _presetChip(String name) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final state = ref.read(audioEffectsProvider);
    AudioProfileId? profile;
    for (final value in AudioProfileId.values) {
      if (value.label == name) profile = value;
    }
    final active = profile == null
        ? state.settings.preset == name
        : state.activeProfile == profile;
    final enabled = !state.loadError && state.capabilities.equalizer;
    return Semantics(
      button: true,
      selected: active,
      enabled: enabled,
      child: InkWell(
        onTap: enabled ? () => controller.setPreset(name) : null,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            gradient: active
                ? LinearGradient(
                    colors: [tokens.colors.accent, tokens.colors.accent],
                  )
                : null,
            color: active ? null : tokens.colors.surfaceVariant,
            borderRadius: tokens.shape.rPill,
            boxShadow: active
                ? [
                    BoxShadow(
                      color: tokens.colors.accent.withValues(alpha: 0.3),
                      blurRadius: 10,
                      offset: const Offset(0, 3),
                    ),
                  ]
                : null,
          ),
          child: Text(
            name,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: active ? Colors.white : tokens.colors.textSecondary,
            ),
          ),
        ),
      ),
    );
  }

  Widget _routeCard(
    BuildContext context,
    NoraThemeTokens tokens,
    AudioEffectsState state,
  ) {
    final routeName = state.route?.name ?? '等待播放输出';
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: tokens.colors.surface,
        borderRadius: BorderRadius.circular(tokens.shape.md),
        border: Border.all(color: tokens.colors.hairline),
        boxShadow: tokens.elevation.raised,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.volume_up_outlined, color: tokens.colors.accent),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('当前输出：$routeName'),
                    const SizedBox(height: 3),
                    Text(
                      '${state.profileSource} · ${state.activeProfile.label}',
                      style: TextStyle(
                        fontSize: 12,
                        color: tokens.colors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              Switch(
                value: state.preferences.autoRoute,
                onChanged: state.loadError || !state.capabilities.equalizer
                    ? null
                    : controller.setAutoRoute,
              ),
            ],
          ),
          if (state.route?.isRemote == true)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                '远程设备处理音效，本机均衡器不会作用于投屏输出',
                style: TextStyle(
                  fontSize: 12,
                  color: tokens.colors.textSecondary,
                ),
              ),
            ),
          if (state.needsBinding)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: OutlinedButton.icon(
                onPressed: () => _showBindingDialog(context),
                icon: const Icon(Icons.link, size: 17),
                label: const Text('绑定这个蓝牙设备'),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _showBindingDialog(BuildContext context) async {
    final profile = await showDialog<AudioProfileId>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('这个蓝牙设备用于？'),
        children: [
          for (final value in const [
            AudioProfileId.bluetoothHeadphone,
            AudioProfileId.harmanSpeaker,
            AudioProfileId.sagitarCar,
          ])
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, value),
              child: Text(value.label),
            ),
          SimpleDialogOption(
            onPressed: () => Navigator.pop(context),
            child: const Text('暂不绑定'),
          ),
        ],
      ),
    );
    if (profile != null && mounted) controller.bindCurrentRoute(profile);
  }
}

class _PageTop extends StatelessWidget {
  const _PageTop({required this.title, required this.onBack});

  final String title;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          Tooltip(
            message: '返回',
            child: GestureDetector(
              onTap: onBack,
              child: Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: tokens.colors.surface,
                  shape: BoxShape.circle,
                  border: Border.all(color: tokens.colors.hairline),
                ),
                alignment: Alignment.center,
                child: Icon(
                  Icons.arrow_back,
                  size: 18,
                  color: tokens.colors.textPrimary,
                ),
              ),
            ),
          ),
          Expanded(
            child: Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: tokens.colors.textPrimary,
              ),
            ),
          ),
          const SizedBox(width: 38),
        ],
      ),
    );
  }
}

class _EqBand extends StatefulWidget {
  const _EqBand({
    required this.freq,
    required this.db,
    required this.onChanged,
  });

  final String freq;
  final int db;
  final ValueChanged<int>? onChanged;

  @override
  State<_EqBand> createState() => _EqBandState();
}

class _EqBandState extends State<_EqBand> {
  static const _h = 132.0;
  bool _drag = false;
  final _key = GlobalKey();

  void _apply(Offset globalPos) {
    final box = _key.currentContext?.findRenderObject() as RenderBox?;
    if (box == null) return;
    final y = box.globalToLocal(globalPos).dy;
    final pct = (1 - (y - 7) / (box.size.height - 14)).clamp(0.0, 1.0);
    final db = ((pct - 0.5) * 24).round();
    if (db != widget.db) widget.onChanged?.call(db);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final fillH = 7 + (_h - 14) * ((widget.db + 12) / 24);
    final dur = _drag ? Duration.zero : const Duration(milliseconds: 400);
    return Column(
      children: [
        Center(
          child: Text(
            widget.db > 0 ? '+${widget.db}' : '${widget.db}',
            style: TextStyle(fontSize: 9.5, color: tokens.colors.accent),
          ),
        ),
        const SizedBox(height: 7),
        Semantics(
          label: '${widget.freq} Hz',
          value: '${widget.db} dB',
          increasedValue: '${(widget.db + 1).clamp(-12, 12)} dB',
          decreasedValue: '${(widget.db - 1).clamp(-12, 12)} dB',
          onIncrease: widget.onChanged == null
              ? null
              : () => widget.onChanged!((widget.db + 1).clamp(-12, 12)),
          onDecrease: widget.onChanged == null
              ? null
              : () => widget.onChanged!((widget.db - 1).clamp(-12, 12)),
          child: IgnorePointer(
            ignoring: widget.onChanged == null,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onVerticalDragStart: (d) {
                setState(() => _drag = true);
                _apply(d.globalPosition);
              },
              onVerticalDragUpdate: (d) => _apply(d.globalPosition),
              onVerticalDragEnd: (_) => setState(() => _drag = false),
              onVerticalDragCancel: () => setState(() => _drag = false),
              onTapDown: (d) => _apply(d.globalPosition),
              child: Container(
                key: _key,
                width: 25,
                height: _h,
                decoration: BoxDecoration(
                  color: tokens.colors.surfaceVariant,
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: AnimatedContainer(
                        duration: dur,
                        curve: Curves.easeOutCubic,
                        height: fillH,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.bottomCenter,
                            end: Alignment.topCenter,
                            colors: [
                              tokens.colors.accent,
                              tokens.colors.accent,
                            ],
                          ),
                          borderRadius: BorderRadius.circular(9),
                        ),
                      ),
                    ),
                    AnimatedPositioned(
                      duration: dur,
                      curve: Curves.easeOutCubic,
                      left: 3,
                      bottom: fillH - 7,
                      child: Container(
                        width: 19,
                        height: 13,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(7),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.35),
                              blurRadius: 8,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 7),
        Text(
          widget.freq,
          style: TextStyle(fontSize: 9.5, color: tokens.colors.textSecondary),
        ),
      ],
    );
  }
}

class _DspRow extends StatelessWidget {
  const _DspRow({
    required this.title,
    required this.desc,
    required this.value,
    required this.onChanged,
  });

  final String title;
  final String desc;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: tokens.colors.textPrimary,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  desc,
                  style: TextStyle(
                    fontSize: 11.5,
                    color: tokens.colors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          Switch(value: value, onChanged: onChanged),
        ],
      ),
    );
  }
}

class _EntryRow extends StatelessWidget {
  const _EntryRow({
    required this.icon,
    required this.title,
    required this.sub,
    required this.onTap,
    this.badge,
  });

  final IconData icon;
  final String title;
  final String sub;
  final VoidCallback onTap;
  final Widget? badge;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: tokens.colors.surface,
          borderRadius: BorderRadius.circular(tokens.shape.md),
          border: Border.all(color: tokens.colors.hairline),
          boxShadow: tokens.elevation.raised,
        ),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF0EA5E9), Color(0xFF2563EB)],
                ),
                borderRadius: BorderRadius.circular(tokens.shape.sm),
              ),
              alignment: Alignment.center,
              child: Icon(icon, size: 19, color: Colors.white),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          title,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: tokens.colors.textPrimary,
                          ),
                        ),
                      ),
                      if (badge != null) ...[const SizedBox(width: 6), badge!],
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    sub,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: tokens.colors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              Icons.chevron_right,
              size: 18,
              color: tokens.colors.textSecondary,
            ),
          ],
        ),
      ),
    );
  }
}
