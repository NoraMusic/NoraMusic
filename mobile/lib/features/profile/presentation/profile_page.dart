import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/designsystem/nora_backdrop.dart';
import 'package:noramusic/designsystem/nora_buttons.dart';
import 'package:noramusic/designsystem/nora_sheet.dart';
import 'package:noramusic/designsystem/skeleton/nora_skeleton.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';
import 'package:noramusic/theme/tokens/profile_tokens.dart';
import 'package:noramusic/designsystem/animations/animated_list_item.dart';
import 'package:noramusic/features/library/application/library_persistence.dart';
import 'package:noramusic/features/library/application/listening_history.dart';
import 'package:noramusic/features/library/application/offline_library.dart';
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
class ProfilePage extends ConsumerWidget {
  /// 创建个人中心页。
  const ProfilePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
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
                child: NoraSkeletonTransition(
                  loading: state is PageLoading<void>,
                  skeleton: const _ProfileSkeleton(),
                  child: switch (state) {
                    PageError(message: final message) => Center(
                      child: Text(message),
                    ),
                    _ => const _ProfileContent(),
                  },
                ),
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

class _ProfileSkeleton extends StatelessWidget {
  const _ProfileSkeleton();

  @override
  Widget build(BuildContext context) {
    final t = NoraThemeTokens.of(context);
    return ListView(
      padding: t.space.contentPadding,
      children: [
        NoraSkeletonGroup(
          child: Column(
            spacing: t.space.md,
            children: [
              const SettingsListSkeleton(
                rowCount: 1,
                leadingSize: NoraProfileTokens.avatarSize,
                circle: true,
                padding: EdgeInsets.zero,
              ),
              for (var row = 0; row < 2; row++)
                Row(
                  spacing: t.space.md,
                  children: [
                    for (var col = 0; col < 2; col++)
                      Expanded(
                        child: NoraSkeletonBox(
                          height: NoraProfileTokens.shortcutHeight,
                          borderRadius: t.shape.rLg,
                        ),
                      ),
                  ],
                ),
              const SettingsListSkeleton(padding: EdgeInsets.zero),
            ],
          ),
        ),
      ],
    );
  }
}

/// 个人中心正文：监听云仓库变化，依次展示各分区。
class _ProfileContent extends ConsumerWidget {
  /// 创建正文。
  const _ProfileContent();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cloud = ref.watch(cloudRepositoryProvider);
    return ListenableBuilder(
      listenable: cloud,
      builder: (context, _) => _buildContent(context, ref, cloud),
    );
  }

  Widget _buildContent(
    BuildContext context,
    WidgetRef ref,
    CloudRepository cloud,
  ) {
    final tokens = NoraTokens.of(context);
    final (favorites, recentCount) = ref.watch(
      playerProvider.select(
        (player) => (player.favorites.length, player.recentTracks.length),
      ),
    );
    final (offlineCount, loadingOfflineCount) = ref.watch(
      offlineInventoryProvider.select(
        (inventory) => (
          inventory.value?.length,
          inventory.isLoading && !inventory.hasValue,
        ),
      ),
    );
    final listening = ref.watch(
      listeningHistoryProvider.select((entries) {
        final milliseconds = entries.fold(
          0,
          (sum, entry) => sum + entry.milliseconds,
        );
        return milliseconds > 0 ? listeningDuration(milliseconds) : null;
      }),
    );
    ref.watch(libraryProvider);
    final playlists = ref.watch(libraryProvider.notifier).playlists;
    final account = cloud.loggedIn ? cloud.account : null;
    final email = account?['email'];
    final accountName = email is String ? email.split('@').first.trim() : '';

    return ListView(
      padding: EdgeInsets.fromLTRB(
        tokens.space.xl,
        tokens.space.sm,
        tokens.space.xl,
        math.max(120.0, MediaQuery.paddingOf(context).bottom + tokens.space.lg),
      ),
      children: [
        _buildProfileRow(
          context,
          tokens,
          name: accountName.isEmpty ? 'Nora User' : accountName,
          badge: cloud.loggedIn ? '会员' : '访客',
          status: listening != null
              ? '累计收听 $listening'
              : cloud.loggedIn
              ? '已登录'
              : '本地听歌',
        ),
        SizedBox(height: tokens.space.lg),
        AnimatedListItem(
          index: 1,
          child: _buildShortcuts(
            context,
            tokens,
            favorites: favorites,
            recentCount: recentCount,
            offlineCount: offlineCount,
            loadingOfflineCount: loadingOfflineCount,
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

  Widget _buildProfileRow(
    BuildContext context,
    NoraTokens tokens, {
    required String name,
    required String badge,
    required String status,
  }) {
    final colors = tokens.colors;
    return Row(
      children: [
        Expanded(
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              borderRadius: tokens.shape.rPill,
              onTap: () {
                HapticFeedback.lightImpact();
                context.push('/account');
              },
              child: Row(
                spacing: tokens.space.md,
                children: [
                  Container(
                    width: NoraProfileTokens.avatarSize,
                    height: NoraProfileTokens.avatarSize,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          Color.alphaBlend(
                            colors.textOnAccent.withValues(alpha: 0.20),
                            colors.accent,
                          ),
                          colors.accentPress,
                        ],
                      ),
                      shape: BoxShape.circle,
                      border: Border.all(color: colors.surface, width: 1.5),
                      boxShadow: [
                        BoxShadow(
                          color: colors.accent.withValues(alpha: 0.13),
                          blurRadius: 10,
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),
                    child: ExcludeSemantics(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          String.fromCharCode(name.runes.first).toUpperCase(),
                          style: tokens.typo.heading.copyWith(
                            color: colors.textOnAccent,
                            fontSize: 20,
                          ),
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      spacing: tokens.space.xs,
                      children: [
                        Row(
                          spacing: tokens.space.xs,
                          children: [
                            Flexible(
                              child: Text(
                                name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: tokens.typo.title
                                    .merge(NoraProfileTokens.nameStyle)
                                    .copyWith(color: colors.textPrimary),
                              ),
                            ),
                            DecoratedBox(
                              decoration: BoxDecoration(
                                color: colors.accentSubtle,
                                borderRadius: tokens.shape.rXs,
                              ),
                              child: Padding(
                                padding: EdgeInsets.symmetric(
                                  horizontal: tokens.space.xs,
                                  vertical: tokens.space.xxs,
                                ),
                                child: Text(
                                  badge,
                                  style: tokens.typo.label
                                      .merge(NoraProfileTokens.badgeStyle)
                                      .copyWith(
                                        color:
                                            tokens.brightness == Brightness.dark
                                            ? colors.accent
                                            : colors.accentPress,
                                      ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        Text(
                          status,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: tokens.typo.caption
                              .merge(NoraProfileTokens.captionStyle)
                              .copyWith(color: colors.textSecondary),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        SizedBox(width: tokens.space.sm),
        _PressableIcon(
          icon: Icons.download_outlined,
          label: '下载管理',
          onTap: () => context.push('/library/downloads'),
        ),
        SizedBox(width: tokens.space.sm),
        _PressableIcon(
          icon: Icons.settings_outlined,
          label: '设置',
          onTap: () => context.push('/settings'),
        ),
      ],
    );
  }

  Widget _buildShortcuts(
    BuildContext context,
    NoraTokens tokens, {
    required int favorites,
    required int recentCount,
    required int? offlineCount,
    required bool loadingOfflineCount,
  }) {
    void open(String route) {
      HapticFeedback.lightImpact();
      context.push(route);
    }

    final dark = tokens.brightness == Brightness.dark;
    final gap = tokens.space.md;
    return Column(
      spacing: gap,
      children: [
        Row(
          spacing: gap,
          children: [
            Expanded(
              child: _ShortcutCard(
                icon: Icons.favorite_rounded,
                color: tokens.colors.accent,
                title: '我的收藏',
                subtitle: '$favorites 首',
                onTap: () => open('/library/favorites'),
              ),
            ),
            Expanded(
              child: _ShortcutCard(
                icon: Icons.history_rounded,
                color: dark
                    ? NoraProfileTokens.recentDark
                    : NoraProfileTokens.recentLight,
                title: '最近播放',
                subtitle: '$recentCount 首',
                onTap: () => open('/library/recent'),
              ),
            ),
          ],
        ),
        Row(
          spacing: gap,
          children: [
            Expanded(
              child: _ShortcutCard(
                icon: Icons.offline_bolt_rounded,
                color: tokens.colors.success,
                title: '离线与本地',
                subtitle: offlineCount == null ? '下载与缓存' : '$offlineCount 首离线',
                loadingSubtitle: loadingOfflineCount,
                onTap: () => open('/library/offline'),
              ),
            ),
            Expanded(
              child: _ShortcutCard(
                icon: Icons.group_rounded,
                color: dark
                    ? NoraProfileTokens.togetherDark
                    : NoraProfileTokens.togetherLight,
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
        // 标题和歌单数量，右侧为导入与新建入口。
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
                builder: (dialogContext) => NoraGlassDialog(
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

/// 液态玻璃圆形图标按钮：内含软体按压形变。
class _PressableIcon extends StatelessWidget {
  const _PressableIcon({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraTokens.of(context);
    return NoraGlassIconButton(
      icon: icon,
      size: 42,
      minTapSize: tokens.heights.touchTarget,
      iconSize: 21,
      tint: tokens.colors.surface,
      tooltip: label,
      semanticLabel: label,
      onTap: onTap,
    );
  }
}

/// 分区标题旁的液态玻璃胶囊按钮：图标 + 文字。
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
    return NoraGlassPillButton(
      icon: icon,
      iconSize: 14,
      label: label,
      height: 32,
      lite: true,
      enableBlur: false,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      textStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
      onTap: onTap,
    );
  }
}

/// 新建歌单的红宝石液态玻璃圆钮。
class _NewPlaylistButton extends StatelessWidget {
  const _NewPlaylistButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 8),
      child: NoraGlassIconButton(
        icon: Icons.add_rounded,
        size: 32,
        minTapSize: 32,
        iconSize: 18,
        primary: true,
        semanticLabel: '新建歌单',
        onTap: onTap,
      ),
    );
  }
}

/// 同一尺寸、间距和形态的横向快捷入口。
class _ShortcutCard extends StatelessWidget {
  const _ShortcutCard({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.loadingSubtitle = false,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final bool loadingSubtitle;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraTokens.of(context);
    final colors = tokens.colors;
    final radius = tokens.shape.rLg;
    return SizedBox(
      height: NoraProfileTokens.shortcutHeight,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: radius,
          boxShadow: tokens.elevation.raised,
        ),
        child: Material(
          color: colors.surface,
          borderRadius: radius,
          child: InkWell(
            borderRadius: radius,
            onTap: onTap,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final compact = constraints.maxWidth < 148;
                final inset = compact ? tokens.space.sm : tokens.space.md;
                final iconSize = compact
                    ? NoraProfileTokens.compactShortcutIconSize
                    : NoraProfileTokens.shortcutIconSize;
                return Padding(
                  padding: EdgeInsets.symmetric(horizontal: inset),
                  child: Row(
                    spacing: tokens.space.sm,
                    children: [
                      Container(
                        width: iconSize,
                        height: iconSize,
                        decoration: BoxDecoration(
                          color: color.withValues(alpha: 0.13),
                          borderRadius: BorderRadius.circular(tokens.space.md),
                        ),
                        child: Icon(
                          icon,
                          size: tokens.heights.iconMd,
                          color: color,
                        ),
                      ),
                      Expanded(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: AlignmentDirectional.centerStart,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            spacing: tokens.space.xs,
                            children: [
                              Text(
                                title,
                                style: tokens.typo.bodyStrong.copyWith(
                                  color: colors.textPrimary,
                                ),
                              ),
                              NoraSkeletonTransition(
                                loading: loadingSubtitle,
                                skeleton: NoraSkeletonGroup(
                                  label: '加载离线歌曲数量',
                                  child: NoraSkeletonBox(
                                    width: tokens.space.huge,
                                    height: tokens.space.sm,
                                    borderRadius: tokens.shape.rPill,
                                  ),
                                ),
                                child: Text(
                                  subtitle,
                                  style: tokens.typo.caption
                                      .merge(NoraProfileTokens.captionStyle)
                                      .copyWith(color: colors.textSecondary),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
