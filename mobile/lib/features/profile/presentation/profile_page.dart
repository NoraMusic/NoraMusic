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
import 'package:noramusic/designsystem/source_chip.dart';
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

/// 「我的」聚合账号入口、乐库资产、最近常听和用户歌单。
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
          final horizontalInsets = NoraFloatingHeader.contentInsetsOf(
            context,
            viewportWidth: constraints.maxWidth,
          );
          final topInset = MediaQuery.paddingOf(context).top + tokens.space.sm;
          final contentPadding = horizontalInsets.copyWith(
            top: topInset,
            bottom: MediaQuery.paddingOf(context).bottom + tokens.space.lg,
          );
          return NoraSkeletonTransition(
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
                viewportWidth: constraints.maxWidth,
              ),
            },
          );
        },
      ),
    );
  }
}

/// 轻量化一体头部：左侧为账号头像、昵称、听歌时长与云同步状态，右侧为「一起听」胶囊与设置按钮。
class _ProfileTopHeader extends ConsumerWidget {
  const _ProfileTopHeader();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = NoraThemeTokens.of(context);
    final home = NoraHomeTokens.of(context);
    final colors = tokens.colors;
    final space = tokens.space;
    final dark = tokens.brightness == Brightness.dark;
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
        const avatarSize = 44.0;

        return Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          spacing: space.sm,
          children: [
            Expanded(
              child: Material(
                type: MaterialType.transparency,
                child: InkWell(
                  borderRadius: home.innerRadius,
                  onTap: () => _openProfileRoute(context, '/account'),
                  child: Padding(
                    padding: EdgeInsets.symmetric(vertical: space.xxs),
                    child: Row(
                      spacing: space.md,
                      children: [
                        SizedBox.square(
                          dimension: avatarSize,
                          child: Stack(
                            clipBehavior: Clip.none,
                            children: [
                              ExcludeSemantics(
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
                                            size: 22,
                                            color: colors.accent,
                                            applyTextScaling: false,
                                          )
                                        : Padding(
                                            padding: EdgeInsets.all(space.xs),
                                            child: FittedBox(
                                              fit: BoxFit.scaleDown,
                                              child: Text(
                                                name.characters.first
                                                    .toUpperCase(),
                                                style: tokens.typo.bodyStrong
                                                    .copyWith(
                                                      color: colors.accent,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                    ),
                                              ),
                                            ),
                                          ),
                                  ),
                                ),
                              ),
                              PositionedDirectional(
                                bottom: -1,
                                end: -1,
                                child: Tooltip(
                                  message: cloud.loggedIn
                                      ? '云同步已开启'
                                      : '未登录云同步',
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                      color: colors.surface,
                                      shape: BoxShape.circle,
                                      border: Border.fromBorderSide(
                                        home.cardBorder,
                                      ),
                                    ),
                                    child: SizedBox.square(
                                      dimension: 17,
                                      child: Center(
                                        child: Icon(
                                          cloud.loggedIn
                                              ? Icons.cloud_done_outlined
                                              : Icons.cloud_off_outlined,
                                          size: 11,
                                          color: cloud.loggedIn
                                              ? colors.success
                                              : colors.textTertiary,
                                          applyTextScaling: false,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        Expanded(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Flexible(
                                    child: Text(
                                      name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: tokens.typo.heading.copyWith(
                                        fontSize: 16,
                                        height: 1.25,
                                        color: colors.textPrimary,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                  SizedBox(width: space.xxs),
                                  Icon(
                                    Icons.chevron_right_rounded,
                                    size: tokens.heights.iconSm,
                                    color: colors.textTertiary,
                                    applyTextScaling: false,
                                  ),
                                ],
                              ),
                              SizedBox(height: space.xxs),
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.headphones_rounded,
                                    size: 11.5,
                                    color: colors.textTertiary,
                                    applyTextScaling: false,
                                  ),
                                  SizedBox(width: space.xs),
                                  Flexible(
                                    child: Text(
                                      cloud.loggedIn
                                          ? '$listening · 已同步'
                                          : listening,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: tokens.typo.label.copyWith(
                                        color: colors.textSecondary,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              spacing: space.sm,
              children: [
                Semantics(
                  button: true,
                  label: '一起听',
                  child: Material(
                    color: colors.surface,
                    shape: StadiumBorder(side: home.cardBorder),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () => _openProfileRoute(context, '/together'),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 36),
                        child: Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: space.md,
                            vertical: space.xs + 2,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            spacing: space.xs + 2,
                            children: [
                              ExcludeSemantics(
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    color: colors.accent,
                                    shape: BoxShape.circle,
                                  ),
                                  child: const SizedBox.square(dimension: 7),
                                ),
                              ),
                              Text(
                                '一起听',
                                style: tokens.typo.label.copyWith(
                                  fontSize: 12,
                                  color: colors.textPrimary,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                Semantics(
                  button: true,
                  label: '设置',
                  child: Tooltip(
                    message: '设置',
                    child: Material(
                      color: colors.surface,
                      shape: CircleBorder(side: home.cardBorder),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: () => _openProfileRoute(context, '/settings'),
                        child: SizedBox.square(
                          dimension: 36,
                          child: Center(
                            child: Icon(
                              Icons.settings_outlined,
                              size: 18,
                              color: colors.textPrimary,
                              applyTextScaling: false,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        );
      },
    );
  }
}

class _ProfileContent extends ConsumerStatefulWidget {
  const _ProfileContent({required this.padding, required this.viewportWidth});

  final EdgeInsets padding;
  final double viewportWidth;

  @override
  ConsumerState<_ProfileContent> createState() => _ProfileContentState();
}

class _ProfileContentState extends ConsumerState<_ProfileContent> {
  bool _playlistGrid = false;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraThemeTokens.of(context);
    final home = NoraHomeTokens.of(context);
    ref.watch(libraryProvider);
    final playlists = ref.read(libraryProvider.notifier).playlists;
    final horizontalPadding = EdgeInsets.only(
      left: widget.padding.left,
      right: widget.padding.right,
    );
    final contentWidth = math.max(
      0.0,
      widget.viewportWidth - widget.padding.left - widget.padding.right,
    );
    final gridItemWidth = math.max(0.0, (contentWidth - home.gridGap) / 2);
    final gridCardPad = tokens.space.sm + 2;
    final gridCoverSize = math.max(0.0, gridItemWidth - 2 * gridCardPad);
    final gridMainAxisExtent =
        gridCardPad * 2 +
        gridCoverSize +
        tokens.space.sm +
        _lineHeight(context, tokens.typo.bodyStrong) +
        tokens.space.xxs +
        _lineHeight(context, tokens.typo.caption) +
        6;

    return CustomScrollView(
      key: const PageStorageKey('profile-scroll'),
      slivers: [
        SliverPadding(
          padding: horizontalPadding.copyWith(top: widget.padding.top),
          sliver: SliverList.list(
            children: [
              const _ProfileTopHeader(),
              SizedBox(height: tokens.space.md + 2),
              const _PersistenceError(),
              const _LibraryAssetRow(),
            ],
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
                  _PlaylistHeading(
                    count: playlists.length,
                    gridView: _playlistGrid,
                    onToggleView: () {
                      HapticFeedback.selectionClick();
                      setState(() => _playlistGrid = !_playlistGrid);
                    },
                  ),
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
              if (playlists.isNotEmpty && !_playlistGrid)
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
              if (playlists.isNotEmpty && _playlistGrid)
                SliverGrid.builder(
                  itemCount: playlists.length,
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    mainAxisSpacing: home.gridGap,
                    crossAxisSpacing: home.gridGap,
                    mainAxisExtent: gridMainAxisExtent,
                  ),
                  itemBuilder: (context, index) {
                    final playlist = playlists[index];
                    return _PlaylistGridCard(
                      key: ValueKey('playlist-grid-${playlist.id}'),
                      playlist: playlist,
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
    return ListView(
      padding: padding,
      children: [
        NoraSkeletonGroup(
          child: Column(
            spacing: home.gridGap,
            children: [
              NoraSkeletonBox(height: 48, borderRadius: home.pillRadius),
              Row(
                spacing: tokens.space.sm + 2,
                children: [
                  for (var index = 0; index < 3; index++)
                    Expanded(
                      child: NoraSkeletonBox(
                        height: 104,
                        borderRadius: home.cardRadius,
                      ),
                    ),
                ],
              ),
              NoraSkeletonBox(height: 132, borderRadius: home.innerRadius),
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
