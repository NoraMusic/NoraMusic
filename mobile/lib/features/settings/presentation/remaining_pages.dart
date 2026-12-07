import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:noramusic/features/player/application/audio_cache_providers.dart';
import 'package:noramusic/designsystem/cover_image.dart';
import 'package:noramusic/features/catalog/presentation/catalog_artwork.dart';
import 'package:noramusic/features/player/presentation/player_artwork.dart';
import 'package:noramusic/features/player/presentation/player_glass_panel.dart';
import 'package:noramusic/designsystem/source_chip.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/designsystem/glass/nora_liquid_glass.dart';
import 'package:noramusic/designsystem/nora_backdrop.dart';
import 'package:noramusic/designsystem/nora_buttons.dart';
import 'package:noramusic/designsystem/nora_components.dart';
import 'package:noramusic/designsystem/nora_fixed_header_layout.dart';
import 'package:noramusic/designsystem/skeleton/nora_skeleton.dart';
import 'package:noramusic/routing/route_pages.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/features/library/application/local_music.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';
import 'package:noramusic/features/player/presentation/song_metadata.dart';
import 'package:noramusic/features/settings/presentation/settings_kit.dart';
import 'package:noramusic/features/settings/presentation/settings_state.dart';
import 'package:noramusic/features/settings/application/cache_storage.dart';

/// 存储与缓存页 —— 展示目录/封面与音频缓存占用,提供缓存策略开关、
/// 分类清理入口和缓存上限调整。清理均先弹确认框,避免误删。
class StoragePage extends ConsumerWidget {
  /// 创建存储与缓存页。
  const StoragePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = NoraTokens.of(context);
    final s = ref.watch(settingsProvider);
    final usage = ref.watch(cacheUsageProvider);
    final audioUsage = ref.watch(audioCacheUsageProvider);
    final audioCache = ref.watch(audioFileCacheProvider);
    final maintenance = ref.watch(cacheMaintenanceProvider);
    final cache = ref.read(cacheMaintenanceProvider.notifier);
    final limit = usage.asData?.value.maxBytes;
    final selected = cacheLimits.entries
        .where((entry) => entry.value == limit)
        .firstOrNull
        ?.key;
    final catalogBytes = usage.asData?.value.usedBytes ?? 0;
    final audioBytes = audioUsage.asData?.value ?? 0;
    final hasUsage = usage.hasValue;
    String formatMb(int bytes) => '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';

    return SubPageScaffold(
      title: '存储与缓存',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          NoraSkeletonTransition(
            loading: usage.isLoading && !hasUsage,
            skeleton: const SettingsListSkeleton(
              rowCount: 1,
              showLeading: false,
              trailing: false,
              widthFactors: [0.86, 0.54],
              label: '加载缓存占用信息',
            ),
            child: usage.when(
              skipLoadingOnReload: true,
              data: (value) => _StorageUsageCard(
                catalogBytes: value.usedBytes,
                audioBytes: audioBytes,
                maxBytes: value.maxBytes,
              ),
              loading: () => const SizedBox.shrink(),
              error: (_, _) => PanelCard(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    icon: const Icon(Icons.refresh_rounded),
                    label: const Text('读取占用失败，点击重试'),
                    onPressed: () => ref.invalidate(cacheUsageProvider),
                  ),
                ),
              ),
            ),
          ),
          if (s.cacheSettingsError != null) ...[
            SizedBox(height: tokens.space.sm),
            NoticeBar(text: s.cacheSettingsError!),
          ],
          if (audioCache.lastError != null) ...[
            SizedBox(height: tokens.space.sm),
            NoticeBar(text: audioCache.lastError!),
          ],
          if (maintenance.isLoading) ...[
            SizedBox(height: tokens.space.sm),
            const LinearProgressIndicator(),
          ],
          if (maintenance.hasError) ...[
            SizedBox(height: tokens.space.sm),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('缓存操作失败，点击重试'),
                onPressed: cache.retry,
              ),
            ),
          ],
          SizedBox(height: tokens.space.lg),
          const SectionTitle('缓存管理'),
          SizedBox(height: tokens.space.sm),
          PanelCard(
            padding: EdgeInsets.symmetric(
              horizontal: tokens.space.lg,
              vertical: tokens.space.xs,
            ),
            child: Column(
              children: [
                IgnorePointer(
                  ignoring: s.savingCacheSettings,
                  child: ToggleRow(
                    title: '自动缓存音乐',
                    value: s.autoCache,
                    onChanged: (v) =>
                        ref.read(settingsProvider.notifier).setAutoCache(v),
                  ),
                ),
                Divider(height: 1, color: tokens.colors.hairline),
                _StorageCleanRow(
                  title: '音频缓存',
                  sizeText: hasUsage ? formatMb(audioBytes) : '—',
                  disabled: maintenance.isLoading || audioBytes <= 0,
                  onClear: cache.clearAudio,
                ),
                Divider(height: 1, color: tokens.colors.hairline),
                _StorageCleanRow(
                  title: '目录与封面缓存',
                  sizeText: hasUsage ? formatMb(catalogBytes) : '—',
                  disabled: maintenance.isLoading || catalogBytes <= 0,
                  onClear: cache.clear,
                ),
              ],
            ),
          ),
          SizedBox(height: tokens.space.lg),
          const SectionTitle('缓存上限'),
          SizedBox(height: tokens.space.sm),
          PanelCard(
            padding: EdgeInsets.all(tokens.space.md),
            child: IgnorePointer(
              ignoring: maintenance.isLoading || selected == null,
              child: _LimitGrid(
                options: const [
                  '512MB',
                  '1GB',
                  '2GB',
                  '4GB',
                  '8GB',
                  '10GB',
                  '16GB',
                  '20GB',
                  '30GB',
                ],
                selected: selected ?? '',
                onChanged: cache.setLimit,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 存储占用可视化卡片：总占用、上限与分段进度条。
class _StorageUsageCard extends StatelessWidget {
  const _StorageUsageCard({
    required this.catalogBytes,
    required this.audioBytes,
    required this.maxBytes,
  });

  final int catalogBytes;
  final int audioBytes;
  final int maxBytes;

  static String _formatSize(int bytes) {
    final mb = bytes / (1024 * 1024);
    if (mb >= 1024) return '${(mb / 1024).toStringAsFixed(2)} GB';
    return '${mb.toStringAsFixed(1)} MB';
  }

  static String _formatLimit(int bytes) {
    final mb = bytes / (1024 * 1024);
    if (mb >= 1024) return '${(mb / 1024).round()} GB';
    return '${mb.round()} MB';
  }

  @override
  Widget build(BuildContext context) {
    final tokens = NoraTokens.of(context);
    final totalBytes = catalogBytes + audioBytes;
    final safeMax = math.max(1, maxBytes);
    final audioRatio = (audioBytes / safeMax).clamp(0.0, 1.0);
    final catalogRatio =
        (catalogBytes / safeMax).clamp(0.0, math.max(0.0, 1.0 - audioRatio));

    return PanelCard(
      padding: EdgeInsets.all(tokens.space.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                _formatSize(totalBytes),
                style: tokens.typo.heading.copyWith(
                  fontWeight: FontWeight.w700,
                  color: tokens.colors.textPrimary,
                ),
              ),
              SizedBox(width: tokens.space.xs + tokens.space.xxs),
              Text(
                '/ ${_formatLimit(maxBytes)}',
                style: tokens.typo.caption.copyWith(
                  color: tokens.colors.textTertiary,
                ),
              ),
            ],
          ),
          SizedBox(height: tokens.space.md),
          ClipRRect(
            borderRadius: tokens.shape.rPill,
            child: SizedBox(
              height: 8,
              child: ColoredBox(
                color: tokens.colors.surfaceSunken,
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final full = constraints.maxWidth;
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (audioRatio > 0)
                          SizedBox(
                            width: math.max(4, full * audioRatio),
                            child: ColoredBox(color: tokens.colors.accent),
                          ),
                        if (catalogRatio > 0)
                          SizedBox(
                            width: math.max(4, full * catalogRatio),
                            child: ColoredBox(
                              color: tokens.colors.accent.withValues(
                                alpha: 0.36,
                              ),
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
          SizedBox(height: tokens.space.md),
          Wrap(
            spacing: tokens.space.lg,
            runSpacing: tokens.space.xs,
            children: [
              _UsageLegend(
                color: tokens.colors.accent,
                label: '音频 ${_formatSize(audioBytes)}',
              ),
              _UsageLegend(
                color: tokens.colors.accent.withValues(alpha: 0.36),
                label: '目录与封面 ${_formatSize(catalogBytes)}',
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _UsageLegend extends StatelessWidget {
  const _UsageLegend({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraTokens.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox.square(
          dimension: 8,
          child: DecoratedBox(
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
        ),
        SizedBox(width: tokens.space.xs + tokens.space.xxs),
        Text(
          label,
          style: tokens.typo.caption.copyWith(
            color: tokens.colors.textSecondary,
          ),
        ),
      ],
    );
  }
}

class _StorageCleanRow extends StatelessWidget {
  const _StorageCleanRow({
    required this.title,
    required this.sizeText,
    required this.disabled,
    required this.onClear,
  });

  final String title;
  final String sizeText;
  final bool disabled;
  final Future<void> Function() onClear;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraTokens.of(context);
    return Padding(
      padding: EdgeInsets.symmetric(vertical: tokens.space.sm),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: tokens.typo.body.copyWith(
                    fontWeight: FontWeight.w600,
                    color: tokens.colors.textPrimary,
                  ),
                ),
                SizedBox(height: tokens.space.xxs),
                Text(
                  sizeText,
                  style: tokens.typo.caption.copyWith(
                    color: tokens.colors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          _HoldToClearButton(
            label: title,
            disabled: disabled,
            onTriggered: onClear,
          ),
        ],
      ),
    );
  }
}

/// 长按蓄力清理按钮：按住时红色圆环顺时针蓄满并触发清理，松手回弹取消。
class _HoldToClearButton extends StatefulWidget {
  const _HoldToClearButton({
    required this.label,
    required this.disabled,
    required this.onTriggered,
  });

  final String label;
  final bool disabled;
  final Future<void> Function() onTriggered;

  @override
  State<_HoldToClearButton> createState() => _HoldToClearButtonState();
}

class _HoldToClearButtonState extends State<_HoldToClearButton>
    with SingleTickerProviderStateMixin {
  static const _holdDuration = Duration(milliseconds: 850);
  static const _reverseDuration = Duration(milliseconds: 220);

  late final AnimationController _controller;
  bool _holding = false;
  bool _running = false;
  bool _done = false;
  Timer? _doneTimer;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: _holdDuration,
      reverseDuration: _reverseDuration,
    )..addStatusListener(_onStatus);
  }

  @override
  void dispose() {
    _doneTimer?.cancel();
    _controller
      ..removeStatusListener(_onStatus)
      ..dispose();
    super.dispose();
  }

  Future<void> _onStatus(AnimationStatus status) async {
    if (status != AnimationStatus.completed || _running) return;
    _holding = false;
    setState(() => _running = true);
    HapticFeedback.mediumImpact();
    try {
      await widget.onTriggered();
      if (!mounted) return;
      setState(() {
        _running = false;
        _done = true;
      });
      _controller.value = 0;
      _doneTimer?.cancel();
      _doneTimer = Timer(const Duration(milliseconds: 950), () {
        if (mounted) setState(() => _done = false);
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _running = false);
      _controller.value = 0;
    }
  }

  void _startHold() {
    if (widget.disabled || _running || _done) return;
    _holding = true;
    HapticFeedback.selectionClick();
    _controller.forward();
  }

  void _cancelHold({bool showHint = false}) {
    if (!_holding) return;
    final progress = _controller.value;
    _holding = false;
    _controller.reverse();
    if (showHint && progress < 0.35 && mounted) {
      final messenger = ScaffoldMessenger.maybeOf(context);
      messenger
        ?..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text('长按删除图标以清理${widget.label}'),
            duration: const Duration(milliseconds: 1400),
            behavior: SnackBarBehavior.floating,
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = NoraTokens.of(context);
    final interactive = !widget.disabled && !_running && !_done;

    return Semantics(
      button: true,
      enabled: interactive,
      label: '长按清理${widget.label}',
      child: Tooltip(
        message: '长按清理',
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: interactive ? (_) => _startHold() : null,
          onTapUp: interactive ? (_) => _cancelHold(showHint: true) : null,
          onTapCancel: interactive ? () => _cancelHold() : null,
          child: SizedBox.square(
            dimension: 44,
            child: Center(
              child: AnimatedBuilder(
                animation: _controller,
                builder: (context, _) {
                  final p = _controller.value;
                  final scale = 1.0 - (p > 0 ? 0.06 : 0.0);
                  final bg = _done
                      ? tokens.colors.success.withValues(alpha: 0.14)
                      : Color.lerp(
                          tokens.colors.surfaceSunken,
                          tokens.colors.danger.withValues(alpha: 0.14),
                          p,
                        )!;
                  final iconColor = _done
                      ? tokens.colors.success
                      : widget.disabled
                      ? tokens.colors.textTertiary.withValues(alpha: 0.5)
                      : Color.lerp(
                          tokens.colors.textSecondary,
                          tokens.colors.danger,
                          p,
                        )!;

                  return Transform.scale(
                    scale: scale,
                    child: SizedBox.square(
                      dimension: 36,
                      child: CustomPaint(
                        painter: _RingProgressPainter(
                          progress: p,
                          color: tokens.colors.danger,
                          strokeWidth: 2.4,
                        ),
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: bg,
                            shape: BoxShape.circle,
                          ),
                          child: Center(
                            child: _running
                                ? SizedBox.square(
                                    dimension: 15,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: tokens.colors.danger,
                                    ),
                                  )
                                : AnimatedSwitcher(
                                    duration: const Duration(milliseconds: 180),
                                    child: Icon(
                                      _done
                                          ? Icons.check_rounded
                                          : Icons.delete_outline_rounded,
                                      key: ValueKey(_done),
                                      size: 18,
                                      color: iconColor,
                                    ),
                                  ),
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RingProgressPainter extends CustomPainter {
  const _RingProgressPainter({
    required this.progress,
    required this.color,
    required this.strokeWidth,
  });

  final double progress;
  final Color color;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0) return;
    final rect = Offset.zero & size;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(
      rect.deflate(strokeWidth / 2),
      -math.pi / 2,
      math.pi * 2 * progress,
      false,
      paint,
    );
  }

  @override
  bool shouldRepaint(_RingProgressPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.color != color;
}

/// 3 列等宽缓存上限网格，避免末项孤儿换行。
class _LimitGrid extends StatelessWidget {
  const _LimitGrid({
    required this.options,
    required this.selected,
    required this.onChanged,
  });

  final List<String> options;
  final String selected;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraTokens.of(context);
    final rows = <Widget>[];
    for (var i = 0; i < options.length; i += 3) {
      if (i > 0) rows.add(SizedBox(height: tokens.space.sm));
      rows.add(
        Row(
          children: [
            for (var j = 0; j < 3; j++) ...[
              if (j > 0) SizedBox(width: tokens.space.sm),
              Expanded(
                child: i + j < options.length
                    ? NoraGlassPillButton(
                        label: options[i + j],
                        selected: options[i + j] == selected,
                        fullWidth: true,
                        lite: true,
                        enableBlur: false,
                        height: 38,
                        padding: EdgeInsets.zero,
                        textStyle: tokens.typo.caption.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                        onTap: () => onChanged(options[i + j]),
                      )
                    : const SizedBox.shrink(),
              ),
            ],
          ],
        ),
      );
    }
    return Column(mainAxisSize: MainAxisSize.min, children: rows);
  }
}

/// 驾驶模式页 —— 大按钮、极简布局的行车中播放界面,
/// 只保留封面、曲目信息和上一首/播放暂停/下一首三个操作。
class DriveModePage extends ConsumerWidget {
  /// 创建驾驶模式页。
  const DriveModePage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = NoraTokens.of(context);
    final isDark = tokens.brightness == Brightness.dark;
    final state = ref.watch(playerProvider);
    final track = state.currentTrack;
    final playing = state.isPlaying;
    final artwork = playerArtwork(
      ref,
      original: state.catalogTrack,
      resource: state.resourceTrack,
    );

    return Scaffold(
      body: NoraPageBackdrop(
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, viewport) {
              final compactHeight = viewport.maxHeight < 520;
              return Padding(
                padding: EdgeInsets.all(compactHeight ? 14 : 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // 顶部栏
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        NoraGlassIconButton(
                          tooltip: '关闭',
                          icon: Icons.close_rounded,
                          size: 42,
                          iconSize: 22,
                          onTap: () => routeBack(context, '/player'),
                        ),
                        PlayerGlassPanel(
                          isPill: true,
                          floatingShadow: true,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 8,
                          ),
                          tint: tokens.colors.accent.withValues(
                            alpha: isDark ? 0.24 : 0.16,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.time_to_leave,
                                size: 18,
                                color: tokens.colors.accent,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                '驾驶模式',
                                style: tokens.typo.body.copyWith(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: tokens.colors.accent,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 42),
                      ],
                    ),

                    SizedBox(height: compactHeight ? 10 : 16),

                    // 封面和曲目信息
                    Expanded(
                      child: track == null
                          ? const Center(child: Text('暂无播放'))
                          : LayoutBuilder(
                              builder: (context, constraints) {
                                final isWideCompact =
                                    constraints.maxHeight < 210 &&
                                    constraints.maxWidth > 420;
                                final coverSize = isWideCompact
                                    ? (constraints.maxHeight * 0.80).clamp(
                                        72.0,
                                        140.0,
                                      )
                                    : (constraints.maxHeight * 0.50).clamp(
                                        96.0,
                                        220.0,
                                      );
                                final coverBox = Container(
                                  width: coverSize,
                                  height: coverSize,
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                      colors: track.coverGradient,
                                    ),
                                    borderRadius: tokens.shape.rLg,
                                    border: Border.all(
                                      color: Colors.white.withValues(
                                        alpha: isDark ? 0.18 : 0.55,
                                      ),
                                      width: 1,
                                    ),
                                    boxShadow: [
                                      BoxShadow(
                                        color: track.coverGradient[0]
                                            .withValues(alpha: 0.36),
                                        blurRadius: 36,
                                        offset: const Offset(0, 16),
                                      ),
                                    ],
                                  ),
                                  child: ClipRRect(
                                    borderRadius: tokens.shape.rLg,
                                    child: CoverImage(
                                      semanticLabel: '${track.title} 封面',
                                      size: coverSize,
                                      image: artwork.image,
                                      fallbackImage: artwork.fallback,
                                      borderRadius: tokens.shape.rLg,
                                      gradientColors: track.coverGradient,
                                      title: track.title,
                                    ),
                                  ),
                                );
                                if (isWideCompact) {
                                  return Center(
                                    child: Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        coverBox,
                                        const SizedBox(width: 24),
                                        Flexible(
                                          child: Column(
                                            mainAxisSize: MainAxisSize.min,
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                track.title,
                                                maxLines: 2,
                                                overflow: TextOverflow.ellipsis,
                                                style: tokens.typo.title
                                                    .copyWith(
                                                      fontWeight:
                                                          FontWeight.w800,
                                                      color: tokens
                                                          .colors
                                                          .textPrimary,
                                                    ),
                                              ),
                                              const SizedBox(height: 6),
                                              Text(
                                                track.artist,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: tokens.typo.body
                                                    .copyWith(
                                                      color: tokens
                                                          .colors
                                                          .textSecondary,
                                                    ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  );
                                }
                                final gap = math.min(
                                  28.0,
                                  constraints.maxHeight * 0.08,
                                );
                                return Center(
                                  child: SingleChildScrollView(
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        coverBox,
                                        SizedBox(height: gap),
                                        Text(
                                          track.title,
                                          textAlign: TextAlign.center,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: tokens.typo.display.copyWith(
                                            fontWeight: FontWeight.w900,
                                            color: tokens.colors.textPrimary,
                                          ),
                                        ),
                                        const SizedBox(height: 8),
                                        Text(
                                          track.artist,
                                          textAlign: TextAlign.center,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: tokens.typo.heading.copyWith(
                                            fontWeight: FontWeight.w500,
                                            color: tokens.colors.textSecondary,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                    ),

                    SizedBox(height: compactHeight ? 12 : 20),

                    // 大按钮控制区
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        // 上一首
                        _DrivingButton(
                          icon: Icons.skip_previous_rounded,
                          onPressed: () =>
                              ref.read(playerProvider.notifier).prev(),
                          size: compactHeight ? 58 : 72,
                        ),
                        const SizedBox(width: 24),
                        // 播放/暂停
                        _DrivingButton(
                          icon: playing
                              ? Icons.pause_rounded
                              : Icons.play_arrow_rounded,
                          onPressed: () =>
                              ref.read(playerProvider.notifier).togglePlay(),
                          size: compactHeight ? 74 : 96,
                          gradient: true,
                        ),
                        const SizedBox(width: 24),
                        // 下一首
                        _DrivingButton(
                          icon: Icons.skip_next_rounded,
                          onPressed: () =>
                              ref.read(playerProvider.notifier).next(),
                          size: compactHeight ? 58 : 72,
                        ),
                      ],
                    ),

                    SizedBox(height: compactHeight ? 12 : 32),

                    // 提示信息
                    PlayerGlassPanel(
                      floatingShadow: true,
                      borderRadius: BorderRadius.circular(tokens.shape.lg),
                      padding: EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: compactHeight ? 10 : 14,
                      ),
                      tint: tokens.colors.warning.withValues(
                        alpha: isDark ? 0.20 : 0.14,
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.warning_amber_rounded,
                            size: 20,
                            color: tokens.colors.warning,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              '专注驾驶，注意安全',
                              style: tokens.typo.body.copyWith(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: tokens.colors.warning,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

/// 驾驶模式专用圆形大按钮;gradient 为 true 时是主色的播放/暂停主按钮。
/// 刻意不复用普通按钮组件,以保证足够大的可点区域。
class _DrivingButton extends StatelessWidget {
  const _DrivingButton({
    required this.icon,
    required this.onPressed,
    required this.size,
    this.gradient = false,
  });

  final IconData icon;
  final VoidCallback onPressed;
  final double size;
  final bool gradient;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraTokens.of(context);
    final isDark = tokens.brightness == Brightness.dark;
    return GestureDetector(
      onTap: onPressed,
      child: NoraLiquidGlassSurface(
        isPill: true,
        width: size,
        height: size,
        intensity: GlassIntensity.medium,
        lite: false,
        enableBlur: true,
        floatingShadow: true,
        refractionBoost: gradient ? 0.03 : 0.02,
        tint: gradient
            ? tokens.colors.accent.withValues(alpha: 0.88)
            : (isDark ? const Color(0x6B161A26) : const Color(0x66FFFFFF)),
        interactiveTouch: true,
        child: Center(
          child: Icon(
            icon,
            size: size * 0.45,
            color: gradient ? Colors.white : tokens.colors.textPrimary,
          ),
        ),
      ),
    );
  }
}

/// 歌曲信息页 —— 按 trackKey 拉取元数据,分节展示基本信息、
/// 音频参数、文件与标识,并提供直接播放入口。
class SongInfoPage extends ConsumerWidget {
  /// 创建歌曲信息页;[trackKey] 为元数据 provider 的查询键。
  const SongInfoPage({super.key, required this.trackKey});
  final String trackKey;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = NoraTokens.of(context);
    final metadata = ref.watch(songMetadataProvider(trackKey));
    return Scaffold(
      body: NoraPageBackdrop(
        child: NoraFixedHeaderLayout(
          header: const SubPageTop(
            title: '歌曲信息',
            backFallback: '/player',
            circular: true,
          ),
          body: ListView(
            padding: tokens.space.pageInsets.copyWith(
              top: tokens.space.sm,
              bottom: MediaQuery.paddingOf(context).bottom + tokens.space.huge,
            ),
            children: [
              NoraSkeletonTransition(
                loading: metadata.isLoading && !metadata.hasValue,
                skeleton: NoraSkeletonGroup(
                  label: '加载歌曲信息',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: tokens.space.xl,
                    children: [
                      CardListSkeleton(
                        rowCount: 1,
                        leadingSize: _SongMetadataBody.coverSize,
                      ),
                      SettingsListSkeleton(rowCount: 5, widthFactors: [0.7]),
                    ],
                  ),
                ),
                child: metadata.when(
                  skipLoadingOnReload: true,
                  loading: () => const SizedBox.shrink(),
                  error: (error, _) => _MetadataError(
                    missing: error is SongMetadataMissing,
                    onRetry: () =>
                        ref.invalidate(songMetadataProvider(trackKey)),
                  ),
                  data: (data) => _SongMetadataBody(
                    metadata: data,
                    onPlay: () => ref
                        .read(playerProvider.notifier)
                        .playQueuedTrack(data.track.id),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 歌曲信息的错误占位:区分"曲目不存在"与"元数据读取失败",
/// 后者提供重试按钮以便重新拉取。
class _MetadataError extends StatelessWidget {
  const _MetadataError({required this.missing, required this.onRetry});
  final bool missing;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    if (missing) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.music_off, size: 64, color: tokens.colors.textSecondary),
            const SizedBox(height: 16),
            Text(
              '未找到该歌曲',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: tokens.colors.textPrimary,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              '可能已不在当前队列中',
              style: TextStyle(
                fontSize: 14,
                color: tokens.colors.textSecondary,
              ),
            ),
          ],
        ),
      );
    }
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.error_outline,
            size: 64,
            color: tokens.colors.textSecondary,
          ),
          const SizedBox(height: 16),
          Text(
            '元数据读取失败',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w600,
              color: tokens.colors.textPrimary,
            ),
          ),
          const SizedBox(height: 12),
          NoraPrimaryButton(label: '重试', onPressed: onRetry),
        ],
      ),
    );
  }
}

/// 歌曲信息页正文:优先用目录数据的时长,缺失时回退到音频文件头解析值;
/// 音频参数各行按数据可得性动态显隐,不显示"未知"占满版面。
class _SongMetadataBody extends ConsumerWidget {
  const _SongMetadataBody({required this.metadata, required this.onPlay});
  static const coverSize = 72.0;
  final SongMetadata metadata;
  final VoidCallback onPlay;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final track = metadata.track;
    final catalog = metadata.catalog;
    final file = metadata.file;
    final header = file?.header;
    final duration =
        catalog?.duration ??
        (track.duration != Duration.zero
            ? track.duration
            : _headerDuration(header));
    final audioRows = <Widget>[
      if (file?.container != null)
        _InfoRow(
          icon: Icons.audiotrack_outlined,
          label: '格式',
          value: file!.container!,
        ),
      if (header?.encoding != null)
        _InfoRow(icon: Icons.tune, label: '编码', value: header!.encoding!),
      if (header?.bitrateKbps != null)
        _InfoRow(
          icon: Icons.speed,
          label: '比特率',
          value: '${header!.bitrateKbps} kbps',
        ),
      if (header?.sampleRateHz != null)
        _InfoRow(
          icon: Icons.waves_outlined,
          label: '采样率',
          value: _sampleRateText(header!.sampleRateHz),
        ),
      if (header?.bitsPerSample != null)
        _InfoRow(
          icon: Icons.straighten,
          label: '位深',
          value: '${header!.bitsPerSample} bit',
        ),
      if (header?.channels != null)
        _InfoRow(
          icon: Icons.surround_sound,
          label: '声道',
          value: header!.channels!,
        ),
      if (_qualityText(catalog, header) != null)
        _InfoRow(
          icon: Icons.workspace_premium_outlined,
          label: '音质',
          value: _qualityText(catalog, header)!,
        ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        PlayerGlassPanel(
          padding: const EdgeInsets.all(14),
          borderRadius: BorderRadius.circular(22),
          child: Row(
            children: [
              CoverImage(
                semanticLabel: '${track.title} 封面',
                size: coverSize,
                title: track.title,
                gradientColors: track.coverGradient,
                image: catalogTrackCover(ref, catalog),
                shimmerWhileLoading: true,
                borderRadius: BorderRadius.circular(14),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      track.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: tokens.colors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      track.artist,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        color: tokens.colors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        _MetadataSection(
          title: '基本信息',
          rows: [
            _InfoRow(
              icon: Icons.music_note_outlined,
              label: '歌曲',
              value: track.title,
            ),
            _InfoRow(
              icon: Icons.person_outline,
              label: '艺术家',
              value: track.artist,
            ),
            _InfoRow(
              icon: Icons.album_outlined,
              label: '专辑',
              value: catalog?.album?.title ?? track.album ?? '未知',
            ),
            _InfoRow(
              icon: Icons.source_outlined,
              label: '来源',
              value: SourceChip.nameOf(track.source),
            ),
            _InfoRow(
              icon: Icons.access_time,
              label: '时长',
              value: duration == null || duration == Duration.zero
                  ? '未知'
                  : _durationText(duration),
            ),
          ],
        ),
        if (audioRows.isNotEmpty) ...[
          const SizedBox(height: 14),
          _MetadataSection(title: '音频参数', rows: audioRows),
        ],
        const SizedBox(height: 14),
        _MetadataSection(
          title: '文件',
          rows: [
            _InfoRow(
              icon: Icons.sd_storage_outlined,
              label: '存储',
              value: file == null
                  ? '在线播放，无本地文件'
                  : file.origin == SongFileOrigin.download
                  ? '用户下载'
                  : '播放缓存',
            ),
            if (file?.sizeBytes != null)
              _InfoRow(
                icon: Icons.data_usage_outlined,
                label: '大小',
                value: _sizeText(file!.sizeBytes),
              ),
            if (file != null)
              _InfoRow(
                icon: Icons.folder_outlined,
                label: '路径',
                value: file.path,
                selectable: true,
              ),
          ],
        ),
        if (catalog != null) ...[
          const SizedBox(height: 14),
          _MetadataSection(
            title: '标识',
            rows: [
              _InfoRow(
                icon: Icons.fingerprint,
                label: '歌曲 ID',
                value: catalog.key.remoteSongId,
                selectable: true,
              ),
            ],
          ),
        ],
        const SizedBox(height: 20),
        NoraPrimaryButton(
          label: '播放',
          icon: Icons.play_arrow,
          fullWidth: true,
          onPressed: onPlay,
        ),
      ],
    );
  }
}

/// 元数据分节卡片:带标题的信息行容器,行间距由本组件统一控制。
class _MetadataSection extends StatelessWidget {
  const _MetadataSection({required this.title, required this.rows});
  final String title;
  final List<Widget> rows;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: tokens.colors.textSecondary,
          ),
        ),
        const SizedBox(height: 8),
        PlayerGlassPanel(
          padding: const EdgeInsets.all(16),
          borderRadius: BorderRadius.circular(22),
          child: Column(
            children: [
              for (var i = 0; i < rows.length; i++) ...[
                if (i > 0)
                  Divider(
                    height: 20,
                    thickness: 0.6,
                    color: tokens.colors.hairline,
                  ),
                rows[i],
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// 各音质档位的展示文案,与码率约定(128k/320k/FLAC/24bit)对应。
const _qualityLabels = {
  AudioQuality.standard: '标准 128k',
  AudioQuality.high: '高品 320k',
  AudioQuality.lossless: '无损 FLAC',
  AudioQuality.hires: 'Hi-Res 24bit',
};

/// 音质文案:目录数据带档位提示时逐档列出,否则仅在文件头标记无损时显示"无损";
/// 两者都没有则返回 null 由调用方隐藏该行。
String? _qualityText(Track? catalog, LocalAudioHeader? header) {
  if (catalog != null && catalog.qualityHints.isNotEmpty) {
    return catalog.qualityHints
        .map((quality) => _qualityLabels[quality]!)
        .join(' / ');
  }
  if (header?.lossless == true) return '无损';
  return null;
}

/// 时长格式化为 m:ss,分钟不补零、秒补零。
String _durationText(Duration duration) {
  final total = duration.inSeconds;
  final m = total ~/ 60;
  final s = total % 60;
  return '$m:${s.toString().padLeft(2, '0')}';
}

/// 从音频文件头解析时长(秒),缺失或非法时返回 null 交给上层回退。
Duration? _headerDuration(LocalAudioHeader? header) {
  final seconds = int.tryParse(header?.trackLengthSeconds ?? '');
  if (seconds == null || seconds <= 0) return null;
  return Duration(seconds: seconds);
}

/// 采样率文本:Hz 换算 kHz,整数值不带小数,非法值显示"未知"。
String _sampleRateText(String? hz) {
  final value = int.tryParse(hz ?? '');
  if (value == null || value <= 0) return '未知';
  final khz = value / 1000;
  final text = khz % 1 == 0 ? khz.toInt().toString() : khz.toStringAsFixed(1);
  return '$text kHz';
}

/// 文件大小的可读文本,按 B / KB / MB 逐级换算。
String _sizeText(int? bytes) {
  if (bytes == null) return '未知';
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
  return '${(bytes / 1024 / 1024).toStringAsFixed(1)} MB';
}

/// 单行信息条目:图标 + 标签 + 值;路径、ID 等长文本用 selectable
/// 切换为可选中复制,普通值则截断显示。
class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.icon,
    required this.label,
    required this.value,
    this.selectable = false,
  });

  final IconData icon;
  final String label;
  final String value;
  final bool selectable;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: tokens.colors.accent.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(tokens.shape.sm),
            border: Border.all(
              color: tokens.colors.accent.withValues(alpha: 0.22),
              width: 0.6,
            ),
          ),
          child: Icon(icon, size: 20, color: tokens.colors.accent),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  color: tokens.colors.textSecondary,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 2),
              selectable
                  ? SelectableText(
                      value,
                      style: TextStyle(
                        fontSize: 14,
                        color: tokens.colors.textPrimary,
                        fontWeight: FontWeight.w500,
                      ),
                    )
                  : Text(
                      value,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        color: tokens.colors.textPrimary,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
            ],
          ),
        ),
      ],
    );
  }
}
