import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/designsystem/nora_components.dart';
import 'package:noramusic/designsystem/nora_theme.dart';
import 'package:noramusic/features/shared/presentation/page_state.dart';
import 'package:noramusic/data/cloud/cloud_repository.dart';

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
            _ => const _ProfileContent(),
          },
        ),
      ),
    );
  }
}

class _ProfileContent extends ConsumerWidget {
  const _ProfileContent();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cloud = ref.watch(cloudRepositoryProvider);
    return ListenableBuilder(
      listenable: cloud,
      builder: (context, _) => _buildContent(context, cloud),
    );
  }

  Widget _buildContent(BuildContext context, CloudRepository cloud) {
    final ext = NoraThemeExtension.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 148),
      children: [
        PageHead(
          '我的',
          sub: '账号、统计与应用设置',
          trailing: Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: ext.surface,
              borderRadius: NoraRadii.medium,
              border: Border.all(color: ext.border),
            ),
            child: Icon(
              Icons.settings_outlined,
              color: ext.textPrimary,
              size: 20,
            ),
          ),
        ),
        // 账号卡
        InkWell(
          onTap: () => context.push('/account'),
          borderRadius: NoraRadii.large,
          child: Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: ext.surface,
              borderRadius: NoraRadii.large,
              border: Border.all(color: ext.border),
              boxShadow: NoraColors.cardShadow,
            ),
            child: Row(
              children: [
                Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [ext.accent, ext.accentSecondary],
                    ),
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: const Text(
                    'N',
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              cloud.account?['email'] as String? ?? '未登录',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: ext.textPrimary,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '登录后同步收藏与歌单',
                        style: TextStyle(
                          fontSize: 12,
                          color: ext.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [ext.accent, ext.accentSecondary],
                    ),
                    borderRadius: NoraRadii.medium,
                    boxShadow: [
                      BoxShadow(
                        color: ext.accent.withValues(alpha: 0.35),
                        blurRadius: 18,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: Text(
                    cloud.loggedIn ? '账号' : '登录',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 24),
        const SectionTitle('本周听歌'),
        const SizedBox(height: 12),
        SizedBox(
          height: 122,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.all(2),
            children: const [
              StatCard(value: '12.5h', label: '听歌时长', trend: '↑ 比上周 +18%'),
              StatCard(value: '217', label: '播放次数', trend: '↑ 比上周 +9%'),
              StatCard(value: '43', label: '收藏新增', trend: '↑ 比上周 +6%'),
              StatCard(value: '6', label: '活跃天数', trend: '↑ 连续 6 天'),
            ],
          ),
        ),
        const SizedBox(height: 24),
        const SectionTitle('功能'),
        const SizedBox(height: 12),
        GridView.count(
          crossAxisCount: 3,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: 1.0,
          children: [
            FunctionGridItem(
              colors: const [Color(0xFF64748B), Color(0xFF334155)],
              icon: const Icon(Icons.settings, size: 19, color: Colors.white),
              label: '设置',
              onTap: () => context.push('/settings'),
            ),
            FunctionGridItem(
              colors: const [Color(0xFF3B82F6), Color(0xFF22D3EE)],
              icon: const Icon(Icons.music_note, size: 19, color: Colors.white),
              label: '音源管理',
              badge: const NoraBadge('开发中', kind: NoraBadgeKind.dev),
              onTap: () => context.push('/settings/sources'),
            ),
            FunctionGridItem(
              colors: const [Color(0xFF0EA5E9), Color(0xFF2563EB)],
              icon: const Icon(Icons.download, size: 19, color: Colors.white),
              label: '下载',
              onTap: () => context.push('/library/downloads'),
            ),
            FunctionGridItem(
              colors: const [Color(0xFFF59E0B), Color(0xFFEF4444)],
              icon: const Icon(Icons.mic, size: 19, color: Colors.white),
              label: '听歌识曲',
              badge: const NoraBadge('暂不可用', kind: NoraBadgeKind.blocked),
              onTap: () => context.push('/recognition'),
            ),
            FunctionGridItem(
              colors: const [Color(0xFF34D399), Color(0xFF059669)],
              icon: const Icon(Icons.sync, size: 19, color: Colors.white),
              label: '云同步',
              badge: const NoraBadge('开发中', kind: NoraBadgeKind.dev),
              onTap: () => context.push('/account/sync'),
            ),
            FunctionGridItem(
              colors: null,
              icon: const Icon(Icons.smart_toy, size: 19, color: Colors.white),
              label: 'AI 助手',
              badge: const NoraBadge('即将支持'),
              onTap: () => context.push('/assistant'),
            ),
            FunctionGridItem(
              colors: const [Color(0xFF14B8A6), Color(0xFF0EA5E9)],
              icon: const Icon(Icons.cast, size: 19, color: Colors.white),
              label: '投屏',
              badge: const NoraBadge('即将支持'),
              onTap: () => context.push('/cast'),
            ),
            FunctionGridItem(
              colors: const [Color(0xFF38BDF8), Color(0xFF2563EB)],
              icon: const Icon(
                Icons.system_update,
                size: 19,
                color: Colors.white,
              ),
              label: '检查更新',
              onTap: () => context.push('/settings/update'),
            ),
          ],
        ),
      ],
    );
  }
}
