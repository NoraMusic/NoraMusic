import 'package:flutter/material.dart';
import 'package:noramusic/features/player/application/audio_cache_providers.dart';
import 'package:noramusic/designsystem/cover_image.dart';
import 'package:noramusic/features/catalog/presentation/catalog_artwork.dart';
import 'package:noramusic/features/player/presentation/player_artwork.dart';
import 'package:noramusic/designsystem/source_chip.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/designsystem/nora_buttons.dart';
import 'package:noramusic/designsystem/nora_components.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/features/library/application/local_music.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';
import 'package:noramusic/features/player/presentation/song_metadata.dart';
import 'package:noramusic/features/settings/presentation/settings_kit.dart';
import 'package:noramusic/features/settings/presentation/settings_state.dart';
import 'package:noramusic/features/account/presentation/account_state.dart';
import 'package:noramusic/features/settings/application/cache_storage.dart';

class StoragePage extends ConsumerWidget {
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
          usage.when(
            data: (value) => NoticeBar(
              text:
                  '目录与封面 ${(value.usedBytes / (1024 * 1024)).toStringAsFixed(1)} MB'
                  '，音频 ${((audioUsage.asData?.value ?? 0) / (1024 * 1024)).toStringAsFixed(1)} MB'
                  ' / 总上限 ${(value.maxBytes / (1024 * 1024)).round()} MB。',
            ),
            loading: () => const LinearProgressIndicator(),
            error: (_, _) => TextButton.icon(
              icon: const Icon(Icons.refresh),
              label: const Text('读取缓存占用失败，重试'),
              onPressed: () => ref.invalidate(cacheUsageProvider),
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
                              message:
                                  '将删除已缓存的音频文件，正在播放的文件会在停止后清理。下载文件不会受影响。',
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
                              builder: (context) => AlertDialog(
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
            text: '缓存占用达上限的 90% 时清理至 50%。用户下载独立保留。',
          ),
        ],
      ),
    );
  }
}

class ShareCreatePage extends ConsumerWidget {
  const ShareCreatePage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) => SubPageScaffold(
    title: '创建分享',
    backFallback: '/discover',
    trailing: const NoraBadge('开发中', kind: NoraBadgeKind.dev),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionTitle('分享内容'),
        PanelCard(
          child: Row(
            children: [
              Expanded(
                child: _ShareChoice(
                  title: '单曲',
                  subtitle: '从播放记录选择',
                  icon: Icons.music_note,
                ),
              ),
              SizedBox(width: 10),
              Expanded(
                child: _ShareChoice(
                  title: '歌单',
                  subtitle: '从我的歌单选择',
                  icon: Icons.queue_music,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        const SectionTitle('有效期'),
        PanelCard(
          child: ChipSelector(
            options: const [(1, '1 天'), (3, '3 天'), (7, '7 天')],
            selected: 3,
            onChanged: (_) {},
          ),
        ),
        const SizedBox(height: 18),
        const SectionTitle('分享链接'),
        const PanelCard(child: Text('提交后生成分享链接')),
        const SizedBox(height: 12),
        NoraPrimaryButton(
          label: '创建分享',
          fullWidth: true,
          onPressed: () {
            if (!ref.read(cloudAvailableProvider)) {
              showNoraConfirmDialog(
                context,
                title: '需要云服务器',
                message: '分享通过你配置的自建云服务器创建。请先连接云服务器。',
              ).then((ok) {
                if (ok == true && context.mounted) {
                  context.push('/account/server');
                }
              });
            }
          },
        ),
        const SizedBox(height: 8),
        NoraSecondaryButton(
          label: '生成分享海报',
          fullWidth: true,
          onPressed: () => context.push('/share/demo-poster'),
        ),
        const SizedBox(height: 18),
        const SectionTitle('进行中的分享'),
        const PanelCard(child: Text('暂无进行中的分享')),
      ],
    ),
  );
}

class _ShareChoice extends StatelessWidget {
  const _ShareChoice({
    required this.title,
    required this.subtitle,
    required this.icon,
  });
  final String title, subtitle;
  final IconData icon;
  @override
  Widget build(BuildContext context) => PanelCard(
    child: Column(
      children: [
        Icon(icon, size: 28),
        const SizedBox(height: 6),
        Text(title),
        Text(
          subtitle,
          style: TextStyle(
            color: Theme.of(context).extension<NoraThemeTokens>()!.colors.textSecondary,
            fontSize: 12,
          ),
        ),
      ],
    ),
  );
}

class SharePosterPage extends StatefulWidget {
  const SharePosterPage({super.key, required this.shareId});
  final String shareId;
  @override
  State<SharePosterPage> createState() => _SharePosterPageState();
}

class _SharePosterPageState extends State<SharePosterPage> {
  int selected = 0;
  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final colors = [
      [tokens.colors.accent, tokens.colors.accent],
      [tokens.colors.success, tokens.colors.accent],
      [tokens.colors.warning, tokens.colors.danger],
    ][selected];
    return SubPageScaffold(
      title: '分享海报',
      backFallback: '/discover',
      child: Column(
        children: [
          Container(
            width: 230,
            height: 300,
            decoration: BoxDecoration(
              color: tokens.colors.surface,
              borderRadius: tokens.shape.rLg,
              boxShadow: tokens.elevation.raised,
            ),
            child: Column(
              children: [
                Container(
                  height: 150,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(colors: colors),
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(22),
                    ),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    widget.shareId.characters.first.toUpperCase(),
                    style: const TextStyle(
                      fontSize: 52,
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                const Text(
                  '分享海报',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
                Text(
                  widget.shareId,
                  style: TextStyle(color: tokens.colors.textSecondary, fontSize: 11),
                ),
                const Spacer(),
                const Text('NoraMusic · 扫码一起听'),
                const SizedBox(height: 14),
              ],
            ),
          ),
          const SizedBox(height: 20),
          const SectionTitle('海报模板'),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var i = 0; i < 3; i++)
                Padding(
                  padding: const EdgeInsets.all(5),
                  child: GestureDetector(
                    onTap: () => setState(() => selected = i),
                    child: Container(
                      width: 64,
                      height: 88,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            [tokens.colors.accent, tokens.colors.accent],
                            [tokens.colors.success, tokens.colors.accent],
                            [tokens.colors.warning, tokens.colors.danger],
                          ][i],
                        ),
                        borderRadius: BorderRadius.circular(tokens.shape.sm),
                        border: Border.all(
                          color: selected == i
                              ? tokens.colors.accent
                              : Colors.transparent,
                          width: 2,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 16),
          NoraPrimaryButton(
            label: '保存图片到相册',
            fullWidth: true,
            onPressed: () => ScaffoldMessenger.of(context)
                .showSnackBar(const SnackBar(content: Text('海报导出 P2 接入'))),
          ),
          const SizedBox(height: 12),
          PanelCard(
            child: Column(
              children: [
                Icon(Icons.qr_code_2, size: 70, color: tokens.colors.textSecondary),
                const Text('海报二维码'),
                const NoraBadge('二维码生成暂不可用', kind: NoraBadgeKind.blocked),
                const Text('等待本地二维码生成组件接入'),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class DriveModePage extends ConsumerWidget {
  const DriveModePage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final state = ref.watch(playerProvider);
    final track = state.currentTrack;
    final playing = state.isPlaying;
    final artwork = playerArtwork(
      ref,
      original: state.catalogTrack,
      resource: state.resourceTrack,
    );

    return Scaffold(
      backgroundColor: tokens.colors.surface,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 顶部栏
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  IconButton(
                    onPressed: () => context.pop(),
                    icon: Icon(Icons.close, color: tokens.colors.textPrimary, size: 28),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    decoration: BoxDecoration(
                      color: tokens.colors.accent.withValues(alpha: 0.15),
                      borderRadius: tokens.shape.rPill,
                      border: Border.all(color: tokens.colors.accent.withValues(alpha: 0.3)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.time_to_leave, size: 18, color: tokens.colors.accent),
                        const SizedBox(width: 6),
                        Text(
                          '驾驶模式',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: tokens.colors.accent,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 48),
                ],
              ),

              const Spacer(),

              // 封面和曲目信息
              if (track != null) ...[
                Center(
                  child: Container(
                    width: 220,
                    height: 220,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: track.coverGradient,
                      ),
                      borderRadius: tokens.shape.rLg,
                      boxShadow: [
                        BoxShadow(
                          color: track.coverGradient[0].withValues(alpha: 0.4),
                          blurRadius: 40,
                          offset: const Offset(0, 20),
                        ),
                      ],
                    ),
                    child: CoverImage(
                      semanticLabel: '${track.title} 封面',
                      size: 220,
                      image: artwork.image,
                      fallbackImage: artwork.fallback,
                      borderRadius: tokens.shape.rLg,
                      gradientColors: track.coverGradient,
                      title: track.title,
                    ),
                  ),
                ),
                const SizedBox(height: 32),
                Text(
                  track.title,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.w900,
                    color: tokens.colors.textPrimary,
                    height: 1.2,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  track.artist,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 18,
                    color: tokens.colors.textSecondary,
                  ),
                ),
              ] else
                const Expanded(
                  child: Center(
                    child: Text('暂无播放'),
                  ),
                ),

              const Spacer(),

              // 大按钮控制区
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  // 上一首
                  _DrivingButton(
                    icon: Icons.skip_previous,
                    onPressed: () => ref.read(playerProvider.notifier).prev(),
                    size: 72,
                  ),
                  const SizedBox(width: 24),
                  // 播放/暂停
                  _DrivingButton(
                    icon: playing ? Icons.pause : Icons.play_arrow,
                    onPressed: () => ref.read(playerProvider.notifier).togglePlay(),
                    size: 96,
                    gradient: true,
                  ),
                  const SizedBox(width: 24),
                  // 下一首
                  _DrivingButton(
                    icon: Icons.skip_next,
                    onPressed: () => ref.read(playerProvider.notifier).next(),
                    size: 72,
                  ),
                ],
              ),

              const SizedBox(height: 40),

              // 提示信息
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: tokens.colors.warning.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(tokens.shape.md),
                  border: Border.all(color: tokens.colors.warning.withValues(alpha: 0.3)),
                ),
                child: Row(
                  children: [
                    Icon(Icons.warning_amber_rounded, size: 20, color: tokens.colors.warning),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        '专注驾驶，注意安全',
                        style: TextStyle(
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
        ),
      ),
    );
  }
}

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
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    return GestureDetector(
      onTap: onPressed,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          gradient: gradient
              ? LinearGradient(colors: [tokens.colors.accent, tokens.colors.accent])
              : null,
          color: gradient ? null : tokens.colors.surface,
          shape: BoxShape.circle,
          border: gradient ? null : Border.all(color: tokens.colors.hairline, width: 2),
          boxShadow: gradient
              ? [
                  BoxShadow(
                    color: tokens.colors.accent.withValues(alpha: 0.4),
                    blurRadius: 30,
                    offset: const Offset(0, 12),
                  ),
                ]
              : null,
        ),
        child: Icon(
          icon,
          size: size * 0.45,
          color: gradient ? Colors.white : tokens.colors.textPrimary,
        ),
      ),
    );
  }
}

class SongInfoPage extends ConsumerWidget {
  const SongInfoPage({super.key, required this.trackKey});
  final String trackKey;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final metadata = ref.watch(songMetadataProvider(trackKey));
    return SubPageScaffold(
      title: '歌曲信息',
      backFallback: '/discover',
      child: metadata.when(
        loading: () => const Padding(
          padding: EdgeInsets.only(top: 120),
          child: Center(child: CircularProgressIndicator()),
        ),
        error: (error, _) => _MetadataError(
          missing: error is SongMetadataMissing,
          onRetry: () => ref.invalidate(songMetadataProvider(trackKey)),
        ),
        data: (value) => _SongMetadataBody(
          metadata: value,
          onPlay: () =>
              ref.read(playerProvider.notifier).playQueuedTrack(value.track.id),
        ),
      ),
    );
  }
}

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
              style: TextStyle(fontSize: 14, color: tokens.colors.textSecondary),
            ),
          ],
        ),
      );
    }
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.error_outline, size: 64, color: tokens.colors.textSecondary),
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
          NoraPrimaryButton(
            label: '重试',
            onPressed: onRetry,
          ),
        ],
      ),
    );
  }
}

class _SongMetadataBody extends ConsumerWidget {
  const _SongMetadataBody({required this.metadata, required this.onPlay});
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
        Row(
          children: [
            CoverImage(
              semanticLabel: '${track.title} 封面',
              size: 72,
              title: track.title,
              gradientColors: track.coverGradient,
              image: catalogTrackCover(ref, catalog),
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
                    style: TextStyle(fontSize: 14, color: tokens.colors.textSecondary),
                  ),
                ],
              ),
            ),
          ],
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
                  : file.origin == LocalAudioOrigin.download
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
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: tokens.colors.surface,
            borderRadius: BorderRadius.circular(tokens.shape.md),
            border: Border.all(color: tokens.colors.hairline),
          ),
          child: Column(
            children: [
              for (var i = 0; i < rows.length; i++) ...[
                if (i > 0) const SizedBox(height: 12),
                rows[i],
              ],
            ],
          ),
        ),
      ],
    );
  }
}

const _qualityLabels = {
  AudioQuality.standard: '标准 128k',
  AudioQuality.high: '高品 320k',
  AudioQuality.lossless: '无损 FLAC',
  AudioQuality.hires: 'Hi-Res 24bit',
};

String? _qualityText(Track? catalog, LocalAudioHeader? header) {
  if (catalog != null && catalog.qualityHints.isNotEmpty) {
    return catalog.qualityHints.map((quality) => _qualityLabels[quality]!).join(
      ' / ',
    );
  }
  if (header?.lossless == true) return '无损';
  return null;
}

String _durationText(Duration duration) {
  final total = duration.inSeconds;
  final m = total ~/ 60;
  final s = total % 60;
  return '$m:${s.toString().padLeft(2, '0')}';
}

Duration? _headerDuration(LocalAudioHeader? header) {
  final seconds = int.tryParse(header?.trackLengthSeconds ?? '');
  if (seconds == null || seconds <= 0) return null;
  return Duration(seconds: seconds);
}

String _sampleRateText(String? hz) {
  final value = int.tryParse(hz ?? '');
  if (value == null || value <= 0) return '未知';
  final khz = value / 1000;
  final text = khz % 1 == 0 ? khz.toInt().toString() : khz.toStringAsFixed(1);
  return '$text kHz';
}

String _sizeText(int? bytes) {
  if (bytes == null) return '未知';
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
  return '${(bytes / 1024 / 1024).toStringAsFixed(1)} MB';
}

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
            color: tokens.colors.accent.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(tokens.shape.sm),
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
