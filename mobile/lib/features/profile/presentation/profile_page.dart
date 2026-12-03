import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/data/cloud/cloud_repository.dart';
import 'package:noramusic/designsystem/animations/nora_hero.dart';
import 'package:noramusic/designsystem/cover_image.dart';
import 'package:noramusic/designsystem/glass/glass_bottom_bar.dart';
import 'package:noramusic/designsystem/glass/nora_floating_chrome.dart';
import 'package:noramusic/designsystem/nora_sheet.dart';
import 'package:noramusic/designsystem/skeleton/nora_skeleton.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/features/catalog/presentation/catalog_artwork.dart';
import 'package:noramusic/features/library/application/library_persistence.dart';
import 'package:noramusic/features/library/application/listening_history.dart';
import 'package:noramusic/features/library/application/offline_library.dart';
import 'package:noramusic/features/library/presentation/library_page.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';
import 'package:noramusic/features/shared/presentation/page_state.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

part 'profile_library_sections.dart';

/// 个人中心页状态由账号和乐库 provider 分别维护。
class ProfileNotifier extends Notifier<PageState<void>> {
  @override
  PageState<void> build() => const PageContent(null);
}

final profileProvider = NotifierProvider<ProfileNotifier, PageState<void>>(
  ProfileNotifier.new,
);

/// 「我的」聚合账号入口、乐库和用户歌单。
class ProfilePage extends ConsumerWidget {
  const ProfilePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = NoraThemeTokens.of(context);
    final state = ref.watch(profileProvider);

    return Scaffold(
      key: const ValueKey('route-profile'),
      backgroundColor: tokens.colors.canvas,
      body: LayoutBuilder(
        builder: (context, constraints) {
          final contentPadding =
              NoraFloatingHeader.contentInsetsOf(
                context,
                viewportWidth: constraints.maxWidth,
              ).copyWith(
                top: NoraFloatingHeader.contentTopInset(context),
                bottom: MediaQuery.paddingOf(context).bottom + tokens.space.lg,
              );
          return NoraFloatingHeader(
            leading: const _AccountCapsule(),
            actions: [
              NoraFloatingHeaderAction(
                icon: Icons.settings_outlined,
                tooltip: '设置',
                onPressed: () => _openProfileRoute(context, '/settings'),
              ),
            ],
            body: NoraSkeletonTransition(
              loading: state is PageLoading<void>,
              skeleton: _ProfileSkeleton(padding: contentPadding),
              child: switch (state) {
                PageError(message: final message) => Padding(
                  padding: contentPadding,
                  child: Center(
                    child: Text(message, textAlign: TextAlign.center),
                  ),
                ),
                _ => _ProfileContent(
                  padding: contentPadding.copyWith(bottom: 0),
                ),
              },
            ),
          );
        },
      ),
    );
  }
}

class _AccountCapsule extends ConsumerWidget {
  const _AccountCapsule();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = NoraThemeTokens.of(context);
    final colors = tokens.colors;
    final textScaler = NoraFloatingHeader.leadingTextScalerOf(context);
    final cloud = ref.watch(cloudRepositoryProvider);
    final listening = ref.watch(
      listeningHistoryProvider.select(
        (entries) => listeningDuration(
          entries.fold(0, (sum, entry) => sum + entry.milliseconds),
        ),
      ),
    );
    return ListenableBuilder(
      listenable: cloud,
      builder: (context, _) {
        final account = cloud.loggedIn ? cloud.account : null;
        final email = account?['email'];
        final nickname = email is String ? email.split('@').first.trim() : '';
        final name = nickname.isEmpty ? 'Nora User' : nickname;
        final isNumericOrDefault =
            nickname.isEmpty || RegExp(r'^\d+$').hasMatch(nickname);
        final dark = tokens.brightness == Brightness.dark;
        return Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: tokens.shape.rPill,
            onTap: () => _openProfileRoute(context, '/account'),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final compact =
                    constraints.maxWidth < 2 * tokens.heights.rowComfortable;
                final space = tokens.space;
                final avatarSize = compact ? space.xxl : space.huge;
                return Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: compact ? space.sm : space.md,
                  ),
                  child: Row(
                    spacing: compact ? space.xs : space.sm,
                    children: [
                      ExcludeSemantics(
                        child: SizedBox.square(
                          dimension: avatarSize,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [
                                  colors.accent.withValues(
                                    alpha: dark ? 0.34 : 0.18,
                                  ),
                                  colors.surfaceVariant,
                                ],
                              ),
                              border: Border.all(
                                color: colors.accent.withValues(
                                  alpha: dark ? 0.38 : 0.22,
                                ),
                                width: 1,
                              ),
                            ),
                            child: Center(
                              child: isNumericOrDefault
                                  ? Icon(
                                      Icons.person_rounded,
                                      size: avatarSize * 0.58,
                                      color: colors.accent,
                                      applyTextScaling: false,
                                    )
                                  : Padding(
                                      padding: EdgeInsets.all(space.xs),
                                      child: FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: Text(
                                          name.characters.first.toUpperCase(),
                                          style: tokens.typo.bodyStrong
                                              .copyWith(
                                                color: colors.accent,
                                                fontWeight: FontWeight.w700,
                                              ),
                                        ),
                                      ),
                                    ),
                            ),
                          ),
                        ),
                      ),
                      Expanded(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textScaler: textScaler,
                              style: tokens.typo.bodyStrong.copyWith(
                                color: colors.textPrimary,
                              ),
                            ),
                            Text(
                              '累计收听 $listening',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textScaler: textScaler,
                              style: tokens.typo.label.copyWith(
                                color: colors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (!compact)
                        Text(
                          cloud.loggedIn ? '云同步' : '账号',
                          maxLines: 1,
                          textScaler: textScaler,
                          style: tokens.typo.label.copyWith(
                            color: colors.textTertiary,
                          ),
                        ),
                      Icon(
                        Icons.chevron_right_rounded,
                        size: tokens.heights.iconSm,
                        color: colors.textTertiary,
                        applyTextScaling: false,
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        );
      },
    );
  }
}

class _ProfileContent extends ConsumerWidget {
  const _ProfileContent({required this.padding});

  final EdgeInsets padding;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = NoraThemeTokens.of(context);
    final home = NoraHomeTokens.of(context);
    ref.watch(libraryProvider);
    final playlists = ref.read(libraryProvider.notifier).playlists;
    final horizontalPadding = EdgeInsets.only(
      left: padding.left,
      right: padding.right,
    );
    return CustomScrollView(
      key: const PageStorageKey('profile-scroll'),
      slivers: [
        SliverPadding(
          padding: horizontalPadding.copyWith(top: padding.top),
          sliver: SliverList.list(
            children: const [_PersistenceError(), _LibraryBento()],
          ),
        ),
        SliverToBoxAdapter(child: SizedBox(height: home.sectionGap)),
        SliverToBoxAdapter(
          child: _RecentTracks(horizontalPadding: horizontalPadding),
        ),
        SliverToBoxAdapter(child: SizedBox(height: home.sectionGap)),
        SliverPadding(
          padding: horizontalPadding,
          sliver: SliverMainAxisGroup(
            slivers: [
              SliverList.list(
                children: [
                  _PlaylistHeading(count: playlists.length),
                  SizedBox(height: home.sectionTitleGap),
                  if (playlists.isEmpty)
                    Padding(
                      padding: EdgeInsets.symmetric(vertical: tokens.space.lg),
                      child: Text(
                        '还没有歌单',
                        textAlign: TextAlign.center,
                        style: tokens.typo.caption.copyWith(
                          color: tokens.colors.textSecondary,
                        ),
                      ),
                    ),
                ],
              ),
              SliverList.builder(
                itemCount: playlists.length,
                itemBuilder: (context, index) {
                  final playlist = playlists[index];
                  return _PlaylistRow(
                    key: ValueKey('playlist-${playlist.id}'),
                    playlist: playlist,
                    first: index == 0,
                    last: index == playlists.length - 1,
                  );
                },
              ),
            ],
          ),
        ),
        const NoraFloatingDockSpacer(),
      ],
    );
  }
}

class _PersistenceError extends ConsumerWidget {
  const _PersistenceError();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final persistence = ref.read(libraryPersistenceProvider);
    return ValueListenableBuilder<String?>(
      valueListenable: persistence.error,
      builder: (context, error, _) => error == null
          ? const SizedBox.shrink()
          : ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(error),
              trailing: TextButton(
                onPressed: () async {
                  try {
                    await persistence.retry();
                  } catch (_) {
                    // The persistence service updates the visible error.
                  }
                },
                child: const Text('重试'),
              ),
            ),
    );
  }
}

class _ProfileSkeleton extends StatelessWidget {
  const _ProfileSkeleton({required this.padding});

  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraThemeTokens.of(context);
    final home = NoraHomeTokens.of(context);
    final rowHeight = tokens.heights.rowComfortable;
    return ListView(
      padding: padding,
      children: [
        NoraSkeletonGroup(
          child: Column(
            spacing: home.gridGap,
            children: [
              Row(
                spacing: home.gridGap,
                children: [
                  Expanded(
                    child: NoraSkeletonBox(
                      height: 2 * rowHeight + home.gridGap,
                      borderRadius: home.cardRadius,
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: home.gridGap,
                      children: [
                        for (var index = 0; index < 2; index++)
                          NoraSkeletonBox(
                            height: rowHeight,
                            borderRadius: home.cardRadius,
                          ),
                      ],
                    ),
                  ),
                ],
              ),
              NoraSkeletonBox(
                height: tokens.heights.rowCompact,
                borderRadius: home.cardRadius,
              ),
              const SettingsListSkeleton(padding: EdgeInsets.zero),
            ],
          ),
        ),
      ],
    );
  }
}

double _lineHeight(BuildContext context, TextStyle style) =>
    MediaQuery.textScalerOf(context).scale(style.fontSize!) *
    (style.height ?? 1.2);

void _openProfileRoute(BuildContext context, String route) {
  HapticFeedback.lightImpact();
  context.push(route);
}
