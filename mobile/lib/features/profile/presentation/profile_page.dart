import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/designsystem/nora_backdrop.dart';
import 'package:noramusic/designsystem/nora_theme.dart';
import 'package:noramusic/designsystem/glass/glass_card.dart';
import 'package:noramusic/designsystem/animations/animated_list_item.dart';
import 'package:noramusic/features/shared/presentation/page_state.dart';
import 'package:noramusic/data/cloud/cloud_repository.dart';

class ProfileNotifier extends Notifier<PageState<void>> {
  @override
  PageState<void> build() => const PageContent(null);
}

final profileProvider = NotifierProvider<ProfileNotifier, PageState<void>>(
  ProfileNotifier.new,
);

class ProfilePage extends ConsumerStatefulWidget {
  const ProfilePage({super.key});

  @override
  ConsumerState<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends ConsumerState<ProfilePage>
    with SingleTickerProviderStateMixin {
  late AnimationController _headerController;
  late Animation<double> _headerAnimation;

  @override
  void initState() {
    super.initState();
    _headerController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
    );
    _headerAnimation = CurvedAnimation(
      parent: _headerController,
      curve: Curves.easeOutCubic,
    );
    _headerController.forward();
  }

  @override
  void dispose() {
    _headerController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(profileProvider);
    return Scaffold(
      key: const ValueKey('route-profile'),
      body: NoraPageBackdrop(
        child: SafeArea(
          child: switch (state) {
            PageLoading() => const Center(child: CircularProgressIndicator()),
            PageError(message: final message) => Center(child: Text(message)),
            _ => _ProfileContent(animation: _headerAnimation),
          },
        ),
      ),
    );
  }
}

class _ProfileContent extends ConsumerWidget {
  const _ProfileContent({required this.animation});

  final Animation<double> animation;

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
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 120),
      children: [
        // Header
        FadeTransition(
          opacity: animation,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0, 0.2),
              end: Offset.zero,
            ).animate(animation),
            child: _buildHeader(context, ext),
          ),
        ),
        const SizedBox(height: 20),

        // User Card
        AnimatedListItem(
          index: 0,
          child: _buildUserCard(context, ext, cloud),
        ),
        const SizedBox(height: 20),

        // Stats Cards
        AnimatedListItem(
          index: 1,
          child: _buildStatsCards(context, ext),
        ),
        const SizedBox(height: 20),

        // Quick Actions
        AnimatedListItem(
          index: 2,
          child: _buildQuickActions(context, ext),
        ),
        const SizedBox(height: 20),

        // Settings Section
        AnimatedListItem(
          index: 3,
          child: _buildSettingsSection(context, ext),
        ),
      ],
    );
  }

  Widget _buildHeader(BuildContext context, NoraThemeExtension ext) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '我的',
                style: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w900,
                  color: ext.textPrimary,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '个人中心与设置',
                style: TextStyle(
                  fontSize: 14,
                  color: ext.textSecondary,
                ),
              ),
            ],
          ),
        ),
        _PressableIcon(
          icon: Icons.settings_outlined,
          onTap: () {
            HapticFeedback.lightImpact();
            context.push('/settings');
          },
        ),
      ],
    );
  }

  Widget _buildUserCard(
    BuildContext context,
    NoraThemeExtension ext,
    CloudRepository cloud,
  ) {
    return GestureDetector(
      onTap: () {
        HapticFeedback.lightImpact();
        context.push('/account');
      },
      child: GlassCard(
        intensity: GlassIntensity.medium,
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Row(
            children: [
              // Avatar
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [ext.accent, ext.accentSecondary],
                  ),
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: ext.accent.withValues(alpha: 0.3),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Center(
                  child: Text(
                    'N',
                    style: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w900,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 16),

              // User Info
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Nora User',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: ext.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [ext.accent, ext.accentSecondary],
                        ),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        '会员',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              // Arrow
              Icon(
                Icons.arrow_forward_ios,
                size: 16,
                color: ext.textSecondary,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStatsCards(BuildContext context, NoraThemeExtension ext) {
    return Row(
      children: [
        Expanded(
          child: _StatCard(
            icon: Icons.music_note,
            label: '播放歌曲',
            value: '1,234',
            gradient: [ext.accent, ext.accentSecondary],
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _StatCard(
            icon: Icons.access_time,
            label: '累计时长',
            value: '156h',
            gradient: [
              Color.lerp(ext.accent, ext.accentSecondary, 0.5)!,
              ext.accentSecondary,
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildQuickActions(BuildContext context, NoraThemeExtension ext) {
    return GlassCard(
      intensity: GlassIntensity.light,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
            child: Text(
              '快捷操作',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: ext.textPrimary,
              ),
            ),
          ),
          _ActionTile(
            icon: Icons.favorite,
            title: '我的收藏',
            subtitle: '查看收藏的歌曲和专辑',
            onTap: () {
              HapticFeedback.lightImpact();
              context.push('/library');
            },
          ),
          _ActionTile(
            icon: Icons.history,
            title: '播放历史',
            subtitle: '查看最近播放的音乐',
            onTap: () {
              HapticFeedback.lightImpact();
              // TODO: Navigate to history
            },
          ),
          _ActionTile(
            icon: Icons.download,
            title: '下载管理',
            subtitle: '管理已下载的音乐',
            onTap: () {
              HapticFeedback.lightImpact();
              // TODO: Navigate to downloads
            },
          ),
        ],
      ),
    );
  }

  Widget _buildSettingsSection(BuildContext context, NoraThemeExtension ext) {
    return GlassCard(
      intensity: GlassIntensity.light,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
            child: Text(
              '更多设置',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: ext.textPrimary,
              ),
            ),
          ),
          _ActionTile(
            icon: Icons.palette_outlined,
            title: '主题设置',
            subtitle: '个性化你的应用外观',
            onTap: () {
              HapticFeedback.lightImpact();
              context.push('/settings/theme');
            },
          ),
          _ActionTile(
            icon: Icons.notifications_outlined,
            title: '通知设置',
            subtitle: '管理推送通知',
            onTap: () {
              HapticFeedback.lightImpact();
              context.push('/settings/notifications');
            },
          ),
          _ActionTile(
            icon: Icons.system_update_alt_outlined,
            title: '检查更新',
            subtitle: '检查并安装最新版本',
            onTap: () {
              HapticFeedback.lightImpact();
              context.push('/settings/update');
            },
          ),
          _ActionTile(
            icon: Icons.info_outline,
            title: '关于',
            subtitle: 'NoraMusic v1.0.0',
            onTap: () {
              HapticFeedback.lightImpact();
              context.push('/settings/about');
            },
          ),
        ],
      ),
    );
  }
}

class _PressableIcon extends StatefulWidget {
  const _PressableIcon({
    required this.icon,
    required this.onTap,
  });

  final IconData icon;
  final VoidCallback onTap;

  @override
  State<_PressableIcon> createState() => _PressableIconState();
}

class _PressableIconState extends State<_PressableIcon>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _scaleAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 100),
    );
    _scaleAnimation = Tween<double>(begin: 1.0, end: 0.92).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeOut),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return GestureDetector(
      onTapDown: (_) => _controller.forward(),
      onTapUp: (_) => _controller.reverse(),
      onTapCancel: () => _controller.reverse(),
      onTap: widget.onTap,
      child: ScaleTransition(
        scale: _scaleAnimation,
        child: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: isDark
                ? ext.surfaceVariant.withValues(alpha: 0.8)
                : ext.surfaceVariant.withValues(alpha: 0.5),
            shape: BoxShape.circle,
            border: isDark
                ? Border.all(
                    color: ext.border.withValues(alpha: 0.3),
                    width: 1,
                  )
                : null,
          ),
          child: Icon(
            widget.icon,
            size: 22,
            color: ext.textPrimary,
          ),
        ),
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.icon,
    required this.label,
    required this.value,
    required this.gradient,
  });

  final IconData icon;
  final String label;
  final String value;
  final List<Color> gradient;

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);

    return GlassCard(
      intensity: GlassIntensity.medium,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ShaderMask(
              shaderCallback: (bounds) => LinearGradient(
                colors: gradient,
              ).createShader(bounds),
              child: Icon(
                icon,
                size: 28,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              value,
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w900,
                foreground: Paint()
                  ..shader = LinearGradient(
                    colors: gradient,
                  ).createShader(const Rect.fromLTWH(0, 0, 100, 30)),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                color: ext.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ActionTile extends StatefulWidget {
  const _ActionTile({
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
  State<_ActionTile> createState() => _ActionTileState();
}

class _ActionTileState extends State<_ActionTile>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _scaleAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 100),
    );
    _scaleAnimation = Tween<double>(begin: 1.0, end: 0.98).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeOut),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);

    return GestureDetector(
      onTapDown: (_) => _controller.forward(),
      onTapUp: (_) => _controller.reverse(),
      onTapCancel: () => _controller.reverse(),
      onTap: widget.onTap,
      child: ScaleTransition(
        scale: _scaleAnimation,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: ext.surfaceVariant.withValues(alpha: 0.3),
                width: 0.5,
              ),
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: ext.surfaceVariant.withValues(alpha: 0.5),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  widget.icon,
                  size: 20,
                  color: ext.textPrimary,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.title,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: ext.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      widget.subtitle,
                      style: TextStyle(
                        fontSize: 12,
                        color: ext.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.arrow_forward_ios,
                size: 14,
                color: ext.textSecondary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
