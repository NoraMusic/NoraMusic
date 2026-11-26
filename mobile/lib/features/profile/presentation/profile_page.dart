import 'dart:math' as math;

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
          bottom: false,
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
                    : SafeArea(
                        top: false,
                        child: ListTile(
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
      // 页边距与顶部间距对齐发现页（xl / sm）。
      padding: EdgeInsets.fromLTRB(
        tokens.space.xl,
        tokens.space.sm,
        tokens.space.xl,
        math.max(120.0, MediaQuery.paddingOf(context).bottom + tokens.space.lg),
      ),
      children: [
        // 顶部：头像 + 用户名 + 会员标签 + 设置按钮合并同行，压缩顶部空白
        FadeTransition(
          opacity: animation,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0, 0.2),
              end: Offset.zero,
            ).animate(animation),
            child: _buildProfileRow(context, tokens),
          ),
        ),
        SizedBox(height: tokens.space.lg),

        // 音乐库 Bento 宫格：2 列高频入口 + 3 列紧凑入口
        AnimatedListItem(
          index: 1,
          child: _buildBento(
            context,
            tokens,
            favorites: player.favorites.length,
            localCount: localCount,
            recentCount: player.recentTracks.length,
          ),
        ),
        SizedBox(height: tokens.space.xxl),

        // 我的歌单
        AnimatedListItem(
          index: 2,
          child: _buildPlaylistSection(context, ref, tokens, playlists),
        ),
      ],
    );
  }

  /// 顶部用户行：头像、用户名、会员标签与右侧设置齿轮同行垂直居中；点击用户区进入账号页。
  Widget _buildProfileRow(BuildContext context, NoraThemeTokens tokens) {
    return Row(
      children: [
        Expanded(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              HapticFeedback.lightImpact();
              context.push('/account');
            },
            child: Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: tokens.colors.accent,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: tokens.colors.accent.withValues(alpha: 0.35),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: const Center(
                    child: Text(
                      'N',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Flexible(
                  child: Text(
                    'Nora User',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w700,
                      color: tokens.colors.textPrimary,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: tokens.colors.accent,
                    borderRadius: BorderRadius.circular(999),
                    boxShadow: [
                      BoxShadow(
                        color: tokens.colors.accent.withValues(alpha: 0.4),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ],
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
        ),
        const SizedBox(width: 12),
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

  /// 音乐库 Bento 宫格：第一行 2 列横向卡片（收藏/最近播放），
  /// 第二行 3 列紧凑垂直卡片（本地/离线/一起听），计数单位统一为「首」。
  Widget _buildBento(
    BuildContext context,
    NoraThemeTokens tokens, {
    required int favorites,
    required int localCount,
    required int recentCount,
  }) {
    void open(String route) {
      HapticFeedback.lightImpact();
      context.push(route);
    }

    const gap = 10.0;
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: _BentoCard(
                icon: Icons.favorite_rounded,
                color: const Color(0xFFEF4444),
                title: '我的收藏',
                subtitle: '$favorites 首',
                onTap: () => open('/library/favorites'),
              ),
            ),
            const SizedBox(width: gap),
            Expanded(
              child: _BentoCard(
                icon: Icons.history_rounded,
                color: const Color(0xFFF97316),
                title: '最近播放',
                subtitle: '$recentCount 首',
                onTap: () => open('/library/recent'),
              ),
            ),
          ],
        ),
        const SizedBox(height: gap),
        Row(
          children: [
            Expanded(
              child: _BentoCard(
                vertical: true,
                icon: Icons.library_music_rounded,
                color: const Color(0xFF0EA5E9),
                title: '本地音乐',
                subtitle: '$localCount 首',
                onTap: () => open('/library/local'),
              ),
            ),
            const SizedBox(width: gap),
            Expanded(
              child: _BentoCard(
                vertical: true,
                icon: Icons.offline_bolt_rounded,
                color: tokens.colors.success,
                title: '离线随身听',
                subtitle: '已缓存',
                onTap: () => open('/library/offline'),
              ),
            ),
            const SizedBox(width: gap),
            Expanded(
              child: _BentoCard(
                vertical: true,
                icon: Icons.group_rounded,
                color: const Color(0xFF8B5CF6),
                title: '一起听',
                subtitle: '同步听',
                onTap: () => open('/together'),
              ),
            ),
          ],
        ),
      ],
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
        // 标题 + 灰色歌单数量；右侧「导入」为次要幽灵按钮，「+」为主操作。
        Row(
          children: [
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Flexible(
                    child: Text(
                      '我的歌单',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: tokens.typo.title.copyWith(
                        fontSize: 20,
                        color: tokens.colors.textPrimary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '${playlists.length}',
                    style: tokens.typo.caption.copyWith(
                      fontWeight: FontWeight.w500,
                      color: tokens.colors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            _HeaderChipButton(
              icon: Icons.download_rounded,
              label: '导入',
              onTap: () {
                HapticFeedback.lightImpact();
                context.push('/library/playlists/import');
              },
            ),
            _NewPlaylistButton(
              onTap: () => showCreatePlaylistDialog(context, ref),
            ),
          ],
        ),
        SizedBox(height: tokens.space.md),
        if (playlists.isNotEmpty)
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
          )
        else
          const InlineEmpty(
            icon: Icons.queue_music_outlined,
            title: '还没有歌单',
            description: '点上方「导入」从平台导入,或点「+」新建本地歌单。',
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
        // 高度与右侧 32px 圆钮一致，避免同一行内高低不齐。
        height: 32,
        padding: const EdgeInsets.symmetric(horizontal: 12),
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
          width: 32,
          height: 32,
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

/// Bento 宫格卡片：淡彩图标底 + 标题 + 计数；[vertical] 为 true 时为紧凑垂直排布。
class _BentoCard extends StatefulWidget {
  const _BentoCard({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.vertical = false,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  /// 是否使用垂直紧凑布局（第二行 3 列）。
  final bool vertical;

  @override
  State<_BentoCard> createState() => _BentoCardState();
}

/// _BentoCard 的 State：按下时轻微缩放反馈。
class _BentoCardState extends State<_BentoCard> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final box = widget.vertical ? 36.0 : 40.0;
    final iconBox = Container(
      width: box,
      height: box,
      decoration: BoxDecoration(
        color: widget.color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Icon(
        widget.icon,
        size: widget.vertical ? 18 : 20,
        color: widget.color,
      ),
    );
    final title = Text(
      widget.title,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontSize: widget.vertical ? 13 : 14,
        fontWeight: FontWeight.w600,
        color: tokens.colors.textPrimary,
      ),
    );
    final subtitle = Text(
      widget.subtitle,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontSize: widget.vertical ? 11 : 12,
        color: tokens.colors.textSecondary,
      ),
    );

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) => setState(() => _pressed = false),
      onTapCancel: () => setState(() => _pressed = false),
      onTap: widget.onTap,
      child: AnimatedScale(
        scale: _pressed ? 0.97 : 1.0,
        duration: const Duration(milliseconds: 100),
        child: GlassCard(
          intensity: GlassIntensity.light,
          borderRadius: tokens.shape.rMd,
          padding: EdgeInsets.zero,
          child: widget.vertical
              ? Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 12,
                  ),
                  child: Column(
                    children: [
                      iconBox,
                      const SizedBox(height: 8),
                      title,
                      const SizedBox(height: 2),
                      subtitle,
                    ],
                  ),
                )
              : Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      iconBox,
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            title,
                            const SizedBox(height: 4),
                            subtitle,
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
        ),
      ),
    );
  }
}
