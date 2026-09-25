import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/designsystem/nora_components.dart';
import 'package:noramusic/designsystem/nora_theme.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';
import 'package:noramusic/features/settings/presentation/settings_kit.dart';
import 'package:noramusic/features/settings/presentation/settings_state.dart';
import 'package:noramusic/features/account/presentation/account_state.dart';

class StoragePage extends ConsumerStatefulWidget {
  const StoragePage({super.key});
  @override
  ConsumerState<StoragePage> createState() => _StoragePageState();
}

class _StoragePageState extends ConsumerState<StoragePage> {
  late final TextEditingController _pattern;
  @override
  void initState() {
    super.initState();
    _pattern = TextEditingController(
      text: ref.read(settingsProvider).downloadNamePattern,
    );
  }

  @override
  void dispose() {
    _pattern.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(settingsProvider);
    return SubPageScaffold(
      title: '存储与缓存',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const NoticeBar(text: '播放缓存与用户下载分开管理，当前暂无真实占用统计。'),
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
                const ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('本地歌曲缓存'),
                  subtitle: Text('暂无缓存文件'),
                  trailing: MiniPillButton(label: '清除本地缓存', danger: true),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          const SectionTitle('缓存上限'),
          PanelCard(
            child: ChipSelector(
              options: const [
                ('512MB', '512MB'),
                ('1GB', '1GB'),
                ('2GB', '2GB'),
                ('4GB', '4GB'),
              ],
              selected: '1GB',
              onChanged: (v) =>
                  ref.read(settingsProvider.notifier).setCacheLimitLabel(v),
            ),
          ),
          const SizedBox(height: 18),
          const SectionTitle('下载文件名格式'),
          PanelCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final token in const [
                      '%t',
                      '%s',
                      '%a',
                      '%u',
                      '%q',
                      '%d',
                    ])
                      ActionChip(
                        label: Text(token),
                        onPressed: () {
                          _pattern.text += token;
                          ref
                              .read(settingsProvider.notifier)
                              .setDownloadNamePattern(_pattern.text);
                        },
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _pattern,
                  onChanged: (v) => ref
                      .read(settingsProvider.notifier)
                      .setDownloadNamePattern(v),
                  decoration: const InputDecoration(labelText: '文件名格式'),
                ),
                const SizedBox(height: 8),
                Text(
                  '预览：半岛铁盒 - 周杰伦',
                  style: TextStyle(
                    color: NoraThemeExtension.of(context).textSecondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          const SectionTitle('下载标签写入'),
          PanelCard(
            child: Column(
              children: [
                ToggleRow(
                  title: '基础信息',
                  description: '包括歌曲标题、艺术家、专辑名称等基本信息',
                  value: s.metaBasic,
                  onChanged: (v) =>
                      ref.read(settingsProvider.notifier).setMetaBasic(v),
                ),
                ToggleRow(
                  title: '封面',
                  description: '将专辑封面嵌入到音频文件中',
                  value: s.metaCover,
                  onChanged: (v) =>
                      ref.read(settingsProvider.notifier).setMetaCover(v),
                ),
                ToggleRow(
                  title: '歌词信息',
                  description: '将歌词信息写入音频文件的元信息中',
                  value: s.metaLyrics,
                  onChanged: (v) =>
                      ref.read(settingsProvider.notifier).setMetaLyrics(v),
                ),
                ToggleRow(
                  title: '单独下载歌词文件',
                  description: '同时保存独立的 LRC 歌词文件',
                  value: s.separateLrc,
                  onChanged: (v) =>
                      ref.read(settingsProvider.notifier).setSeparateLrc(v),
                ),
                ChipSelector(
                  options: const [('标准LRC歌词', '标准LRC歌词'), ('逐字歌词', '逐字歌词')],
                  selected: s.lyricFormat,
                  onChanged: (v) =>
                      ref.read(settingsProvider.notifier).setLyricFormat(v),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          const NoticeBar(
            kind: NoticeBarKind.info,
            text: '元数据补全与缓存清理由 P2 下载任务接入，当前设置仅保存偏好。',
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
              Container(
                width: 220,
                height: 220,
                decoration: BoxDecoration(
                  gradient: LinearGradient(colors: t.coverGradient),
                  borderRadius: NoraRadii.large,
                ),
                alignment: Alignment.center,
                child: Text(
                  t.firstChar,
                  style: const TextStyle(fontSize: 80, color: Colors.white),
                ),
              ),
              const SizedBox(height: 20),
              Text(
                t.title,
                style: const TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w800,
                ),
              ),
              Text(
                t.artist,
                style: TextStyle(color: ext.textSecondary, fontSize: 18),
              ),
              const Spacer(),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  IconButton(
                    iconSize: 48,
                    onPressed: () => ref.read(playerProvider.notifier).prev(),
                    icon: const Icon(Icons.skip_previous),
                  ),
                  IconButton(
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
    return SubPageScaffold(
      title: '歌曲信息',
      backFallback: '/discover',
      child: Column(
        children: [
          Container(
            width: 210,
            height: 210,
            decoration: BoxDecoration(
              gradient: LinearGradient(colors: t.coverGradient),
              borderRadius: NoraRadii.large,
            ),
            alignment: Alignment.center,
            child: Text(
              t.firstChar,
              style: const TextStyle(fontSize: 72, color: Colors.white),
            ),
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
                  trailing: Text(t.album ?? '未知'),
                ),
                ListTile(title: const Text('来源'), trailing: Text(t.source)),
                ListTile(
                  title: const Text('时长'),
                  trailing: Text(t.durationText),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: () => ref.read(playerProvider.notifier).playTrack(t),
            child: const Text('播放'),
          ),
        ],
      ),
    );
  }
}
