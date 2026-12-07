import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/core/platform/app_platform.dart';
import 'package:noramusic/designsystem/glass/nora_liquid_glass.dart';
import 'package:noramusic/designsystem/nora_buttons.dart';
import 'package:noramusic/designsystem/nora_components.dart';
import 'package:noramusic/designsystem/nora_sheet.dart';
import 'package:noramusic/domain/models/audio_effect_settings.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/features/settings/application/audio_effects_controller.dart';
import 'package:noramusic/features/settings/presentation/settings_kit.dart';
import 'package:noramusic/features/settings/presentation/settings_state.dart';
import 'package:noramusic/infrastructure/audio/audio_route_gateway.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// 设备音色档案的精简展示列表，自定义档案固定在末尾。
const _deviceProfileItems =
    <({AudioProfileId id, String label, IconData? icon})>[
      (id: AudioProfileId.flat, label: '平直', icon: null),
      (
        id: AudioProfileId.phoneSpeaker,
        label: '手机外放',
        icon: Icons.smartphone_rounded,
      ),
      (
        id: AudioProfileId.bluetoothHeadphone,
        label: '蓝牙耳机',
        icon: Icons.headphones_rounded,
      ),
      (
        id: AudioProfileId.harmanSpeaker,
        label: '哈曼卡顿',
        icon: Icons.speaker_rounded,
      ),
      (
        id: AudioProfileId.sagitarCar,
        label: '速腾车机',
        icon: Icons.directions_car_outlined,
      ),
      (id: AudioProfileId.custom, label: '自定义', icon: Icons.tune_rounded),
    ];

/// 曲风预设名单，保留与历史预设数据一致的键名。
const _legacyPresetOrder = ['流行', '摇滚', '古典', '人声'];

/// DSP 增强项的（名称，图标）列表；顺序必须与 build 里的 dsp/supported 列表严格一致。
const _dspItems = [
  ('低音增强', Icons.graphic_eq_rounded),
  ('环绕混响', Icons.surround_sound_rounded),
  ('声道平衡', Icons.tune_rounded),
  ('动态压缩', Icons.compress_rounded),
];

/// 音质档位配置。
const _qualityOptions = [
  (quality: AudioQuality.standard, name: '流畅', format: '128 kbps'),
  (quality: AudioQuality.high, name: '高品', format: '320 kbps'),
  (quality: AudioQuality.lossless, name: '无损', format: 'FLAC'),
];

/// 音质与音效页（/settings/effects）：统一管理最高音质、按输出设备切换的音色档案、
/// 十段均衡器与 DSP 增强；播放会话建立后才能探测设备能力并应用音效。
class AudioEffectsPage extends ConsumerStatefulWidget {
  /// [backFallback] 为返回栈为空时点按返回的兜底路由。
  const AudioEffectsPage({super.key, this.backFallback = '/settings'});

  final String backFallback;

  @override
  ConsumerState<AudioEffectsPage> createState() => _AudioEffectsPageState();
}

/// 音效页状态：渲染音质/输出/均衡器/音效增强各区块；设置读取失败时保留原数据并禁用编辑。
class _AudioEffectsPageState extends ConsumerState<AudioEffectsPage> {
  // 记录已弹过绑定提示的蓝牙路由 key，保证同一未知设备只提示一次。
  String? _promptedBindingRouteKey;

  /// 快捷获取控制器，把界面操作统一转发给 audioEffectsProvider。
  AudioEffectsController get controller =>
      ref.read(audioEffectsProvider.notifier);

  @override
  Widget build(BuildContext context) {
    final tokens = NoraTokens.of(context);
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
    final hasNonZeroBands = settings.bands.any((v) => v != 0);
    final eqEnabled = ready && caps.equalizer;
    _scheduleUnknownBluetoothPrompt(state);

    return SubPageScaffold(
      title: '音质与音效',
      backFallback: widget.backFallback,
      trailing: NoraGlassIconButton(
        icon: Icons.restart_alt_rounded,
        size: 40,
        minTapSize: kMinInteractiveDimension,
        iconSize: 19,
        tooltip: '全部重置',
        semanticLabel: '全部重置',
        color: tokens.colors.textPrimary,
        onTap: _confirmReset,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (state.loadError) ...[
            NoticeBar(
              kind: NoticeBarKind.warn,
              text: '设置读取失败，点右侧重置恢复',
              trailing: MiniPillButton(
                label: '重置',
                warn: true,
                onPressed: _confirmReset,
              ),
            ),
            const SizedBox(height: 10),
          ],
          if (state.saveError != null || state.applyError != null) ...[
            NoticeBar(
              kind: NoticeBarKind.warn,
              text: [
                state.saveError,
                state.applyError,
              ].whereType<String>().join(' · '),
              trailing: MiniPillButton(
                label: '重试',
                warn: true,
                onPressed: controller.retry,
              ),
            ),
            const SizedBox(height: 10),
          ],
          const SettingsSectionHeader('音质'),
          _QualitySelectorSection(
            selected: settings.quality,
            enabled: ready,
            onSelect: controller.setQuality,
          ),
          const SizedBox(height: 14),
          _RouteBarCard(
            state: state,
            ready: ready,
            onAutoRouteChanged: controller.setAutoRoute,
            onBindTap: () => _showBindingDialog(context),
          ),
          SettingsSectionHeader(
            isIOS ? '均衡器 · 本地与已下载' : '均衡器',
            trailing: _buildEqTrailing(
              tokens: tokens,
              state: state,
              ready: ready,
              hasNonZeroBands: hasNonZeroBands,
            ),
          ),
          _EffectsGlassSurface(
            padding: const EdgeInsets.fromLTRB(0, 16, 0, 12),
            child: Opacity(
              opacity: eqEnabled ? 1.0 : 0.48,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        for (
                          var i = 0;
                          i < equalizerFrequencies.length;
                          i++
                        ) ...[
                          if (i > 0) const SizedBox(width: 4),
                          Expanded(
                            child: _EqBand(
                              freq: equalizerFrequencies[i],
                              db: settings.bands[i],
                              onChanged: eqEnabled
                                  ? (v) => controller.setBand(i, v)
                                  : null,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 14, 14, 8),
                    child: Divider(
                      height: 0.6,
                      thickness: 0.6,
                      color: tokens.colors.hairline,
                    ),
                  ),
                  _FadingPresetStrip(
                    horizontalPadding: 12,
                    children: [
                      for (var i = 0; i < _deviceProfileItems.length; i++)
                        _PresetPill(
                          label: _deviceProfileItems[i].label,
                          icon: _deviceProfileItems[i].icon,
                          selected:
                              state.activeProfile ==
                                  _deviceProfileItems[i].id &&
                              (_deviceProfileItems[i].id !=
                                      AudioProfileId.custom ||
                                  !_legacyPresetOrder.contains(
                                    settings.preset,
                                  )),
                          enabled: eqEnabled,
                          onTap: () {
                            final id = _deviceProfileItems[i].id;
                            if (id == AudioProfileId.custom) {
                              controller.setPreset('自定义');
                            } else {
                              controller.setProfile(id);
                            }
                          },
                        ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  _FadingPresetStrip(
                    horizontalPadding: 12,
                    children: [
                      for (var i = 0; i < _legacyPresetOrder.length; i++)
                        _PresetPill(
                          label: _legacyPresetOrder[i],
                          selected:
                              state.activeProfile == AudioProfileId.custom &&
                              settings.preset == _legacyPresetOrder[i],
                          enabled: eqEnabled,
                          onTap: () =>
                              controller.setPreset(_legacyPresetOrder[i]),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SettingsSectionHeader('音效增强'),
          _DspBentoGrid(
            values: dsp,
            supported: supported,
            ready: ready,
            onToggle: controller.setDsp,
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: settings.balanceEnabled && caps.balance
                ? Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: _EffectsGlassSurface(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 6,
                      ),
                      child: Row(
                        children: [
                          Text(
                            '左',
                            style: tokens.typo.caption.copyWith(
                              color: tokens.colors.textSecondary,
                            ),
                          ),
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
                          Text(
                            '右',
                            style: tokens.typo.caption.copyWith(
                              color: tokens.colors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                : const SizedBox.shrink(),
          ),
          if (!isIOS) ...[
            const SizedBox(height: 14),
            EntryRow(
              icon: Icons.compare_arrows_rounded,
              title: '输出设备 A/B 对比',
              badge: const NoraBadge('开发中', kind: NoraBadgeKind.dev),
              onTap: () => context.push('${widget.backFallback}/output'),
            ),
          ],
        ],
      ),
    );
  }

  Widget? _buildEqTrailing({
    required NoraThemeTokens tokens,
    required AudioEffectsState state,
    required bool ready,
    required bool hasNonZeroBands,
  }) {
    if (!isIOS && state.sessionId == null) {
      return Text(
        '播放后可调',
        style: tokens.typo.label.copyWith(color: tokens.colors.textTertiary),
      );
    }
    if (!state.capabilities.equalizer) {
      return Text(
        '设备不支持',
        style: tokens.typo.label.copyWith(color: tokens.colors.textTertiary),
      );
    }
    if (ready && hasNonZeroBands) {
      return MiniPillButton(
        label: '归零',
        onPressed: () => controller.setPreset('平直'),
      );
    }
    return null;
  }

  /// 弹确认对话框并重置所有音质与音效设置。
  Future<void> _confirmReset() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => NoraGlassDialog(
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
  }

  /// 检测到未绑定的新蓝牙输出时，在帧结束后弹出绑定引导。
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

  /// 弹出「这个蓝牙设备用于？」选择框，用户选定用途后把当前输出路由绑定到对应音色档案。
  Future<void> _showBindingDialog(BuildContext context) async {
    final profile = await showDialog<AudioProfileId>(
      context: context,
      builder: (context) => NoraGlassSimpleDialog(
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

/// 三档音质紧凑液态玻璃卡片组。
class _QualitySelectorSection extends StatelessWidget {
  const _QualitySelectorSection({
    required this.selected,
    required this.enabled,
    required this.onSelect,
  });

  final AudioQuality selected;
  final bool enabled;
  final ValueChanged<AudioQuality> onSelect;

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    return SizedBox(
      height: 68 * textScale.clamp(1.0, 1.35),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < _qualityOptions.length; i++) ...[
            if (i > 0) const SizedBox(width: 10),
            Expanded(
              child: _QualityTile(
                option: _qualityOptions[i],
                active: _qualityOptions[i].quality == selected,
                onTap: enabled
                    ? () => onSelect(_qualityOptions[i].quality)
                    : null,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// 单个音质卡片：居中展示档位名与码率/格式，零多余说明文字。
class _QualityTile extends StatelessWidget {
  const _QualityTile({
    required this.option,
    required this.active,
    required this.onTap,
  });

  final ({AudioQuality quality, String name, String format}) option;
  final bool active;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraTokens.of(context);
    final isDark = tokens.brightness == Brightness.dark;
    return Semantics(
      button: true,
      selected: active,
      enabled: onTap != null,
      child: _EffectsGlassSurface(
        padding: EdgeInsets.zero,
        tint: active
            ? tokens.colors.accent.withValues(alpha: isDark ? 0.22 : 0.14)
            : null,
        border: active
            ? Border.all(
                color: tokens.colors.accent.withValues(
                  alpha: isDark ? 0.78 : 0.72,
                ),
                width: 1.3,
              )
            : null,
        interactiveTouch: onTap != null,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onTap,
            borderRadius: tokens.shape.rLg,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    option.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: tokens.typo.bodyStrong.copyWith(
                      color: active
                          ? tokens.colors.accent
                          : tokens.colors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 3),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      option.format,
                      style: tokens.typo.numeric.copyWith(
                        color: active
                            ? tokens.colors.accent
                            : tokens.colors.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 输出设备状态条 + 内联「自动切换」开关。
class _RouteBarCard extends StatelessWidget {
  const _RouteBarCard({
    required this.state,
    required this.ready,
    required this.onAutoRouteChanged,
    required this.onBindTap,
  });

  final AudioEffectsState state;
  final bool ready;
  final ValueChanged<bool> onAutoRouteChanged;
  final VoidCallback onBindTap;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraTokens.of(context);
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final routeName = state.route?.name ?? '本机输出';
    final subtitle = state.route?.isRemote == true
        ? '投屏远端处理'
        : _shortProfileLabel(state.activeProfile, state.settings.preset);
    final switchControl = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          '自动切换',
          style: tokens.typo.caption.copyWith(
            color: tokens.colors.textSecondary,
          ),
        ),
        const SizedBox(width: 6),
        Switch(
          value: state.preferences.autoRoute,
          onChanged: ready && state.capabilities.equalizer
              ? onAutoRouteChanged
              : null,
        ),
      ],
    );

    return _EffectsGlassSurface(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final stacked = constraints.maxWidth < 250 || textScale >= 1.35;
          final routeHeader = Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: tokens.colors.accentSubtle,
                  borderRadius: tokens.shape.rSm,
                ),
                alignment: Alignment.center,
                child: Icon(
                  _routeIcon(state.route?.kind),
                  size: 19,
                  color: tokens.colors.accent,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      routeName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: tokens.typo.bodyStrong.copyWith(
                        color: tokens.colors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: tokens.typo.caption.copyWith(
                        color: tokens.colors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              if (!stacked) ...[const SizedBox(width: 8), switchControl],
            ],
          );

          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              routeHeader,
              if (stacked) ...[
                const SizedBox(height: 8),
                Align(alignment: Alignment.centerRight, child: switchControl),
              ],
              if (state.needsBinding) ...[
                const SizedBox(height: 10),
                NoraGlassPillButton(
                  label: '绑定设备音色',
                  icon: Icons.link_rounded,
                  accentTinted: true,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  textStyle: tokens.typo.caption.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                  onTap: onBindTap,
                ),
              ],
            ],
          );
        },
      ),
    );
  }

  static String _shortProfileLabel(AudioProfileId profile, String preset) =>
      switch (profile) {
        AudioProfileId.flat => '平直',
        AudioProfileId.phoneSpeaker => '手机外放',
        AudioProfileId.bluetoothHeadphone => '蓝牙耳机',
        AudioProfileId.harmanSpeaker => '哈曼卡顿',
        AudioProfileId.sagitarCar => '速腾车机',
        AudioProfileId.custom =>
          _legacyPresetOrder.contains(preset) ? preset : '自定义',
      };

  static IconData _routeIcon(AudioOutputKind? kind) => switch (kind) {
    AudioOutputKind.bluetooth => Icons.bluetooth_audio_rounded,
    AudioOutputKind.wiredHeadphone => Icons.headphones_rounded,
    AudioOutputKind.car => Icons.directions_car_outlined,
    AudioOutputKind.usb => Icons.usb_rounded,
    AudioOutputKind.remote => Icons.cast_connected_rounded,
    AudioOutputKind.builtinSpeaker ||
    AudioOutputKind.unknown ||
    null => Icons.volume_up_outlined,
  };
}

/// 音色/曲风预设胶囊，可附带设备小图标。
class _PresetPill extends StatelessWidget {
  const _PresetPill({
    required this.label,
    required this.selected,
    required this.enabled,
    required this.onTap,
    this.icon,
  });

  final String label;
  final IconData? icon;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraTokens.of(context);
    return Semantics(
      button: true,
      selected: selected,
      enabled: enabled,
      child: NoraGlassPillButton(
        label: label,
        icon: icon,
        iconSize: 15,
        selected: selected,
        lite: true,
        enableBlur: false,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        textStyle: tokens.typo.caption.copyWith(fontWeight: FontWeight.w600),
        onTap: enabled ? onTap : null,
      ),
    );
  }
}

/// 2×2 交互式音效增强 Bento 网格，窄宽度或大字号下自动回退单列。
class _DspBentoGrid extends StatelessWidget {
  const _DspBentoGrid({
    required this.values,
    required this.supported,
    required this.ready,
    required this.onToggle,
  });

  final List<bool> values;
  final List<bool> supported;
  final bool ready;
  final void Function(int index, bool value) onToggle;

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    return LayoutBuilder(
      builder: (context, constraints) {
        final singleColumn = constraints.maxWidth < 300 || textScale >= 1.45;
        if (singleColumn) {
          return Column(
            children: [
              for (var i = 0; i < _dspItems.length; i++) ...[
                if (i > 0) const SizedBox(height: 10),
                _DspBentoTile(
                  icon: _dspItems[i].$2,
                  title: _dspItems[i].$1,
                  value: values[i],
                  enabled: ready && supported[i],
                  onTap: () => onToggle(i, !values[i]),
                ),
              ],
            ],
          );
        }

        return Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: _DspBentoTile(
                    icon: _dspItems[0].$2,
                    title: _dspItems[0].$1,
                    value: values[0],
                    enabled: ready && supported[0],
                    onTap: () => onToggle(0, !values[0]),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _DspBentoTile(
                    icon: _dspItems[1].$2,
                    title: _dspItems[1].$1,
                    value: values[1],
                    enabled: ready && supported[1],
                    onTap: () => onToggle(1, !values[1]),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: _DspBentoTile(
                    icon: _dspItems[2].$2,
                    title: _dspItems[2].$1,
                    value: values[2],
                    enabled: ready && supported[2],
                    onTap: () => onToggle(2, !values[2]),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _DspBentoTile(
                    icon: _dspItems[3].$2,
                    title: _dspItems[3].$1,
                    value: values[3],
                    enabled: ready && supported[3],
                    onTap: () => onToggle(3, !values[3]),
                  ),
                ),
              ],
            ),
          ],
        );
      },
    );
  }
}

/// 单个音效增强 Bento 磁贴：图标 + 标题 + 状态指示，无冗余副标题。
class _DspBentoTile extends StatelessWidget {
  const _DspBentoTile({
    required this.icon,
    required this.title,
    required this.value,
    required this.enabled,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final bool value;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraTokens.of(context);
    final isDark = tokens.brightness == Brightness.dark;
    final active = enabled && value;

    return Semantics(
      button: true,
      toggled: value,
      enabled: enabled,
      label: title,
      child: _EffectsGlassSurface(
        padding: EdgeInsets.zero,
        tint: active
            ? tokens.colors.accent.withValues(alpha: isDark ? 0.22 : 0.14)
            : null,
        border: active
            ? Border.all(
                color: tokens.colors.accent.withValues(
                  alpha: isDark ? 0.78 : 0.72,
                ),
                width: 1.25,
              )
            : null,
        interactiveTouch: enabled,
        child: Opacity(
          opacity: enabled ? 1.0 : 0.45,
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: enabled ? onTap : null,
              borderRadius: tokens.shape.rLg,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 12,
                ),
                child: Row(
                  children: [
                    Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        color: active
                            ? tokens.colors.accentSubtle
                            : tokens.colors.surfaceSunken,
                        borderRadius: tokens.shape.rSm,
                      ),
                      alignment: Alignment.center,
                      child: Icon(
                        icon,
                        size: 17,
                        color: active
                            ? tokens.colors.accent
                            : tokens.colors.textSecondary,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: tokens.typo.bodyStrong.copyWith(
                          color: tokens.colors.textPrimary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    active
                        ? Icon(
                            Icons.check_circle_rounded,
                            size: 18,
                            color: tokens.colors.accent,
                          )
                        : Container(
                            width: 16,
                            height: 16,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: tokens.colors.hairlineStrong,
                                width: 1.4,
                              ),
                            ),
                          ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 均衡器单个频段的竖向滑杆：拖动或点按轨道把纵向位置换算为 ±12dB 增益。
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

/// 频段滑杆状态：拖拽期间关闭位置动画保证跟手，松手后恢复缓动回弹。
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
    final tokens = NoraTokens.of(context);
    final fillH = 7 + (_h - 14) * ((widget.db + 12) / 24);
    final dur = _drag ? Duration.zero : const Duration(milliseconds: 260);
    return Column(
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            widget.db > 0 ? '+${widget.db}' : '${widget.db}',
            style: tokens.typo.label.copyWith(
              color: widget.onChanged != null
                  ? tokens.colors.accent
                  : tokens.colors.textSecondary,
            ),
          ),
        ),
        const SizedBox(height: 6),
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
                width: 24,
                height: _h,
                decoration: BoxDecoration(
                  color: tokens.colors.surfaceSunken,
                  borderRadius: tokens.shape.rSm,
                ),
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned(
                      left: 4,
                      right: 4,
                      top: _h / 2 - 0.5,
                      child: Container(
                        height: 1,
                        color: tokens.colors.hairlineStrong,
                      ),
                    ),
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: AnimatedContainer(
                        duration: dur,
                        curve: Curves.easeOutCubic,
                        height: fillH,
                        decoration: BoxDecoration(
                          color: tokens.colors.accent,
                          borderRadius: tokens.shape.rSm,
                        ),
                      ),
                    ),
                    AnimatedPositioned(
                      duration: dur,
                      curve: Curves.easeOutCubic,
                      left: 3,
                      bottom: fillH - 7,
                      child: Container(
                        width: 18,
                        height: 13,
                        decoration: BoxDecoration(
                          color: tokens.colors.canvasElevated,
                          borderRadius: tokens.shape.rXs,
                          boxShadow: [
                            BoxShadow(
                              color: tokens.colors.shadow.withValues(
                                alpha: 0.28,
                              ),
                              blurRadius: 6,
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
        const SizedBox(height: 6),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            widget.freq,
            style: tokens.typo.label.copyWith(
              color: tokens.colors.textSecondary,
            ),
          ),
        ),
      ],
    );
  }
}

/// 音效页统一玻璃容器：开启磨玻璃时使用真液态玻璃表面，关闭时回退为语义表面卡片。
class _EffectsGlassSurface extends ConsumerWidget {
  const _EffectsGlassSurface({
    required this.child,
    required this.padding,
    this.tint,
    this.border,
    this.interactiveTouch = false,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? tint;
  final BoxBorder? border;
  final bool interactiveTouch;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = NoraTokens.of(context);
    final frostedEnabled = ref.watch(
      settingsProvider.select((s) => s.frostedGlass),
    );
    if (frostedEnabled) {
      return NoraLiquidGlassSurface(
        intensity: GlassIntensity.medium,
        borderRadius: tokens.shape.rLg,
        padding: padding,
        tint: tint,
        border: border,
        interactiveTouch: interactiveTouch,
        child: child,
      );
    }
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: Color.alphaBlend(
          tint ?? Colors.transparent,
          tokens.colors.surface.withValues(alpha: 1.0),
        ),
        borderRadius: tokens.shape.rLg,
        border: border ?? Border.all(color: tokens.colors.hairline, width: 0.7),
      ),
      child: child,
    );
  }
}

/// 带动态左右渐隐边缘的横向预设胶囊条，避免滚动边界被生硬裁切。
class _FadingPresetStrip extends StatefulWidget {
  const _FadingPresetStrip({
    required this.horizontalPadding,
    required this.children,
  });

  final double horizontalPadding;
  final List<Widget> children;

  @override
  State<_FadingPresetStrip> createState() => _FadingPresetStripState();
}

class _FadingPresetStripState extends State<_FadingPresetStrip> {
  static const _fadeDistance = 24.0;
  final _scrollController = ScrollController();
  double _leftFade = 0.0;
  double _rightFade = 0.0;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_updateFades);
    WidgetsBinding.instance.addPostFrameCallback((_) => _updateFades());
  }

  @override
  void dispose() {
    _scrollController.removeListener(_updateFades);
    _scrollController.dispose();
    super.dispose();
  }

  void _updateFades() {
    if (!mounted || !_scrollController.hasClients) return;
    final pos = _scrollController.position;
    final nextLeft = pos.maxScrollExtent <= 0.5
        ? 0.0
        : (pos.pixels / _fadeDistance).clamp(0.0, 1.0);
    final nextRight = pos.maxScrollExtent <= 0.5
        ? 0.0
        : ((pos.maxScrollExtent - pos.pixels) / _fadeDistance).clamp(0.0, 1.0);
    if ((nextLeft - _leftFade).abs() > 0.01 ||
        (nextRight - _rightFade).abs() > 0.01) {
      setState(() {
        _leftFade = nextLeft;
        _rightFade = nextRight;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final strip = NotificationListener<ScrollMetricsNotification>(
      onNotification: (_) {
        _updateFades();
        return false;
      },
      child: SingleChildScrollView(
        controller: _scrollController,
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        padding: EdgeInsets.symmetric(
          horizontal: widget.horizontalPadding,
          vertical: 3,
        ),
        child: Row(
          children: [
            for (var i = 0; i < widget.children.length; i++) ...[
              if (i > 0) const SizedBox(width: 8),
              widget.children[i],
            ],
          ],
        ),
      ),
    );

    if (_leftFade <= 0.0 && _rightFade <= 0.0) {
      return strip;
    }

    return ShaderMask(
      blendMode: BlendMode.dstIn,
      shaderCallback: (bounds) {
        final width = bounds.width;
        if (width <= 0) {
          return const LinearGradient(
            colors: [Colors.black, Colors.black],
          ).createShader(bounds);
        }
        final stop = (_fadeDistance / width).clamp(0.02, 0.25);
        return LinearGradient(
          colors: [
            Colors.black.withValues(alpha: 1.0 - _leftFade),
            Colors.black,
            Colors.black,
            Colors.black.withValues(alpha: 1.0 - _rightFade),
          ],
          stops: [0.0, stop, 1.0 - stop, 1.0],
        ).createShader(bounds);
      },
      child: strip,
    );
  }
}
