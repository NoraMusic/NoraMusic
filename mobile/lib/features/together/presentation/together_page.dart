import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/designsystem/nora_theme.dart';
import 'package:noramusic/features/shared/presentation/page_state.dart';

class TogetherNotifier extends Notifier<PageState<void>> {
  @override
  PageState<void> build() => const PageContent(null);
}

final togetherProvider = NotifierProvider<TogetherNotifier, PageState<void>>(
  TogetherNotifier.new,
);

class TogetherPage extends ConsumerWidget {
  const TogetherPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(togetherProvider);
    return Scaffold(
      key: const ValueKey('route-together'),
      appBar: AppBar(title: const Text('一起听')),
      body: switch (state) {
        PageLoading() => const Center(child: CircularProgressIndicator()),
        PageError(message: final message) => Center(child: Text(message)),
        _ => const _TogetherContent(),
      },
    );
  }
}

class _TogetherContent extends StatelessWidget {
  const _TogetherContent();

  @override
  Widget build(BuildContext context) {
    final colors = NoraColors.of(context);
    return ListView(
      padding: const EdgeInsets.all(NoraSpacing.s16),
      children: [
        _ActionCard(
          icon: Icons.add_circle_outline,
          title: '创建房间',
          subtitle: '邀请好友一起听歌',
          onTap: () => context.push('/together/create'),
        ),
        _ActionCard(
          icon: Icons.login_outlined,
          title: '加入房间',
          subtitle: '输入口令加入已有房间',
          onTap: () => context.push('/together/join'),
        ),
        _ActionCard(
          icon: Icons.history_outlined,
          title: '最近房间',
          subtitle: '查看最近加入的房间',
          onTap: () => context.push('/together/recent'),
        ),
        const SizedBox(height: NoraSpacing.s24),
        Center(
          child: Text(
            'P0-05C 将接入真实房间功能',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: colors.textSecondary,
            ),
          ),
        ),
      ],
    );
  }
}

class _ActionCard extends StatelessWidget {
  const _ActionCard({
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
      margin: const EdgeInsets.only(bottom: NoraSpacing.s12),
      child: InkWell(
        onTap: onTap,
        borderRadius: NoraRadii.item,
        child: Padding(
          padding: const EdgeInsets.all(NoraSpacing.s20),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: colors.accentContainer,
                  borderRadius: NoraRadii.item,
                ),
                child: Icon(icon, color: colors.accent),
              ),
              const SizedBox(width: NoraSpacing.s16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        color: colors.textPrimary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: NoraSpacing.s4),
                    Text(
                      subtitle,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: colors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right, color: colors.textSecondary),
            ],
          ),
        ),
      ),
    );
  }
}
