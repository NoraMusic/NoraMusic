import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/designsystem/nora_theme.dart';
import 'package:noramusic/designsystem/view_states.dart';
import 'package:noramusic/features/shared/presentation/page_state.dart';

class DiscoverNotifier extends Notifier<PageState<void>> {
  @override
  PageState<void> build() => const PageContent(null);

  void refresh() {
    state = const PageLoading();
    // P1 接入真实数据后恢复为 PageContent
    state = const PageContent(null);
  }
}

final discoverProvider = NotifierProvider<DiscoverNotifier, PageState<void>>(
  DiscoverNotifier.new,
);

class DiscoverPage extends ConsumerWidget {
  const DiscoverPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(discoverProvider);
    return Scaffold(
      key: const ValueKey('route-discover'),
      appBar: AppBar(
        title: const Text('发现'),
        actions: [
          IconButton(
            tooltip: '搜索',
            icon: const Icon(Icons.search),
            onPressed: () => context.push('/search'),
          ),
        ],
      ),
      body: switch (state) {
        PageLoading() => const LoadingState(),
        PageError(message: final message, canRetry: final canRetry) =>
          ErrorState(
            title: '加载失败',
            description: message,
            actionLabel: canRetry ? '重试' : null,
            onAction: canRetry
                ? () => ref.read(discoverProvider.notifier).refresh()
                : null,
          ),
        PageEmpty(message: final message) => EmptyState(
            title: '暂无内容',
            description: message,
          ),
        PageUnavailable(reason: final reason) => EmptyState(
            title: '暂不可用',
            description: reason,
          ),
        _ => const _DiscoverContent(),
      },
    );
  }
}

class _DiscoverContent extends StatelessWidget {
  const _DiscoverContent();

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(NoraSpacing.s16),
      children: [
        _SectionHeader(title: '推荐歌单'),
        const SizedBox(height: NoraSpacing.s12),
        _PlaceholderCard(
          icon: Icons.library_music_outlined,
          title: '歌单推荐',
          subtitle: 'P1 接入 kw 平台推荐',
        ),
        const SizedBox(height: NoraSpacing.s24),
        _SectionHeader(title: '热门歌曲'),
        const SizedBox(height: NoraSpacing.s12),
        _PlaceholderCard(
          icon: Icons.music_note_outlined,
          title: '热门歌曲',
          subtitle: 'P1 接入平台热门榜单',
        ),
        const SizedBox(height: NoraSpacing.s24),
        _SectionHeader(title: '最新上架'),
        const SizedBox(height: NoraSpacing.s12),
        _PlaceholderCard(
          icon: Icons.new_releases_outlined,
          title: '最新上架',
          subtitle: 'P1 接入最新内容',
        ),
      ],
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Text(
      title,
      style: Theme.of(context).textTheme.titleMedium?.copyWith(
        color: NoraColors.of(context).textPrimary,
        fontWeight: FontWeight.w600,
      ),
    );
  }
}

class _PlaceholderCard extends StatelessWidget {
  const _PlaceholderCard({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final colors = NoraColors.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(NoraSpacing.s24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 40, color: colors.textSecondary),
            const SizedBox(height: NoraSpacing.s12),
            Text(
              title,
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                color: colors.textPrimary,
              ),
            ),
            const SizedBox(height: NoraSpacing.s4),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: colors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
