import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/designsystem/nora_theme.dart';
import 'package:noramusic/features/shared/presentation/page_state.dart';

class ProfileNotifier extends Notifier<PageState<void>> {
  @override
  PageState<void> build() => const PageContent(null);
}

final profileProvider = NotifierProvider<ProfileNotifier, PageState<void>>(
  ProfileNotifier.new,
);

class ProfilePage extends ConsumerWidget {
  const ProfilePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(profileProvider);
    return Scaffold(
      key: const ValueKey('route-profile'),
      appBar: AppBar(title: const Text('我的')),
      body: switch (state) {
        PageLoading() => const Center(child: CircularProgressIndicator()),
        PageError(message: final message) => Center(child: Text(message)),
        _ => const _ProfileContent(),
      },
    );
  }
}

class _ProfileContent extends StatelessWidget {
  const _ProfileContent();

  @override
  Widget build(BuildContext context) {
    final colors = NoraColors.of(context);
    return ListView(
      padding: const EdgeInsets.all(NoraSpacing.s16),
      children: [
        _ProfileHeader(),
        const SizedBox(height: NoraSpacing.s24),
        _ProfileEntry(
          icon: Icons.person_outline,
          title: '账号',
          subtitle: '登录、个人资料、云服务器',
          onTap: () => context.push('/account'),
        ),
        _ProfileEntry(
          icon: Icons.settings_outlined,
          title: '设置',
          subtitle: '音源、存储、权限、更新',
          onTap: () => context.push('/settings'),
        ),
        _ProfileEntry(
          icon: Icons.music_note_outlined,
          title: '听歌识曲',
          subtitle: '识别正在播放的音乐',
          onTap: () => context.push('/recognition'),
        ),
        _ProfileEntry(
          icon: Icons.smart_toy_outlined,
          title: 'AI 助手',
          subtitle: '智能音乐推荐',
          onTap: () => context.push('/assistant'),
        ),
        const SizedBox(height: NoraSpacing.s24),
        Center(
          child: Text(
            'P0-05D 将接入账号和云服务',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: colors.textSecondary,
            ),
          ),
        ),
      ],
    );
  }
}

class _ProfileHeader extends StatelessWidget {
  const _ProfileHeader();

  @override
  Widget build(BuildContext context) {
    final colors = NoraColors.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(NoraSpacing.s24),
        child: Row(
          children: [
            CircleAvatar(
              radius: 32,
              backgroundColor: colors.accentContainer,
              child: Icon(Icons.person_outline, size: 32, color: colors.accent),
            ),
            const SizedBox(width: NoraSpacing.s16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '未登录',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      color: colors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: NoraSpacing.s4),
                  Text(
                    '登录后同步歌单和设置',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: colors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            TextButton(
              onPressed: () => context.push('/account'),
              child: const Text('登录'),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProfileEntry extends StatelessWidget {
  const _ProfileEntry({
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
