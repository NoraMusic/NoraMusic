import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:noramusic/features/player/application/audio_cache_providers.dart';
import 'package:noramusic/designsystem/cover_image.dart';
import 'package:noramusic/features/catalog/presentation/catalog_artwork.dart';
import 'package:noramusic/features/player/presentation/player_artwork.dart';
import 'package:noramusic/features/player/presentation/player_companion_backdrop.dart';
import 'package:noramusic/designsystem/source_chip.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/designsystem/glass/nora_liquid_glass.dart';
import 'package:noramusic/designsystem/nora_buttons.dart';
import 'package:noramusic/designsystem/nora_components.dart';
import 'package:noramusic/designsystem/nora_fixed_header_layout.dart';
import 'package:noramusic/designsystem/nora_sheet.dart';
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
import 'package:noramusic/core/services/cache_limits.dart';

/// 存储与缓存页 —— 展示目录/封面与音频缓存占用,提供缓存策略开关、
/// 分类清理入口和缓存上限调整。清理均先弹确认框,避免误删。
class StoragePage extends ConsumerWidget {
  /// 创建存储与缓存页。
  const StoragePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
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
    return SubPageScaffold(
      title: '存储与缓存',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          NoraSkeletonTransition(
            loading: usage.isLoading && !usage.hasValue,
            skeleton: const SettingsListSkeleton(
              rowCount: 1,
              showLeading: false,
              trailing: false,
              widthFactors: [0.86, 0.54],
              label: '加载缓存占用信息',
            ),
            child: usage.when(
              skipLoadingOnReload: true,
              data: (value) => NoticeBar(
                text:
                    '目录与封面 ${(value.usedBytes / (1024 * 1024)).toStringAsFixed(1)} MB'
                    '，音频 ${((audioUsage.asData?.value ?? 0) / (1024 * 1024)).toStringAsFixed(1)} MB'
                    ' / 总上限 ${(value.maxBytes / (1024 * 1024)).round()} MB。',
              ),
              loading: () => const SizedBox.shrink(),
              error: (_, _) => TextButton.icon(
                icon: const Icon(Icons.refresh),
                label: const Text('读取缓存占用失败，重试'),
                onPressed: () => ref.invalidate(cacheUsageProvider),
              ),
            ),
          ),
          if (s.cacheSettingsError != null)
            NoticeBar(text: s.cacheSettingsError!),
          if (audioCache.lastError != null)
            NoticeBar(text: audioCache.lastError!),
          if (maintenance.isLoading) const LinearProgressIndicator(),
          if (maintenance.hasError)
            TextButton.icon(
              icon: const Icon(Icons.refresh),
              label: const Text('缓存操作失败，重试'),
              onPressed: cache.retry,
            ),
          const SizedBox(height: 18),
          const SectionTitle('缓存策略'),
          PanelCard(
            child: Column(
              children: [
                IgnorePointer(
                  ignoring: s.savingCacheSettings,
                  child: ToggleRow(
                    title: '自动缓存音乐',
                    description: '播放时自动读取/写入缓存，加速后续播放',
                    value: s.autoCache,
                    onChanged: (v) =>
                        ref.read(settingsProvider.notifier).setAutoCache(v),
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('音频文件缓存'),
                  subtitle: const Text('完整歌曲可离线播放，当前播放文件在停止后清理'),
                  trailing: IconButton(
                    tooltip: '清除音频缓存',
                    icon: const Icon(Icons.delete_outline),
                    onPressed: maintenance.isLoading
                        ? null
                        : () async {
                            final confirmed = await showNoraConfirmDialog(
                              context,
                              title: '清理音频缓存？',
                              message: '将删除已缓存的音频文件，正在播放的文件会在停止后清理。下载文件不会受影响。',
                              okText: '清理',
                              danger: true,
                            );
                            if (context.mounted && confirmed == true) {
                              await cache.clearAudio();
                            }
                          },
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('目录与封面缓存'),
                  subtitle: const Text('长期保留，空间不足时清理低频内容'),
                  trailing: IconButton(
                    tooltip: '清除目录与封面缓存',
                    icon: const Icon(Icons.delete_outline),
                    onPressed: maintenance.isLoading
                        ? null
                        : () async {
                            final confirmed = await showDialog<bool>(
                              context: context,
                              builder: (context) => NoraGlassDialog(
                                title: const Text('清除目录与封面缓存？'),
                                content: const Text('不会删除下载文件、歌单或音源。'),
                                actions: [
                                  TextButton(
                                    onPressed: () =>
                                        Navigator.pop(context, false),
                                    child: const Text('取消'),
                                  ),
                                  FilledButton(
                                    onPressed: () =>
                                        Navigator.pop(context, true),
                                    child: const Text('清除'),
                                  ),
                                ],
                              ),
                            );
                            if (context.mounted && confirmed == true) {
                              await cache.clear();
                            }
                          },
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          const SectionTitle('缓存上限'),
          PanelCard(
            child: IgnorePointer(
              ignoring: maintenance.isLoading || selected == null,
              child: ChipSelector(
                options: const [
                  ('512MB', '512MB'),
                  ('1GB', '1GB'),
                  ('2GB', '2GB'),
                  ('4GB', '4GB'),
                  ('8GB', '8GB'),
                  ('10GB', '10GB'),
                  ('16GB', '16GB'),
                  ('20GB', '20GB'),
                  ('30GB', '30GB'),
                ],
                selected: selected ?? '',
                onChanged: cache.setLimit,
              ),
            ),
          ),
          const SizedBox(height: 12),
          const NoticeBar(
            kind: NoticeBarKind.info,
            text:
                '缓存达到上限的 ${CacheWatermarks.high}% 时，通常回收到 '
                '${CacheWatermarks.low}%。用户下载独立保留。',
          ),
        ],
      ),
    );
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
      backgroundColor: Colors.transparent,
      body: PlayerCompanionBackdrop(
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
    final value = metadata.value;
    final coverImage = value == null
        ? null
        : catalogTrackCover(ref, value.catalog);
    return Scaffold(
      body: PlayerCompanionBackdrop(
        overrideImage: coverImage,
        overrideGradientColors: value?.track.coverGradient,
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
