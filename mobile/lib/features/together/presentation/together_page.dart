import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/designsystem/nora_components.dart';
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
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: NoraThemeExtension.of(context).backgroundGradient,
          ),
        ),
        child: SafeArea(
          child: switch (state) {
            PageLoading() => const Center(child: CircularProgressIndicator()),
            PageError(message: final message) => Center(child: Text(message)),
            _ => const _TogetherContent(),
          },
        ),
      ),
    );
  }
}

class _TogetherContent extends StatelessWidget {
  const _TogetherContent();

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 148),
      children: [
        PageHead(
          '一起听',
          sub: '和朋友实时同步听歌',
          trailing: const NoraBadge('Beta'),
        ),
        // Hero
        Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF1D4ED8), Color(0xFF2563EB), Color(0xFF0891B2)],
              stops: [0, 0.45, 1],
            ),
            borderRadius: NoraRadii.large,
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF2563EB).withValues(alpha: 0.35),
                blurRadius: 32,
                offset: const Offset(0, 12),
              ),
            ],
          ),
          child: Stack(
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    '音乐,一起听更有感觉',
                    style: TextStyle(
                      fontSize: 21,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 7),
                  Text(
                    '创建房间邀请好友,播放进度实时同步,\n共享队列、边听边聊。',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: Colors.white.withValues(alpha: 0.85),
                      height: 1.6,
                    ),
                  ),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      _HeroButton(
                        label: '创建房间',
                        onTap: () => context.push('/together/create'),
                      ),
                      const SizedBox(width: 10),
                      _HeroButton(
                        label: '加入房间',
                        ghost: true,
                        onTap: () => context.push('/together/join'),
                      ),
                    ],
                  ),
                ],
              ),
              Positioned(
                right: 0,
                top: 0,
                child: Icon(
                  Icons.graphic_eq,
                  color: Colors.white.withValues(alpha: 0.85),
                  size: 22,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        SectionTitle(
          '最近房间',
          trailing: GestureDetector(
            onTap: () => context.push('/together/recent'),
            child: Text(
              '历史 ›',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: ext.textSecondary,
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        _RoomRow(name: '深夜华语金曲房', members: 5, code: '836254'),
        _RoomRow(name: '学习自习室·轻音乐', members: 3, code: '520131'),
        _RoomRow(name: '周末嗨歌派对', members: 8, code: '775852'),
        const SizedBox(height: 24),
        const SectionTitle('功能说明'),
        const SizedBox(height: 12),
        Container(
          decoration: BoxDecoration(
            color: ext.surface,
            borderRadius: NoraRadii.medium,
            border: Border.all(color: ext.border),
            boxShadow: NoraColors.cardShadow,
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            child: Column(
              children: [
                _FeatureItem(
                  colors: const [Color(0xFF3B82F6), Color(0xFF22D3EE)],
                  icon: Icons.headset,
                  title: '同步播放',
                  desc: '房主操作播放 / 暂停 / 切歌,全员进度毫秒级对齐。',
                ),
                _FeatureItem(
                  colors: const [Color(0xFF0EA5E9), Color(0xFF34D399)],
                  icon: Icons.queue_music,
                  title: '共享队列',
                  desc: '房间成员都可以点歌,按顺序进入公共播放队列。',
                ),
                _FeatureItem(
                  colors: const [Color(0xFFF59E0B), Color(0xFFF97316)],
                  icon: Icons.chat_bubble_outline,
                  title: '房间聊天',
                  desc: '文字与表情实时互动,不错过任何一句吐槽。',
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _HeroButton extends StatelessWidget {
  const _HeroButton({
    required this.label,
    this.ghost = false,
    required this.onTap,
  });

  final String label;
  final bool ghost;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
        decoration: BoxDecoration(
          color: ghost ? Colors.white.withValues(alpha: 0.2) : Colors.white,
          borderRadius: BorderRadius.circular(14),
          boxShadow: ghost
              ? null
              : [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.15),
                    blurRadius: 18,
                    offset: const Offset(0, 6),
                  ),
                ],
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: ghost ? Colors.white : const Color(0xFF2563EB),
          ),
        ),
      ),
    );
  }
}

class _RoomRow extends StatelessWidget {
  const _RoomRow({
    required this.name,
    required this.members,
    required this.code,
  });

  final String name;
  final int members;
  final String code;

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    return InkWell(
      onTap: () {},
      borderRadius: NoraRadii.medium,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: ext.surface,
          borderRadius: NoraRadii.medium,
          border: Border.all(color: ext.border),
          boxShadow: NoraColors.cardShadow,
        ),
        child: Row(
          children: [
            GradientIcon(
              colors: const [Color(0xFF3B82F6), Color(0xFF22D3EE)],
              size: 42,
              radius: 12,
              child: const Icon(Icons.group, size: 19, color: Colors.white),
            ),
            const SizedBox(width: 13),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: ext.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '$members 人在线 · 口令 $code',
                    style: TextStyle(
                      fontSize: 12,
                      color: ext.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right, color: ext.textSecondary),
          ],
        ),
      ),
    );
  }
}

class _FeatureItem extends StatelessWidget {
  const _FeatureItem({
    required this.colors,
    required this.icon,
    required this.title,
    required this.desc,
  });

  final List<Color> colors;
  final IconData icon;
  final String title;
  final String desc;

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GradientIcon(
            colors: colors,
            size: 34,
            radius: 10,
            child: Icon(icon, size: 17, color: Colors.white),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: ext.textPrimary,
                      ),
                    ),
                    const SizedBox(width: 7),
                    const NoraBadge('即将支持'),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  desc,
                  style: TextStyle(
                    fontSize: 12,
                    color: ext.textSecondary,
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
