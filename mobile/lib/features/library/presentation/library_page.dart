import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/designsystem/nora_theme.dart';
import 'package:noramusic/features/shared/presentation/page_state.dart';

class LibraryNotifier extends Notifier<PageState<void>> {
  @override
  PageState<void> build() => const PageContent(null);
}

final libraryProvider = NotifierProvider<LibraryNotifier, PageState<void>>(
  LibraryNotifier.new,
);

class LibraryPage extends ConsumerWidget {
  const LibraryPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(libraryProvider);
    return Scaffold(
      key: const ValueKey('route-library'),
      appBar: AppBar(title: const Text('音乐库')),
      body: switch (state) {
        PageLoading() => const Center(child: CircularProgressIndicator()),
        PageError(message: final message) => Center(child: Text(message)),
        _ => const _LibraryContent(),
      },
    );
  }
}

class _LibraryContent extends StatelessWidget {
  const _LibraryContent();

  @override
  Widget build(BuildContext context) {
    final colors = NoraColors.of(context);
    return ListView(
      padding: const EdgeInsets.all(NoraSpacing.s16),
      children: [
        _LibraryEntry(
          icon: Icons.favorite_outline,
          title: '收藏',
          subtitle: '查看收藏的歌曲',
          onTap: () => context.push('/library/favorites'),
        ),
        _LibraryEntry(
          icon: Icons.playlist_play_outlined,
          title: '我的歌单',
          subtitle: '创建和管理歌单',
          onTap: () => context.push('/library/playlists'),
        ),
        _LibraryEntry(
          icon: Icons.folder_outlined,
          title: '本地音乐',
          subtitle: '扫描本地音频文件',
          onTap: () => context.push('/library/local'),
        ),
        _LibraryEntry(
          icon: Icons.history_outlined,
          title: '最近播放',
          subtitle: '查看播放历史',
          onTap: () => context.push('/library/recent'),
        ),
        _LibraryEntry(
          icon: Icons.download_outlined,
          title: '下载管理',
          subtitle: '管理已下载的音乐',
          onTap: () => context.push('/library/downloads'),
        ),
        const SizedBox(height: NoraSpacing.s24),
        Center(
          child: Text(
            'P0-05B 将接入真实数据',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: colors.textSecondary,
            ),
          ),
        ),
      ],
    );
  }
}

class _LibraryEntry extends StatelessWidget {
  const _LibraryEntry({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = NoraColors.of(context);
    return Card(
      margin: const EdgeInsets.only(bottom: NoraSpacing.s8),
      child: ListTile(
        leading: Icon(icon, color: colors.accent),
        title: Text(title),
        subtitle: Text(subtitle),
        trailing: Icon(Icons.chevron_right, color: colors.textSecondary),
        onTap: onTap,
      ),
    );
  }
}
