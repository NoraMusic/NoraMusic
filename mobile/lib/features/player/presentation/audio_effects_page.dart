import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/core/platform/app_platform.dart';
import 'package:noramusic/designsystem/nora_backdrop.dart';
import 'package:noramusic/designsystem/nora_buttons.dart';
import 'package:noramusic/designsystem/nora_fixed_header_layout.dart';
import 'package:noramusic/domain/models/audio_effect_settings.dart';
import 'package:noramusic/features/player/presentation/player_glass_panel.dart';
import 'package:noramusic/features/settings/application/audio_effects_controller.dart';
import 'package:noramusic/infrastructure/audio/audio_effect_gateway.dart';
import 'package:noramusic/routing/route_pages.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// 播放界面进入的临时音效页。此处的设置只作用于当前播放会话,
/// 刻意不做持久化。
class AudioEffectsPage extends ConsumerStatefulWidget {
  /// 创建当前歌曲音效页。
  const AudioEffectsPage({super.key});

  /// 创建音效页状态。
  @override
  ConsumerState<AudioEffectsPage> createState() => _AudioEffectsPageState();
}

/// 音效页状态：读取音效控制器并把临时设置回写到当前播放会话。
class _AudioEffectsPageState extends ConsumerState<AudioEffectsPage> {
  static const _toolbarButtonSize = 40.0;
  static const _presetGap = 10.0;

  /// 音效业务状态（能力、路由、临时设置等）。
  AudioEffectsState get _effects => ref.read(audioEffectsProvider);

  /// 面板展示的生效设置：临时设置优先于全局设置。
  AudioEffectSettings get _settings =>
      _effects.temporarySettings ?? _effects.settings;

  /// 当前设备支持的处理能力，决定各控件可用性。
  AudioEffectCapabilities get _capabilities => _effects.capabilities;

  /// 当前音频会话 id；为空表示未在播放，音效不可调。
  int? get _sessionId => _effects.sessionId;

  bool get _canAdjustEqualizer => _sessionId != null && _capabilities.equalizer;

  /// 监听音效状态变化并重建面板；任何设置改动都会即时应用到当前歌曲。
  @override
  Widget build(BuildContext context) {
    ref.watch(audioEffectsProvider);
    final tokens = NoraTokens.of(context);
    final pageInsets = tokens.space.pageInsets;
    // 圆钮在 48 dp 触控区内居中，外移触控边界使可见轮廓对齐正文。
    const buttonInset = (kMinInteractiveDimension - _toolbarButtonSize) / 2;

    return Scaffold(
      body: NoraPageBackdrop(
        child: NoraFixedHeaderLayout(
          headerPadding: pageInsets.copyWith(
            left: pageInsets.left - buttonInset,
            top: tokens.space.sm,
            right: pageInsets.right - buttonInset,
            bottom: tokens.space.xs,
          ),
          header: Row(
            spacing: tokens.space.sm,
            children: [
              NoraGlassIconButton(
                icon: Icons.arrow_back,
                size: _toolbarButtonSize,
                iconSize: 20,
                minTapSize: kMinInteractiveDimension,
                tooltip: '返回',
                onTap: () => routeBack(context, '/player'),
              ),
              Expanded(
                child: Semantics(
                  header: true,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      '当前歌曲音效',
                      maxLines: 1,
                      softWrap: false,
                      style: tokens.typo.toolbarTitle.copyWith(
                        color: tokens.colors.textPrimary,
                      ),
                    ),
                  ),
                ),
              ),
              NoraGlassIconButton(
                icon: Icons.refresh,
                size: _toolbarButtonSize,
                iconSize: 20,
                minTapSize: kMinInteractiveDimension,
                tooltip: '重置临时音效',
                onTap: _resetAll,
              ),
            ],
          ),
          body: ListView(
            padding: pageInsets.copyWith(
              top: tokens.space.sm,
              bottom:
                  MediaQuery.paddingOf(context).bottom +
                  tokens.space.huge +
                  tokens.space.xs,
            ),
            children: [
              _status(tokens),
              SizedBox(height: tokens.space.lg),
              _buildRouteSummary(tokens),
              SizedBox(height: tokens.space.xl),
              _buildPresets(tokens),
              SizedBox(height: tokens.space.xl),
              _buildEqualizer(context, tokens),
              SizedBox(height: tokens.space.xl),
              _buildAudioEffects(tokens),
            ],
          ),
        ),
      ),
    );
  }

  /// 顶部状态文案：应用错误优先展示并附重试,其余按会话/能力给出提示。
  Widget _status(NoraThemeTokens tokens) {
    final error = _effects.applyError;
    final text =
        error ??
        (_sessionId == null
            ? (isIOS ? '播放本地音频后可调节当前歌曲' : '播放歌曲后即可调节 · 仅作用当前歌曲')
            : _effects.pending
            ? '正在应用到当前歌曲…'
            : _capabilities.equalizer
            ? '仅作用当前歌曲 · 切歌后恢复全局音效'
            : '当前设备不支持音效处理');
    final style = tokens.typo.caption.copyWith(
      color: tokens.colors.textSecondary,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (error == null)
          _SingleLineText(text, style: style)
        else ...[
          _TruncatedText(error, style: style),
          TextButton(
            onPressed: () => ref.read(audioEffectsProvider.notifier).retry(),
            child: const Text('重试应用', maxLines: 1),
          ),
        ],
      ],
    );
  }

  /// 均衡器预设与输出档案快捷入口；无会话或设备不支持均衡器时禁用。
  Widget _buildPresets(NoraThemeTokens tokens) {
    Widget presetChip(String preset) {
      final isFlat = preset == '平直';
      return _PresetChip(
        label: preset,
        selected: _isSelected(preset),
        onTap: _canAdjustEqualizer
            ? () => _update(
                _settings.copyWith(
                  preset: isFlat ? '自定义' : preset,
                  bands: isFlat
                      ? List.filled(equalizerFrequencies.length, 0)
                      : equalizerPresets[preset],
                ),
              )
            : null,
      );
    }

    Widget profileChip(AudioProfileId profile) => _PresetChip(
      label: profile.label,
      selected: _effects.activeProfile == profile,
      onTap: _canAdjustEqualizer ? () => _updateProfile(profile) : null,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _sectionTitle(tokens, '切换档案'),
        SizedBox(height: tokens.space.md),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: _presetGap,
          children: [
            Row(
              spacing: _presetGap,
              children: [
                for (final preset in ['流行', '摇滚', '古典', '人声'])
                  Expanded(child: presetChip(preset)),
              ],
            ),
            Row(
              spacing: _presetGap,
              children: [
                Expanded(child: presetChip('平直')),
                Expanded(
                  flex: 3,
                  child: profileChip(AudioProfileId.phoneSpeaker),
                ),
              ],
            ),
            Row(
              spacing: _presetGap,
              children: [
                Expanded(child: profileChip(AudioProfileId.bluetoothHeadphone)),
                Expanded(child: profileChip(AudioProfileId.harmanSpeaker)),
              ],
            ),
            profileChip(AudioProfileId.sagitarCar),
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
    final secondary = tokens.typo.caption.copyWith(
      color: tokens.colors.textSecondary,
    );
    return _Panel(
      compact: true,
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: tokens.colors.accent.withValues(alpha: 0.14),
              borderRadius: tokens.shape.rSm,
              border: Border.all(
                color: tokens.colors.accent.withValues(alpha: 0.24),
                width: 0.7,
              ),
            ),
            alignment: Alignment.center,
            child: Icon(
              Icons.volume_up_outlined,
              size: tokens.heights.iconMd,
              color: tokens.colors.accent,
            ),
          ),
          SizedBox(width: tokens.space.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: tokens.space.xs,
              children: [
                _TruncatedText(
                  '当前输出：$output',
                  style: tokens.typo.bodyStrong.copyWith(
                    color: tokens.colors.textPrimary,
                  ),
                ),
                _SingleLineText(
                  '${_effects.profileSource} · $profile',
                  style: secondary,
                ),
                if (route?.isRemote == true)
                  _SingleLineText('由远程设备处理', style: secondary),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// 十段均衡器面板；手动拖动任一频段后档案标记为自定义。
  Widget _buildEqualizer(BuildContext context, NoraThemeTokens tokens) {
    final sliderTheme = SliderTheme.of(context).copyWith(
      trackHeight: 5,
      trackShape: const GappedSliderTrackShape(),
      trackGap: 0,
      thumbShape: const RoundSliderThumbShape(
        enabledThumbRadius: 8,
        elevation: 0,
        pressedElevation: 0,
      ),
      overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
      tickMarkShape: const RoundSliderTickMarkShape(tickMarkRadius: 0.8),
      activeTrackColor: tokens.colors.accent,
      inactiveTrackColor: tokens.colors.surfaceSunken,
      thumbColor: tokens.colors.textOnAccent,
      overlayColor: tokens.colors.accentSubtle,
      activeTickMarkColor: tokens.colors.textOnAccent.withValues(alpha: 0.55),
      inactiveTickMarkColor: tokens.colors.textSecondary.withValues(
        alpha: 0.45,
      ),
      showValueIndicator: ShowValueIndicator.never,
    );

    return _Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _sectionTitle(tokens, '十段均衡器'),
          SizedBox(height: tokens.space.lg),
          SliderTheme(
            data: sliderTheme,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final textScaler = MediaQuery.textScalerOf(context);
                final baseStyle = tokens.typo.label.copyWith(
                  fontFeatures: const [FontFeature.tabularFigures()],
                );
                final painter = TextPainter(
                  maxLines: 1,
                  textDirection: TextDirection.ltr,
                  textScaler: textScaler,
                  locale: Localizations.maybeLocaleOf(context),
                );
                final measureStyle = DefaultTextStyle.of(context).style
                    .merge(baseStyle);
                final bold = MediaQuery.boldTextOf(context);
                var widest = 0.0;
                var lineHeight = 0.0;

                // 以所有频段和 dB 极值计算共享字号，拖动时文字尺寸保持稳定。
                for (final label in [...equalizerFrequencies, '-12', '+12']) {
                  painter.text = TextSpan(
                    text: label,
                    style: bold
                        ? measureStyle.copyWith(fontWeight: FontWeight.bold)
                        : measureStyle,
                  );
                  painter.layout();
                  widest = math.max(widest, painter.width);
                  lineHeight = math.max(lineHeight, painter.height);
                }
                painter.dispose();

                final columnWidth =
                    constraints.maxWidth / equalizerFrequencies.length;
                final labelWidth = math.max(0.0, columnWidth - tokens.space.xs);
                final fit = math.min(1.0, labelWidth / widest);
                final labelStyle = baseStyle.copyWith(
                  fontSize: textScaler.scale(baseStyle.fontSize!) * fit,
                );
                final labelHeight = math.max(
                  tokens.space.lg,
                  (lineHeight * fit).ceilToDouble(),
                );

                return Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    for (var i = 0; i < equalizerFrequencies.length; i++)
                      Expanded(
                        child: _EqSlider(
                          label: equalizerFrequencies[i],
                          value: _settings.bands[i],
                          enabled: _canAdjustEqualizer,
                          labelStyle: labelStyle,
                          labelHeight: labelHeight,
                          onChanged: (value) {
                            final bands = List<int>.of(_settings.bands)
                              ..[i] = value;
                            _update(
                              _settings.copyWith(preset: '自定义', bands: bands),
                            );
                          },
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  /// 低音/混响/压缩开关面板，按设备能力逐项启用。
  Widget _buildAudioEffects(NoraThemeTokens tokens) {
    final divider = Divider(
      height: 1,
      thickness: 1,
      color: tokens.colors.hairline,
    );
    return _Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _EffectRow(
            title: '低音增强',
            description: '强化低频下潜与弹性',
            value: _settings.bass,
            enabled: _canAdjustEqualizer,
            onChanged: (value) => _update(_settings.copyWith(bass: value)),
          ),
          divider,
          _EffectRow(
            title: '环绕混响',
            description: '模拟厅堂空间感',
            value: _settings.reverb,
            enabled: _sessionId != null && _capabilities.reverb,
            onChanged: (value) => _update(_settings.copyWith(reverb: value)),
          ),
          divider,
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
  Widget _sectionTitle(NoraThemeTokens tokens, String title) => _SingleLineText(
    title,
    style: tokens.typo.heading.copyWith(color: tokens.colors.textPrimary),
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
  const _Panel({required this.child, this.compact = false});

  final Widget child;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraTokens.of(context);
    final isDark = tokens.brightness == Brightness.dark;
    final highlight = isDark
        ? tokens.colors.textPrimary
        : tokens.colors.surface;
    return PlayerGlassPanel(
      padding: EdgeInsets.symmetric(
        horizontal: tokens.space.xl,
        vertical: compact ? tokens.space.lg : tokens.space.xl,
      ),
      borderRadius: tokens.shape.rLg,
      border: Border.all(
        color: highlight.withValues(
          alpha: isDark
              ? tokens.glass.borderOpacityDark
              : tokens.glass.borderOpacityLight,
        ),
      ),
      child: child,
    );
  }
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
    final tokens = NoraTokens.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      spacing: tokens.space.sm,
      children: [
        Expanded(
          child: Padding(
            padding: EdgeInsets.symmetric(vertical: tokens.space.sm),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: tokens.space.xs,
              children: [
                _SingleLineText(
                  title,
                  style: tokens.typo.bodyStrong.copyWith(
                    color: tokens.colors.textPrimary,
                  ),
                ),
                _SingleLineText(
                  enabled ? description : '当前设备不可用',
                  style: tokens.typo.caption.copyWith(
                    color: tokens.colors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ),
        Switch(
          padding: EdgeInsets.zero,
          value: value,
          onChanged: enabled ? onChanged : null,
        ),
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
    required this.labelStyle,
    required this.labelHeight,
  });

  static const _sliderHeight = 184.0;

  final String label;
  final int value;
  final bool enabled;
  final ValueChanged<int> onChanged;
  final TextStyle labelStyle;
  final double labelHeight;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraTokens.of(context);

    Widget bandLabel(String text, Color color) => ExcludeSemantics(
      child: SizedBox(
        height: labelHeight,
        child: Center(
          child: Text(
            text,
            maxLines: 1,
            softWrap: false,
            textScaler: TextScaler.noScaling,
            style: labelStyle.copyWith(color: color),
          ),
        ),
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        bandLabel(value > 0 ? '+$value' : '$value', tokens.colors.accent),
        SizedBox(
          height: _sliderHeight,
          width: double.infinity,
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: RotatedBox(
              quarterTurns: 3,
              child: Slider(
                value: value.toDouble(),
                min: -12,
                max: 12,
                divisions: 24,
                label: '$label Hz',
                semanticFormatterCallback: (v) => '${v.round()} dB',
                onChanged: enabled ? (v) => onChanged(v.round()) : null,
              ),
            ),
          ),
        ),
        bandLabel(label, tokens.colors.textSecondary),
      ],
    );
  }
}

/// 预设/档案选择胶囊，选中态用强调色并带液态玻璃质感。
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
    final tokens = NoraTokens.of(context);
    final chip = NoraGlassPillButton(
      label: label,
      selected: selected,
      height: 40,
      fullWidth: true,
      fitLabel: true,
      padding: EdgeInsets.symmetric(
        horizontal: tokens.space.sm,
        vertical: tokens.space.xs,
      ),
      textStyle: tokens.typo.bodyStrong,
      onTap: onTap,
    );
    return onTap == null ? Opacity(opacity: 0.45, child: chip) : chip;
  }
}

/// 固定文案优先随系统字号放大，空间不足时保留完整单行。
class _SingleLineText extends StatelessWidget {
  const _SingleLineText(this.text, {required this.style});

  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) => FittedBox(
    alignment: AlignmentDirectional.centerStart,
    fit: BoxFit.scaleDown,
    child: Text(text, style: style, maxLines: 1, softWrap: false),
  );
}

/// 任意长度的设备名和错误文案保持单行，长按可查看全文。
class _TruncatedText extends StatelessWidget {
  const _TruncatedText(this.text, {required this.style});

  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: text,
    excludeFromSemantics: true,
    child: LayoutBuilder(
      builder: (context, constraints) {
        final fontSize = style.fontSize!;
        final scaledSize = MediaQuery.textScalerOf(context).scale(fontSize);
        // 优先保留全文，缩到基础字号后才省略。
        final maxWidth =
            constraints.maxWidth * math.max(1.0, scaledSize / fontSize);
        return FittedBox(
          alignment: AlignmentDirectional.centerStart,
          fit: BoxFit.scaleDown,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: maxWidth),
            child: Text(
              text,
              style: style,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        );
      },
    ),
  );
}
