import 'package:flutter/material.dart';
import 'package:noramusic/designsystem/cover_image.dart';
import 'package:noramusic/designsystem/source_chip.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/designsystem/nora_components.dart';
import 'package:noramusic/designsystem/nora_theme.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';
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
                  ' / ${(value.maxBytes / (1024 * 1024)).round()} MB，用户下载独立保留。',
            ),
            loading: () => const LinearProgressIndicator(),
            error: (_, _) => TextButton.icon(
              icon: const Icon(Icons.refresh),
              label: const Text('读取缓存占用失败，重试'),
              onPressed: () => ref.invalidate(cacheUsageProvider),
            ),
          ),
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
                ToggleRow(
                  title: '自动缓存音乐',
                  description: '播放时自动读取/写入缓存，加速后续播放',
                  value: s.autoCache,
                  onChanged: (v) =>
                      ref.read(settingsProvider.notifier).setAutoCache(v),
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
        SizedBox(
          width: double.infinity,
          child: FilledButton(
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
            child: const Text('创建分享'),
          ),
        ),
        const SizedBox(height: 8),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton(
            onPressed: () => context.push('/share/demo-poster'),
            child: const Text('生成分享海报'),
          ),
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
            color: NoraThemeExtension.of(context).textSecondary,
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
    final ext = NoraThemeExtension.of(context);
    final colors = [
      [ext.accent, ext.accentSecondary],
      [ext.success, ext.accentSecondary],
      [ext.warning, ext.error],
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
              color: ext.surface,
              borderRadius: NoraRadii.large,
              boxShadow: NoraColors.cardShadow,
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
                  style: TextStyle(color: ext.textSecondary, fontSize: 11),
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
                            [ext.accent, ext.accentSecondary],
                            [ext.success, ext.accentSecondary],
                            [ext.warning, ext.error],
                          ][i],
                        ),
                        borderRadius: NoraRadii.small,
                        border: Border.all(
                          color: selected == i
                              ? ext.accent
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
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: () => ScaffoldMessenger.of(context)
                  .showSnackBar(const SnackBar(content: Text('海报导出 P2 接入'))),
              child: const Text('保存图片到相册'),
            ),
          ),
          const SizedBox(height: 12),
          PanelCard(
            child: Column(
              children: [
                Icon(Icons.qr_code_2, size: 70, color: ext.textSecondary),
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
    final p = ref.watch(playerProvider);
    final ext = NoraThemeExtension.of(context);
    final t = p.currentTrack;
    return Scaffold(
      backgroundColor: ext.backgroundGradient.first,
      body: SafeArea(
        child: Column(
          children: [
            Align(
              alignment: Alignment.topLeft,
              child: IconButton(
                onPressed: () => context.pop(),
                icon: const Icon(Icons.close),
              ),
            ),
            if (t == null)
              const Expanded(child: Center(child: Text('暂无播放')))
            else ...[
              Flexible(
                child: CoverImage(
                  semanticLabel: '${t.title} 封面',
                  size: 180,
                  image: p.catalogTrack?.coverUrl == null
                      ? null
                      : NetworkImage(p.catalogTrack!.coverUrl.toString()),
                  title: t.title,
                  gradientColors: t.coverGradient,
                ),
              ),
              const SizedBox(height: 20),
              Text(
                t.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w800,
                ),
              ),
              Text(
                t.artist,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: ext.textSecondary, fontSize: 18),
              ),
              if (p.playbackError != null)
                Text(
                  p.playbackError!,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: ext.error),
                ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  IconButton(
                    tooltip: '上一首',
                    iconSize: 48,
                    onPressed: () => ref.read(playerProvider.notifier).prev(),
                    icon: const Icon(Icons.skip_previous),
                  ),
                  IconButton(
                    tooltip: p.isPlaying ? '暂停' : '播放',
                    iconSize: 72,
                    onPressed: () =>
                        ref.read(playerProvider.notifier).togglePlay(),
                    icon: Icon(
                      p.isPlaying
                          ? Icons.pause_circle_filled
                          : Icons.play_circle_filled,
                    ),
                  ),
                  IconButton(
                    tooltip: '下一首',
                    iconSize: 48,
                    onPressed: () => ref.read(playerProvider.notifier).next(),
                    icon: const Icon(Icons.skip_next),
                  ),
                ],
              ),
              const SizedBox(height: 30),
              const Text('驾驶模式', style: TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 20),
            ],
          ],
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
    final p = ref.watch(playerProvider);
    final t = [
      ...p.queue,
      if (p.currentTrack != null) p.currentTrack!,
    ].where((x) => x.id == trackKey).firstOrNull;
    if (t == null) {
      return SubPageScaffold(
        title: '歌曲信息',
        backFallback: '/discover',
        child: const Center(child: Text('未找到该歌曲\n可能已不在当前队列中')),
      );
    }
    final ext = NoraThemeExtension.of(context);
    final catalog = p.catalogTracks[trackKey];
    return SubPageScaffold(
      title: '歌曲信息',
      backFallback: '/discover',
      child: Column(
        children: [
          CoverImage(
            semanticLabel: '${t.title} 封面',
            size: 210,
            title: t.title,
            gradientColors: t.coverGradient,
            image: catalog?.coverUrl == null
                ? null
                : NetworkImage(catalog!.coverUrl.toString()),
          ),
          const SizedBox(height: 14),
          Text(
            t.title,
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
          ),
          Text(t.artist, style: TextStyle(color: ext.textSecondary)),
          const SizedBox(height: 16),
          PanelCard(
            child: Column(
              children: [
                ListTile(
                  title: const Text('专辑'),
                  subtitle: Text(catalog?.album?.title ?? t.album ?? '未知'),
                ),
                ListTile(
                  title: const Text('来源'),
                  subtitle: Text(SourceChip.nameOf(t.source)),
                ),
                ListTile(
                  title: const Text('时长'),
                  subtitle: Text(
                    catalog != null && catalog.duration == null
                        ? '未知'
                        : t.durationText,
                  ),
                ),
                if (catalog != null)
                  ListTile(
                    title: const Text('歌曲 ID'),
                    subtitle: SelectableText(catalog.key.remoteSongId),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: () =>
                ref.read(playerProvider.notifier).playQueuedTrack(t.id),
            child: const Text('播放'),
          ),
        ],
      ),
    );
  }
}
