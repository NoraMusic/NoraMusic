import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/designsystem/nora_backdrop.dart';
import 'package:noramusic/designsystem/nora_sheet.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';
import 'package:noramusic/designsystem/glass/glass_card.dart';
import 'package:noramusic/designsystem/animations/animated_list_item.dart';
import 'package:noramusic/features/library/application/library_persistence.dart';
import 'package:noramusic/features/library/application/local_music.dart';
import 'package:noramusic/features/library/presentation/library_page.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';
import 'package:noramusic/features/shared/presentation/page_state.dart';
import 'package:noramusic/data/cloud/cloud_repository.dart';

/// 个人中心页状态 notifier：页面数据来自各 provider 直读，
/// 这里仅保留统一的页面状态机入口（当前恒为内容态）。
class ProfileNotifier extends Notifier<PageState<void>> {
  @override
  PageState<void> build() => const PageContent(null);
}

/// 个人中心页状态 provider：页面数据由各 provider 直接驱动，
/// 该状态仅用于承载加载/异常分支（当前正常路径恒为内容态）。
final profileProvider = NotifierProvider<ProfileNotifier, PageState<void>>(
  ProfileNotifier.new,
);

/// 「我的」 tab 页面：聚合账号入口、音乐库分区与我的歌单。
class ProfilePage extends ConsumerStatefulWidget {
  /// 创建个人中心页。
  const ProfilePage({super.key});

  @override
  ConsumerState<ProfilePage> createState() => _ProfilePageState();
}

/// 个人中心页的 State：负责进场时头部的淡入上移动画。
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
    final persistence = ref.read(libraryPersistenceProvider);
    return Scaffold(
      key: const ValueKey('route-profile'),
      body: NoraPageBackdrop(
        child: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: switch (state) {
                  PageLoading() => const Center(
                    child: CircularProgressIndicator(),
                  ),
                  PageError(message: final message) => Center(
                    child: Text(message),
                  ),
                  _ => _ProfileContent(animation: _headerAnimation),
                },
              ),
              // 与原「音乐库」页一致的持久化错误提示条
              ValueListenableBuilder<String?>(
                valueListenable: persistence.error,
                builder: (context, error, _) => error == null
                    ? const SizedBox.shrink()
                    : ListTile(
                        title: Text(error),
                        trailing: TextButton(
                          onPressed: () async {
                            try {
                              await persistence.retry();
                            } catch (_) {}
                          },
                          child: const Text('重试'),
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 个人中心正文：监听云仓库变化，随进场动画渐次展开各分区。
class _ProfileContent extends ConsumerWidget {
  /// 创建正文，[animation] 为头部进场动画。
  const _ProfileContent({required this.animation});

  final Animation<double> animation;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cloud = ref.watch(cloudRepositoryProvider);
    return ListenableBuilder(
      listenable: cloud,
      builder: (context, _) => _buildContent(context, ref, cloud),
    );
  }

  /// 组装整页内容：头部 → 用户卡片 → 音乐库 → 我的歌单，
  /// 各分区通过 AnimatedListItem 依次错峰入场。
  Widget _buildContent(
    BuildContext context,
    WidgetRef ref,
    CloudRepository cloud,
  ) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    ref.watch(libraryProvider);
    final localCount = ref.watch(localMusicProvider).files.length;
    final player = ref.watch(playerProvider);
    final library = ref.watch(libraryProvider.notifier);
    final playlists = library.playlists;

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 120),
      children: [
        // 头部标题区
        FadeTransition(
          opacity: animation,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0, 0.2),
              end: Offset.zero,
            ).animate(animation),
            child: _buildHeader(context, tokens),
          ),
        ),
        const SizedBox(height: 20),

        // 用户卡片（登录相关，保持不动）
        AnimatedListItem(
          index: 0,
          child: _buildUserCard(context, tokens, cloud),
        ),
        const SizedBox(height: 20),

        // 音乐库（原音乐库 tab 内容,按本页视觉语言重排）
        AnimatedListItem(
          index: 1,
          child: _buildLibrarySection(
            context,
            tokens,
            favorites: player.favorites.length,
            localCount: localCount,
            recentCount: player.recentTracks.length,
          ),
        ),
        const SizedBox(height: 24),

        // 我的歌单
        AnimatedListItem(
          index: 2,
          child: _buildPlaylistSection(context, ref, tokens, playlists),
        ),
      ],
    );
  }

  /// 页面标题区：「我的」大标题与副标题，右侧跳转设置页。
  Widget _buildHeader(BuildContext context, NoraThemeTokens tokens) {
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
                  color: tokens.colors.textPrimary,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '收藏、歌单与本地音乐',
                style: TextStyle(
                  fontSize: 14,
                  color: tokens.colors.textSecondary,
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

  /// 账号入口卡片：点击进入账号页 /account。
  Widget _buildUserCard(
    BuildContext context,
    NoraThemeTokens tokens,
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
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              // 头像
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [tokens.colors.accent, tokens.colors.accent],
                  ),
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: tokens.colors.accent.withValues(alpha: 0.3),
                      blurRadius: 10,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: const Center(
                  child: Text(
                    'N',
                    style: TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w900,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),

              // 用户信息
              Expanded(
                child: Row(
                  children: [
                    Text(
                      'Nora User',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: tokens.colors.textPrimary,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [tokens.colors.accent, tokens.colors.accent],
                        ),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: const Text(
                        '会员',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              // 右侧箭头指示
              Icon(
                Icons.arrow_forward_ios,
                size: 14,
                color: tokens.colors.textSecondary,
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// 音乐库分区:五个入口统一为本页的中性列表行,仅以 12% 淡彩
  /// 图标盒保留各功能的色相身份,不再使用原页的彩色渐变大卡。
  Widget _buildLibrarySection(
    BuildContext context,
    NoraThemeTokens tokens, {
    required int favorites,
    required int localCount,
    required int recentCount,
  }) {
    final entries = [
      (
        icon: Icons.favorite_rounded,
        color: const Color(0xFFEF4444),
        title: '我的收藏',
        subtitle: '$favorites 首歌曲',
        route: '/library/favorites',
      ),
      (
        icon: Icons.library_music_rounded,
        color: const Color(0xFF0EA5E9),
        title: '本地音乐',
        subtitle: '$localCount 首歌曲',
        route: '/library/local',
      ),
      (
        icon: Icons.history_rounded,
        color: const Color(0xFFF97316),
        title: '最近播放',
        subtitle: '$recentCount 首歌曲',
        route: '/library/recent',
      ),
      (
        icon: Icons.offline_bolt_rounded,
        color: tokens.colors.success,
        title: '离线随身听',
        subtitle: '已下载与播放缓存',
        route: '/library/offline',
      ),
      (
        icon: Icons.group_rounded,
        color: const Color(0xFF8B5CF6),
        title: '一起听',
        subtitle: '和朋友实时同步听歌',
        route: '/together',
      ),
    ];

    return GlassCard(
      intensity: GlassIntensity.light,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 4),
          for (final entry in entries)
            _ActionTile(
              icon: entry.icon,
              accent: entry.color,
              title: entry.title,
              subtitle: entry.subtitle,
              onTap: () {
                HapticFeedback.lightImpact();
                context.push(entry.route);
              },
            ),
        ],
      ),
    );
  }

  /// 我的歌单分区：标题行（导入 / 新建入口）+ 歌单列表 + 空态提示。
  Widget _buildPlaylistSection(
    BuildContext context,
    WidgetRef ref,
    NoraThemeTokens tokens,
    List<LibraryPlaylist> playlists,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                '我的歌单',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: tokens.colors.textPrimary,
                ),
              ),
            ),
            // 导入外部歌单:与分区标题平齐的幽灵按钮
            _HeaderChipButton(
              icon: Icons.upload_rounded,
              label: '导入外部歌单',
              onTap: () {
                HapticFeedback.lightImpact();
                context.push('/library/playlists/import');
              },
            ),
            // 新建歌单:实心强调色小圆钮
            _NewPlaylistButton(
              onTap: () => showCreatePlaylistDialog(context, ref),
            ),
          ],
        ),
        const SizedBox(height: 10),
        PlaylistGroupCard(
          children: [
            for (var index = 0; index < playlists.length; index++)
              AnimatedListItem(
                index: index,
                staggerDelay: const Duration(milliseconds: 50),
                child: PlaylistRow(
                  playlist: playlists[index],
                  grouped: true,
                  onTap: () => context.push(
                    '/library/playlists/${Uri.encodeComponent(playlists[index].id)}',
                  ),
                  onMore: () =>
                      _showPlaylistActions(context, ref, playlists[index]),
                ),
              ),
          ],
        ),
        if (playlists.isEmpty)
          const InlineEmpty(
            icon: Icons.queue_music_outlined,
            title: '还没有歌单',
            description: '点上方「导入外部歌单」从平台导入,或点「+」新建本地歌单。',
          ),
      ],
    );
  }

  /// 歌单行右侧「⋮」菜单:查看 / 删除。
  Future<void> _showPlaylistActions(
    BuildContext context,
    WidgetRef ref,
    LibraryPlaylist playlist,
  ) async {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    await showNoraSheet(
      context,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListTile(
            leading: Icon(
              Icons.playlist_play,
              color: tokens.colors.textPrimary,
            ),
            title: Text(
              playlist.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            subtitle: Text(
              '${playlist.tracks.length} 首 · ${playlist.originLabel}',
            ),
          ),
          const Divider(height: 1),
          ListTile(
            leading: Icon(Icons.queue_music, color: tokens.colors.textPrimary),
            title: const Text('查看歌单'),
            onTap: () {
              Navigator.of(context, rootNavigator: true).pop();
              context.push(
                '/library/playlists/${Uri.encodeComponent(playlist.id)}',
              );
            },
          ),
          ListTile(
            leading: Icon(Icons.delete_outline, color: tokens.colors.danger),
            title: Text('删除歌单', style: TextStyle(color: tokens.colors.danger)),
            onTap: () async {
              Navigator.of(context, rootNavigator: true).pop();
              final ok = await showDialog<bool>(
                context: context,
                builder: (dialogContext) => AlertDialog(
                  title: const Text('删除歌单？'),
                  content: Text('将删除「${playlist.title}」，不会影响收藏和播放历史。'),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(dialogContext, false),
                      child: const Text('取消'),
                    ),
                    FilledButton(
                      onPressed: () => Navigator.pop(dialogContext, true),
                      child: const Text('删除'),
                    ),
                  ],
                ),
              );
              if (ok == true) {
                ref.read(libraryProvider.notifier).removePlaylist(playlist.id);
              }
            },
          ),
        ],
      ),
    );
  }
}

/// 可按压的圆形图标按钮：按下时轻微缩放反馈。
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

/// _PressableIcon 的 State：维护按下 / 抬起的缩放动画。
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
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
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
                ? tokens.colors.surfaceVariant.withValues(alpha: 0.8)
                : tokens.colors.surfaceVariant.withValues(alpha: 0.5),
            shape: BoxShape.circle,
            border: isDark
                ? Border.all(
                    color: tokens.colors.hairline.withValues(alpha: 0.3),
                    width: 1,
                  )
                : null,
          ),
          child: Icon(
            widget.icon,
            size: 22,
            color: tokens.colors.textPrimary,
          ),
        ),
      ),
    );
  }
}

/// 分区标题旁的幽灵 chip 按钮:细边框 + 图标 + 文字。
class _HeaderChipButton extends StatelessWidget {
  const _HeaderChipButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: tokens.colors.hairline.withValues(alpha: isDark ? 0.6 : 1),
            width: 0.8,
          ),
          color: tokens.colors.surfaceVariant.withValues(alpha: 0.35),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: tokens.colors.textSecondary),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: tokens.colors.textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 新建歌单的实心强调色圆钮。
class _NewPlaylistButton extends StatefulWidget {
  const _NewPlaylistButton({required this.onTap});

  final VoidCallback onTap;

  @override
  State<_NewPlaylistButton> createState() => _NewPlaylistButtonState();
}

/// _NewPlaylistButton 的 State：按下缩小、抬起回弹，并触发轻震动。
class _NewPlaylistButtonState extends State<_NewPlaylistButton>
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
    _scaleAnimation = Tween<double>(begin: 1.0, end: 0.88).animate(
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
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;

    return GestureDetector(
      onTapDown: (_) => _controller.forward(),
      onTapUp: (_) => _controller.reverse(),
      onTapCancel: () => _controller.reverse(),
      onTap: () {
        HapticFeedback.lightImpact();
        widget.onTap();
      },
      child: ScaleTransition(
        scale: _scaleAnimation,
        child: Container(
          width: 30,
          height: 30,
          margin: const EdgeInsets.only(left: 8),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [tokens.colors.accent, tokens.colors.accent],
            ),
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: tokens.colors.accent.withValues(alpha: 0.35),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: const Icon(Icons.add, size: 17, color: Colors.white),
        ),
      ),
    );
  }
}

/// 音乐库分区的通用列表行：淡彩图标盒 + 标题 + 副标题 + 箭头。
class _ActionTile extends StatefulWidget {
  const _ActionTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.accent,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  /// 图标盒的淡彩色相;为 null 时使用中性底色。
  final Color? accent;

  @override
  State<_ActionTile> createState() => _ActionTileState();
}

/// _ActionTile 的 State：按下时轻微缩放以提供触觉外的视觉反馈。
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
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final accent = widget.accent;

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
                color: tokens.colors.surfaceVariant.withValues(alpha: 0.3),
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
                  color: accent != null
                      ? accent.withValues(alpha: 0.12)
                      : tokens.colors.surfaceVariant.withValues(alpha: 0.5),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  widget.icon,
                  size: 20,
                  color: accent ?? tokens.colors.textPrimary,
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
                        color: tokens.colors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      widget.subtitle,
                      style: TextStyle(
                        fontSize: 12,
                        color: tokens.colors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.arrow_forward_ios,
                size: 14,
                color: tokens.colors.textSecondary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
