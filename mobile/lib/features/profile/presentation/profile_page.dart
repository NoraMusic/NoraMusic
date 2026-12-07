import 'dart:math' as math;
import 'dart:ui' show ImageFilter, TileMode;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/data/cloud/cloud_repository.dart';
import 'package:noramusic/designsystem/animations/nora_hero.dart';
import 'package:noramusic/designsystem/cover_image.dart';
import 'package:noramusic/designsystem/glass/glass_bottom_bar.dart';
import 'package:noramusic/designsystem/glass/nora_floating_chrome.dart';
import 'package:noramusic/designsystem/nora_anchored_menu.dart';
import 'package:noramusic/designsystem/nora_sheet.dart';
import 'package:noramusic/designsystem/skeleton/nora_skeleton.dart';
import 'package:noramusic/designsystem/source_chip.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/features/catalog/presentation/catalog_artwork.dart';
import 'package:noramusic/features/library/application/library_persistence.dart';
import 'package:noramusic/features/library/application/listening_history.dart';
import 'package:noramusic/features/library/presentation/library_page.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';
import 'package:noramusic/features/profile/application/user_avatar_provider.dart';
import 'package:noramusic/features/profile/presentation/user_avatar_picker_sheet.dart';
import 'package:noramusic/features/profile/presentation/user_avatar_widget.dart';
import 'package:noramusic/features/shared/presentation/page_state.dart';
import 'package:noramusic/features/together/application/room_hub.dart';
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
    final isDark = tokens.brightness == Brightness.dark;
    final state = ref.watch(profileProvider);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarBrightness: tokens.brightness,
        statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
        systemStatusBarContrastEnforced: false,
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarIconBrightness: isDark
            ? Brightness.light
            : Brightness.dark,
        systemNavigationBarContrastEnforced: false,
      ),
      child: Scaffold(
        key: const ValueKey('route-profile'),
        backgroundColor: tokens.colors.canvas,
        body: LayoutBuilder(
          builder: (context, constraints) {
            final horizontalInsets = NoraFloatingHeader.contentInsetsOf(
              context,
              viewportWidth: constraints.maxWidth,
            );
            final topInset =
                math.max(
                  MediaQuery.paddingOf(context).top,
                  MediaQuery.viewPaddingOf(context).top,
                ) +
                tokens.space.sm;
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
                ),
              },
            );
          },
        ),
      ),
    );
  }
}

/// 顶部「头像氛围光晕」背景：将用户头像高倍高斯模糊并适度提饱和后铺满顶部区域，
/// 底部在 82% 处完全过渡到 100% 不透明页面底色，自然融底且不越界遮挡下方板块。
class _ProfileAmbientHalo extends ConsumerWidget {
  const _ProfileAmbientHalo();

  static const _saturation = 1.38;
  static const _satRed = 0.213 * (1 - _saturation);
  static const _satGreen = 0.715 * (1 - _saturation);
  static const _satBlue = 0.072 * (1 - _saturation);

  static const _colorFilter = ColorFilter.matrix([
    _satRed + _saturation, _satGreen, _satBlue, 0, 0,
    _satRed, _satGreen + _saturation, _satBlue, 0, 0,
    _satRed, _satGreen, _satBlue + _saturation, 0, 0,
    0, 0, 0, 1, 0,
  ]);

  static final _blur = ImageFilter.blur(
    sigmaX: 38,
    sigmaY: 38,
    tileMode: TileMode.clamp,
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = NoraThemeTokens.of(context);
    final isDark = tokens.brightness == Brightness.dark;
    final canvas = tokens.colors.canvas;
    final avatar = ref.watch(userAvatarProvider);

    final Widget sourceLayer;
    if (avatar.isCustom && avatar.customBytes != null) {
      sourceLayer = Opacity(
        opacity: isDark ? 0.34 : 0.26,
        child: ImageFiltered(
          imageFilter: _blur,
          child: ColorFiltered(
            colorFilter: _colorFilter,
            child: Transform.scale(
              scale: 1.24,
              child: Image.memory(
                avatar.customBytes!,
                fit: BoxFit.cover,
                alignment: const Alignment(0, -0.35),
                gaplessPlayback: true,
                filterQuality: FilterQuality.low,
                errorBuilder: (_, _, _) => const SizedBox.shrink(),
              ),
            ),
          ),
        ),
      );
    } else {
      final preset = avatar.resolvedPreset;
      sourceLayer = DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              preset.startColor.withValues(alpha: isDark ? 0.30 : 0.20),
              preset.endColor.withValues(alpha: isDark ? 0.18 : 0.12),
            ],
          ),
        ),
      );
    }

    return ClipRect(
      child: Stack(
        fit: StackFit.expand,
        children: [
          sourceLayer,
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  canvas.withValues(alpha: isDark ? 0.14 : 0.15),
                  canvas.withValues(alpha: isDark ? 0.48 : 0.52),
                  canvas.withValues(alpha: isDark ? 0.86 : 0.88),
                  canvas,
                  canvas,
                ],
                stops: const [0.0, 0.35, 0.65, 0.82, 1.0],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 轻量化一体头部：左侧为 52px 清晰圆头像（细白高光环 + 轻投影）、完整昵称和云端同步副标题，
/// 右侧为轻毛玻璃「一起听」与「设置」。
class _ProfileTopHeader extends ConsumerWidget {
  const _ProfileTopHeader();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = NoraThemeTokens.of(context);
    final home = NoraHomeTokens.of(context);
    final colors = tokens.colors;
    final space = tokens.space;
    final isDark = tokens.brightness == Brightness.dark;
    final blurEnabled = NoraFloatingGlass.blurEnabledOf(context);
    final cloud = ref.watch(cloudRepositoryProvider);
    final inRoom = ref.watch(
      roomHubProvider.select(
        (hub) => hub.currentId != null && hub.sessions.containsKey(hub.currentId),
      ),
    );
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
        final nickname = cloud.displayName;
        final name = nickname.isEmpty ? 'Nora User' : nickname;
        final compactListening = listening.replaceAll(' ', '');
        const avatarSize = 50.0;
        final green = isDark
            ? const Color(0xFF22C55E)
            : const Color(0xFF16A34A);

        return Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          spacing: space.sm,
          children: [
            Semantics(
              button: true,
              label: '更换头像',
              child: Tooltip(
                message: '更换头像',
                child: Material(
                  type: MaterialType.transparency,
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () {
                      HapticFeedback.lightImpact();
                      showUserAvatarPickerSheet(context);
                    },
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(
                              alpha: isDark ? 0.34 : 0.12,
                            ),
                            blurRadius: 12,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Container(
                        width: avatarSize,
                        height: avatarSize,
                        padding: const EdgeInsets.all(2),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: isDark
                              ? Colors.white.withValues(alpha: 0.22)
                              : Colors.white.withValues(alpha: 0.92),
                        ),
                        child: const ExcludeSemantics(
                          child: UserAvatarWidget(
                            size: avatarSize - 4,
                            showBorder: false,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Expanded(
              child: Material(
                type: MaterialType.transparency,
                child: InkWell(
                  borderRadius: home.innerRadius,
                  onTap: () => _openProfileRoute(context, '/account'),
                  child: Padding(
                    padding: EdgeInsets.symmetric(vertical: space.xxs),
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
                                  fontSize: 17,
                                  letterSpacing: -0.3,
                                  height: 1.24,
                                  color: colors.textPrimary,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            const SizedBox(width: 1),
                            Icon(
                              Icons.chevron_right_rounded,
                              size: 16,
                              color: colors.textTertiary,
                              applyTextScaling: false,
                            ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Flexible(
                              child: Text(
                                '$compactListening · ',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: tokens.typo.label.copyWith(
                                  fontSize: 11.5,
                                  letterSpacing: -0.1,
                                  fontWeight: FontWeight.w500,
                                  color: colors.textSecondary,
                                ),
                              ),
                            ),
                            Container(
                              width: 5.5,
                              height: 5.5,
                              decoration: BoxDecoration(
                                color: cloud.loggedIn
                                    ? green
                                    : colors.textTertiary,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 3.5),
                            Text(
                              cloud.loggedIn ? '已同步' : '未登录',
                              maxLines: 1,
                              style: tokens.typo.label.copyWith(
                                fontSize: 11.5,
                                letterSpacing: -0.1,
                                fontWeight: FontWeight.w500,
                                color: colors.textSecondary,
                              ),
                            ),
                          ],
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
                _HeaderFrostedPill(
                  tooltip: '一起听',
                  blurEnabled: blurEnabled,
                  onTap: () => _openProfileRoute(context, '/together'),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 11),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      spacing: 5,
                      children: [
                        if (inRoom)
                          _BreathingRoomDot(color: green)
                        else
                          Icon(
                            Icons.group_outlined,
                            size: 15,
                            color: colors.textPrimary,
                            applyTextScaling: false,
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
                _HeaderFrostedCircle(
                  tooltip: '设置',
                  blurEnabled: blurEnabled,
                  onTap: () => _openProfileRoute(context, '/settings'),
                  child: Icon(
                    Icons.settings_outlined,
                    size: 17,
                    color: colors.textPrimary,
                    applyTextScaling: false,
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

class _HeaderFrostedPill extends StatelessWidget {
  const _HeaderFrostedPill({
    required this.tooltip,
    required this.blurEnabled,
    required this.onTap,
    required this.child,
  });

  final String tooltip;
  final bool blurEnabled;
  final VoidCallback onTap;
  final Widget child;

  static const _visualHeight = 34.0;

  @override
  Widget build(BuildContext context) {
    final isDark = NoraThemeTokens.of(context).brightness == Brightness.dark;
    final radius = BorderRadius.circular(999);
    final surface = DecoratedBox(
      decoration: BoxDecoration(
        color: isDark
            ? Colors.white.withValues(alpha: 0.10)
            : Colors.white.withValues(alpha: 0.76),
        borderRadius: radius,
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.14)
              : Colors.white.withValues(alpha: 0.88),
          width: 1,
        ),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: radius,
          onTap: onTap,
          child: SizedBox(
            height: _visualHeight,
            child: Center(child: child),
          ),
        ),
      ),
    );

    return Semantics(
      button: true,
      label: tooltip,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Center(
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: radius,
                boxShadow: isDark
                    ? null
                    : [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.045),
                          blurRadius: 8,
                          offset: const Offset(0, 2),
                        ),
                      ],
              ),
              child: ClipRRect(borderRadius: radius, child: surface),
            ),
          ),
        ),
      ),
    );
  }
}

class _HeaderFrostedCircle extends StatelessWidget {
  const _HeaderFrostedCircle({
    required this.tooltip,
    required this.blurEnabled,
    required this.onTap,
    required this.child,
  });

  final String tooltip;
  final bool blurEnabled;
  final VoidCallback onTap;
  final Widget child;

  static const _visualSize = 34.0;

  @override
  Widget build(BuildContext context) {
    final isDark = NoraThemeTokens.of(context).brightness == Brightness.dark;
    final surface = DecoratedBox(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: isDark
            ? Colors.white.withValues(alpha: 0.10)
            : Colors.white.withValues(alpha: 0.76),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.14)
              : Colors.white.withValues(alpha: 0.88),
          width: 1,
        ),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox.square(
            dimension: _visualSize,
            child: Center(child: child),
          ),
        ),
      ),
    );

    return Semantics(
      button: true,
      label: tooltip,
      child: Tooltip(
        message: tooltip,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: Center(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  boxShadow: isDark
                      ? null
                      : [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.045),
                            blurRadius: 8,
                            offset: const Offset(0, 2),
                          ),
                        ],
                ),
                child: ClipOval(child: surface),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 仅在已进入「一起听」房间时展示的绿色呼吸状态点。
class _BreathingRoomDot extends StatefulWidget {
  const _BreathingRoomDot({required this.color});

  final Color color;

  @override
  State<_BreathingRoomDot> createState() => _BreathingRoomDotState();
}

class _BreathingRoomDotState extends State<_BreathingRoomDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.stop();
      _controller.value = 1.0;
    } else if (!_controller.isAnimating) {
      _controller.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final t = Curves.easeInOut.transform(_controller.value);
        return Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(
            color: widget.color,
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: widget.color.withValues(alpha: 0.45 * t),
                blurRadius: 4 + 3 * t,
                spreadRadius: 1 * t,
              ),
            ],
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
    final trackCountStyle = tokens.typo.caption.copyWith(
      fontSize: 12.5,
      color: tokens.colors.textSecondary,
    );
    final trackCountWidth = _playlistTrackCountWidth(
      context,
      playlists,
      trackCountStyle,
    );
    final horizontalPadding = EdgeInsets.only(
      left: padding.left,
      right: padding.right,
    );
    return CustomScrollView(
      key: const PageStorageKey('profile-scroll'),
      slivers: [
        SliverToBoxAdapter(
          child: Stack(
            children: [
              const Positioned.fill(
                child: IgnorePointer(
                  child: ExcludeSemantics(child: _ProfileAmbientHalo()),
                ),
              ),
              Padding(
                padding: horizontalPadding.copyWith(
                  top: padding.top,
                  bottom: home.sectionGap,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const _ProfileTopHeader(),
                    SizedBox(height: tokens.space.md + 4),
                    const _PersistenceError(),
                    const _LibraryAssetRow(),
                  ],
                ),
              ),
            ],
          ),
        ),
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
              if (playlists.isNotEmpty)
                SliverList.builder(
                  itemCount: playlists.length,
                  itemBuilder: (context, index) {
                    final playlist = playlists[index];
                    return _PlaylistRow(
                      key: ValueKey('playlist-${playlist.id}'),
                      playlist: playlist,
                      trackCountWidth: trackCountWidth,
                      trackCountStyle: trackCountStyle,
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
    return ListView(
      padding: padding,
      children: [
        NoraSkeletonGroup(
          child: Column(
            spacing: home.gridGap,
            children: [
              NoraSkeletonBox(height: 52, borderRadius: home.pillRadius),
              Row(
                spacing: tokens.space.sm,
                children: [
                  for (var index = 0; index < 3; index++)
                    Expanded(
                      child: NoraSkeletonBox(
                        height: 54,
                        borderRadius: home.pillRadius,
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
