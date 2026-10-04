import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/features/album/presentation/album_page.dart';
import 'package:noramusic/features/artist/presentation/artist_page.dart';
import 'package:noramusic/features/discover/presentation/discover_page.dart';
import 'package:noramusic/features/library/presentation/library_page.dart';
import 'package:noramusic/features/player/presentation/global_player_bar.dart';
import 'package:noramusic/features/player/presentation/player_lyrics_page.dart';
import 'package:noramusic/features/player/presentation/player_page.dart';
import 'package:noramusic/features/player/presentation/player_queue_page.dart';
import 'package:noramusic/features/player/presentation/audio_effects_page.dart'
    as player_effects;
import 'package:noramusic/features/playlist/presentation/playlist_detail_page.dart';
import 'package:noramusic/features/profile/presentation/profile_page.dart';
import 'package:noramusic/features/search/presentation/search_page.dart';
import 'package:noramusic/features/settings/presentation/audio_effects_page.dart';
import 'package:noramusic/features/sources/presentation/sources_page.dart';
import 'package:noramusic/features/settings/presentation/settings_page.dart';
import 'package:noramusic/features/settings/presentation/theme_about_pages.dart';
import 'package:noramusic/features/settings/presentation/appearance_pages.dart';
import 'package:noramusic/features/settings/presentation/settings_search_page.dart';
import 'package:noramusic/features/theme_store/presentation/theme_store_page.dart';
import 'package:noramusic/features/settings/presentation/nav_settings_page.dart';
import 'package:noramusic/features/settings/presentation/system_pages.dart';
import 'package:noramusic/features/settings/presentation/remaining_pages.dart';
import 'package:noramusic/features/settings/presentation/missing_pages.dart';
import 'package:noramusic/features/settings/presentation/notifications_page.dart';
import 'package:noramusic/features/assistant/presentation/assistant_pages.dart';
import 'package:noramusic/features/cloud/presentation/cloud_pages.dart';
import 'package:noramusic/features/cloud/presentation/service_pages.dart';
import 'package:noramusic/features/together/presentation/together_page.dart';
import 'package:noramusic/features/together/presentation/room_pages.dart';
import 'package:noramusic/designsystem/glass/glass_bottom_bar.dart';
import 'package:noramusic/designsystem/nora_animations.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';
import 'package:noramusic/routing/route_ids.dart';
import 'package:noramusic/routing/route_pages.dart';

abstract final class AppRoutePaths {
  static const discover = '/discover';
  static const library = '/library';
  static const together = '/together';
  static const profile = '/profile';
}

enum _IdKind { catalog, playlist, server }

class AppRouter {
  const AppRouter._();

  static GoRouter create({
    String initialLocation = AppRoutePaths.discover,
    GlobalKey<NavigatorState>? navigatorKey,
  }) {
    final rootKey =
        navigatorKey ?? GlobalKey<NavigatorState>(debugLabel: 'root');
    final discoverKey = GlobalKey<NavigatorState>(debugLabel: 'discover');
    final togetherKey = GlobalKey<NavigatorState>(debugLabel: 'together');
    final profileKey = GlobalKey<NavigatorState>(debugLabel: 'profile');

    return GoRouter(
      navigatorKey: rootKey,
      initialLocation: initialLocation,
      onException: (_, _, router) => router.go('/route-error'),
      routes: [
        GoRoute(path: '/', redirect: (_, _) => AppRoutePaths.discover),
        GoRoute(
          path: '/route-error',
          builder: (_, _) => const RouteErrorPage(
            title: '页面不存在',
            fallback: AppRoutePaths.discover,
          ),
        ),
        StatefulShellRoute.indexedStack(
          builder: (_, _, navigationShell) => _TabShell(shell: navigationShell),
          branches: [
            StatefulShellBranch(
              navigatorKey: discoverKey,
              initialLocation: AppRoutePaths.discover,
              routes: [
                GoRoute(
                  path: AppRoutePaths.discover,
                  name: 'discover',
                  builder: (_, _) => const DiscoverPage(),
                ),
                _page(
                  '/search',
                  'search',
                  '搜索',
                  AppRoutePaths.discover,
                  validateSource: true,
                  builder: (_, state) => SearchPage(
                    initialQuery: state.uri.queryParameters['q'],
                    initialSource: state.uri.queryParameters['source'],
                  ),
                ),
                _page(
                  '/artist/:artistId',
                  'artist',
                  '歌手',
                  AppRoutePaths.discover,
                  idParameter: 'artistId',
                  idKind: _IdKind.catalog,
                  builder: (_, state) =>
                      ArtistPage(artistId: state.pathParameters['artistId']!),
                ),
                _page(
                  '/album/:albumId',
                  'album',
                  '专辑',
                  AppRoutePaths.discover,
                  idParameter: 'albumId',
                  idKind: _IdKind.catalog,
                  builder: (_, state) =>
                      AlbumPage(albumId: state.pathParameters['albumId']!),
                ),
                _page(
                  '/playlist/:playlistId',
                  'playlist',
                  '歌单',
                  AppRoutePaths.discover,
                  idParameter: 'playlistId',
                  idKind: _IdKind.playlist,
                  builder: (_, state) => PlaylistDetailPage(
                    playlistId: state.pathParameters['playlistId']!,
                  ),
                ),
              ],
            ),
            StatefulShellBranch(
              navigatorKey: togetherKey,
              initialLocation: AppRoutePaths.together,
              routes: [
                GoRoute(
                  path: AppRoutePaths.together,
                  name: 'together',
                  builder: (_, _) => const TogetherPage(),
                  routes: [
                    GoRoute(
                      path: 'create',
                      name: 'roomCreate',
                      builder: (_, _) => const RoomEntryPage(create: true),
                    ),
                    GoRoute(
                      path: 'join',
                      name: 'roomJoin',
                      builder: (_, _) => const RoomEntryPage(create: false),
                    ),
                    GoRoute(
                      path: 'recent',
                      name: 'recentRooms',
                      builder: (_, _) => const RecentRoomsPage(),
                    ),
                    _roomRoute(),
                  ],
                ),
              ],
            ),
            StatefulShellBranch(
              navigatorKey: profileKey,
              initialLocation: AppRoutePaths.profile,
              routes: [
                GoRoute(
                  path: AppRoutePaths.profile,
                  name: 'profile',
                  builder: (_, _) => const ProfilePage(),
                ),
                // 音乐库已并入「我的」tab,路由原路径挂到 profile 分支下,
                // 深层链接(/library/favorites、/library/playlists/:id 等)不变。
                GoRoute(
                  path: AppRoutePaths.library,
                  name: 'library',
                  builder: (_, _) => const LibraryPage(),
                  routes: [
                    _page(
                      'favorites',
                      'favorites',
                      '收藏',
                      AppRoutePaths.library,
                      builder: (_, _) => const FavoritesPage(),
                    ),
                    _page(
                      'playlists',
                      'userPlaylists',
                      '我的歌单',
                      AppRoutePaths.library,
                      builder: (_, _) => const UserPlaylistsPage(),
                      routes: [
                        _page(
                          'import',
                          'playlistImport',
                          '导入歌单',
                          '/library/playlists',
                          builder: (_, _) => const PlaylistImportPage(),
                        ),
                        _page(
                          'refresh',
                          'playlistRefresh',
                          '刷新歌单',
                          '/library/playlists',
                          builder: (_, _) => const PlaylistRefreshPage(),
                        ),
                        _page(
                          ':playlistId',
                          'libraryPlaylist',
                          '歌单',
                          '/library/playlists',
                          transitionDuration: const Duration(milliseconds: 120),
                          reverseTransitionDuration: const Duration(
                            milliseconds: 100,
                          ),
                          builder: (_, state) => LibraryPlaylistDetailPage(
                            playlistId: state.pathParameters['playlistId']!,
                          ),
                        ),
                      ],
                    ),
                    _page(
                      'local',
                      'localMusic',
                      '本地音乐',
                      AppRoutePaths.library,
                      builder: (_, _) => const LocalMusicPage(),
                    ),
                    _page(
                      'recent',
                      'recent',
                      '最近播放',
                      AppRoutePaths.library,
                      builder: (_, _) => const RecentPage(),
                    ),
                    _page(
                      'downloads',
                      'downloads',
                      '下载管理',
                      AppRoutePaths.library,
                      builder: (_, _) => const DownloadsPage(),
                    ),
                  ],
                ),
                _page(
                  '/account',
                  'account',
                  '账号',
                  AppRoutePaths.profile,
                  builder: (_, _) =>
                      const CloudPage(section: CloudSection.account),
                  routes: [
                    _page(
                      'profile',
                      'accountProfile',
                      '个人资料',
                      '/account',
                      builder: (_, _) =>
                          const CloudPage(section: CloudSection.account),
                    ),
                    _page(
                      'server',
                      'accountServer',
                      '云服务器',
                      '/account',
                      builder: (_, _) =>
                          const CloudPage(section: CloudSection.server),
                    ),
                    _page(
                      'sync',
                      'accountSync',
                      '云同步',
                      '/account',
                      builder: (_, _) =>
                          const CloudPage(section: CloudSection.playlists),
                    ),
                  ],
                ),
                _page(
                  '/settings',
                  'settings',
                  '设置',
                  AppRoutePaths.profile,
                  builder: (_, _) => const SettingsPage(),
                  routes: [
                    _page(
                      'theme',
                      'themeSettings',
                      '主题设置',
                      '/settings',
                      builder: (_, _) => const ThemeSettingsPage(),
                      routes: [
                        _page(
                          'store',
                          'themeStore',
                          '主题商店',
                          '/settings/theme',
                          builder: (_, _) => const ThemeStorePage(),
                        ),
                        _page(
                          'font',
                          'fontAppearanceSettings',
                          '字体设置',
                          '/settings/theme',
                          builder: (_, _) => const FontAppearancePage(),
                        ),
                        _page(
                          'playback',
                          'playbackAppearanceSettings',
                          '播放模式',
                          '/settings/theme',
                          builder: (_, _) => const PlaybackAppearancePage(),
                        ),
                        _page(
                          'background',
                          'backgroundAppearanceSettings',
                          '背景图片',
                          '/settings/theme',
                          builder: (_, _) => const BackgroundAppearancePage(),
                        ),
                      ],
                    ),
                    _page(
                      'about',
                      'about',
                      '关于',
                      '/settings',
                      builder: (_, _) => const AboutPage(),
                    ),
                    _page(
                      'notifications',
                      'notifications',
                      '通知设置',
                      '/settings',
                      builder: (_, _) => const NotificationsPage(),
                    ),
                    _page(
                      'search',
                      'settingsSearch',
                      '设置搜索',
                      '/settings',
                      builder: (_, state) => SettingsSearchPage(
                        initialQuery: state.uri.queryParameters['q'] ?? '',
                      ),
                    ),
                    _page(
                      'navigation',
                      'navigationSettings',
                      '导航设置',
                      '/settings',
                      builder: (_, _) => const NavSettingsPage(),
                    ),
                    _page(
                      'sources',
                      'sources',
                      '音源管理',
                      AppRoutePaths.profile,
                      builder: (_, _) => const SourcesPage(
                        backFallback: AppRoutePaths.profile,
                      ),
                    ),
                    _page(
                      'storage',
                      'storage',
                      '存储',
                      '/settings',
                      builder: (_, _) => const StoragePage(),
                    ),
                    _page(
                      'directories',
                      'directories',
                      '目录监听',
                      '/settings',
                      builder: (_, _) => const DirectoriesPage(),
                    ),
                    _page(
                      'permissions',
                      'permissions',
                      '系统权限',
                      '/settings',
                      builder: (_, _) => const PermissionsPage(),
                    ),
                    _page(
                      'maintenance',
                      'maintenance',
                      '维护诊断',
                      '/settings',
                      builder: (_, _) =>
                          const CloudPage(section: CloudSection.diagnostics),
                    ),
                    _page(
                      'update',
                      'update',
                      '更新',
                      '/settings',
                      builder: (_, _) =>
                          const CloudPage(section: CloudSection.update),
                    ),
                    _page(
                      'effects',
                      'effects',
                      '音效',
                      '/settings',
                      builder: (_, _) => const AudioEffectsPage(),
                    ),
                    _page(
                      'output',
                      'output',
                      '音频输出设备',
                      '/settings',
                      builder: (_, _) => const CapabilityStatusPage(
                        title: '音频输出设备',
                        capability: '系统音频路由',
                        description: '当前播放使用系统默认音频输出。',
                        details: '外接设备枚举、切换和试听尚未接入，页面不会伪造设备或播放结果。',
                      ),
                    ),
                    _page(
                      'floating-lyrics',
                      'floatingLyrics',
                      '悬浮歌词',
                      '/settings',
                      builder: (_, _) => const FloatingLyricsPage(),
                    ),
                    _page(
                      'bluetooth-lyrics',
                      'bluetoothLyrics',
                      '蓝牙歌词',
                      '/settings',
                      builder: (_, _) => const CapabilityStatusPage(
                        title: '蓝牙歌词',
                        capability: '蓝牙歌词发送',
                        description: '蓝牙歌词发送服务尚未接入。',
                        details: '不会扫描、连接或发送测试歌词。',
                      ),
                    ),
                  ],
                ),
                _page(
                  '/recognition',
                  'recognition',
                  '听歌识曲',
                  AppRoutePaths.profile,
                  builder: (_, _) =>
                      const ServicePage(section: ServiceSection.recognition),
                ),
                _page(
                  '/assistant',
                  'assistant',
                  'AI 助手',
                  AppRoutePaths.profile,
                  builder: (_, _) =>
                      const ServicePage(section: ServiceSection.ai),
                  routes: [
                    _page(
                      'settings',
                      'assistantSettings',
                      'AI 设置',
                      '/assistant',
                      builder: (_, _) =>
                          const ServicePage(section: ServiceSection.aiSettings),
                    ),
                    _page(
                      'tools',
                      'assistantTools',
                      'AI 工具设置',
                      '/assistant',
                      builder: (_, _) => const AssistantToolsPage(),
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
        _page(
          '/player',
          'player',
          '播放器',
          AppRoutePaths.discover,
          builder: (_, _) => const PlayerPage(),
          routes: [
            _page(
              'queue',
              'playerQueue',
              '播放队列',
              '/player',
              builder: (_, _) => const PlayerQueuePage(),
            ),
            _page(
              'lyrics',
              'playerLyrics',
              '歌词',
              '/player',
              builder: (_, _) => const PlayerLyricsPage(),
            ),
            _page(
              'effects',
              'playerEffects',
              '音效',
              '/player',
              builder: (_, _) => const player_effects.AudioEffectsPage(),
            ),
            _page(
              'output',
              'playerOutput',
              '音频输出设备',
              '/player',
              builder: (_, _) => const CapabilityStatusPage(
                title: '音频输出设备',
                capability: '系统音频路由',
                backFallback: '/player',
                description: '当前播放使用系统默认音频输出。',
                details: '外接设备枚举、切换和试听尚未接入，页面不会伪造设备或播放结果。',
              ),
            ),
          ],
        ),
        _page(
          '/drive-mode',
          'driveMode',
          '驾驶模式',
          AppRoutePaths.discover,
          builder: (_, _) => const DriveModePage(),
        ),
        _page(
          '/song/:trackKey/info',
          'songInfo',
          '歌曲信息',
          AppRoutePaths.discover,
          idParameter: 'trackKey',
          idKind: _IdKind.catalog,
          builder: (_, state) =>
              SongInfoPage(trackKey: state.pathParameters['trackKey']!),
        ),
        _page(
          '/share/create',
          'shareCreate',
          '创建分享',
          AppRoutePaths.discover,
          builder: (_, _) => const CloudPage(section: CloudSection.share),
        ),
        _page(
          '/share/:shareId',
          'share',
          '分享',
          AppRoutePaths.discover,
          idParameter: 'shareId',
          idKind: _IdKind.server,
          builder: (_, state) => CloudPage(
            section: CloudSection.share,
            shareId: state.pathParameters['shareId']!,
          ),
        ),
        _page(
          '/cast',
          'cast',
          '投屏',
          AppRoutePaths.discover,
          builder: (_, _) => const ServicePage(section: ServiceSection.cast),
        ),
        _page(
          '/backup',
          'backup',
          '分享和备份',
          AppRoutePaths.profile,
          builder: (_, _) => const CloudPage(section: CloudSection.backup),
        ),
      ],
    );
  }

  static GoRoute _page(
    String path,
    String name,
    String title,
    String? fallback, {
    String? idParameter,
    _IdKind? idKind,
    bool validateSource = false,
    required Widget Function(BuildContext, GoRouterState) builder,
    List<RouteBase> routes = const [],
    Duration transitionDuration = const Duration(milliseconds: 300),
    Duration reverseTransitionDuration = const Duration(milliseconds: 250),
  }) => GoRoute(
    path: path,
    name: name,
    routes: routes,
    pageBuilder: (context, state) {
      final id = idParameter == null ? null : state.pathParameters[idParameter];
      final validId = switch (idKind) {
        _IdKind.catalog => RouteIds.validCatalogId(id),
        _IdKind.playlist => RouteIds.validPlaylistId(id),
        _IdKind.server => RouteIds.validServerId(id),
        null => true,
      };
      if (!validId ||
          (validateSource &&
              !RouteIds.validSourceCode(state.uri.queryParameters['source']))) {
        return CustomTransitionPage(
          key: state.pageKey,
          child: RouteErrorPage(
            title: '路由参数无效',
            fallback: fallback ?? AppRoutePaths.discover,
          ),
          transitionsBuilder: _slideTransition,
        );
      }
      final page = KeyedSubtree(
        key: ValueKey('route-$name'),
        child: fallback == null
            ? builder(context, state)
            : RouteFallbackScope(
                fallback: fallback,
                child: builder(context, state),
              ),
      );
      return CustomTransitionPage(
        key: state.pageKey,
        child: page,
        transitionsBuilder: _slideTransition,
        transitionDuration: transitionDuration,
        reverseTransitionDuration: reverseTransitionDuration,
      );
    },
  );

  static Widget _slideTransition(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    // 轻微上浮动画：从 Y -1.5% 到 0
    const begin = Offset(0, NoraAnimations.pageTransitionOffsetY);
    const end = Offset.zero;
    const curve = NoraAnimations.easeOutCubic;

    final tween = Tween(begin: begin, end: end).chain(CurveTween(curve: curve));
    final offsetAnimation = animation.drive(tween);

    // 淡入动画
    final fadeAnimation = CurvedAnimation(
      parent: animation,
      curve: NoraAnimations.easeOut,
    );

    return FadeTransition(
      opacity: fadeAnimation,
      child: SlideTransition(position: offsetAnimation, child: child),
    );
  }

  static GoRoute _roomRoute() => GoRoute(
    path: 'room/:roomId',
    name: 'room',
    builder: (_, state) {
      final roomId = state.pathParameters['roomId'];
      return RouteIds.validServerId(roomId)
          ? RoomRoutePage(stableId: roomId)
          : const RouteErrorPage(
              title: '路由参数无效',
              fallback: AppRoutePaths.together,
            );
    },
    routes: [
      GoRoute(
        path: 'settings',
        name: 'roomSettings',
        builder: (_, state) {
          final roomId = state.pathParameters['roomId'];
          return RouteIds.validServerId(roomId)
              ? RoomSettingsPage(roomId: roomId!)
              : const RouteErrorPage(
                  title: '路由参数无效',
                  fallback: AppRoutePaths.together,
                );
        },
      ),
    ],
  );
}

class _TabShell extends StatelessWidget {
  const _TabShell({required this.shell});

  final StatefulNavigationShell shell;

  @override
  Widget build(BuildContext context) {
    final router = GoRouter.of(context);
    return ListenableBuilder(
      listenable: router.routeInformationProvider,
      builder: (context, _) {
        // 进入一起听房间（含房间设置）时隐藏迷你播放器与底部导航，
        // 退出房间后恢复显示。
        final inRoom = router.routeInformationProvider.value.uri.path
            .startsWith('/together/room/');
        final media = MediaQuery.of(context);
        final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
        final orbBottom =
            media.padding.bottom +
            tokens.heights.navBar +
            tokens.components.miniPlayer.orbBottomGap +
            28;
        return Scaffold(
          extendBody: true,
          body: Stack(
            children: [
              shell,
              if (!inRoom)
                Positioned(
                  right: 12,
                  bottom: orbBottom,
                  child: const GlobalPlayerBar(),
                ),
            ],
          ),
          bottomNavigationBar: inRoom
              ? null
              : SafeArea(top: false, child: _BottomNav(shell: shell)),
        );
      },
    );
  }
}

class _BottomNav extends StatelessWidget {
  const _BottomNav({required this.shell});

  final StatefulNavigationShell shell;

  static const _items = [
    (icon: Icons.explore_outlined, filledIcon: Icons.explore, label: '发现'),
    (icon: Icons.group_outlined, filledIcon: Icons.group, label: '一起听'),
    (icon: Icons.person_outline, filledIcon: Icons.person, label: '我的'),
  ];

  @override
  Widget build(BuildContext context) {
    return GlassBottomBar(
      child: Row(
        children: [
          for (var i = 0; i < _items.length; i++)
            Expanded(
              child: GlassBottomBarItem(
                icon: _items[i].icon,
                filledIcon: _items[i].filledIcon,
                label: _items[i].label,
                active: i == shell.currentIndex,
                onTap: () {
                  HapticFeedback.lightImpact();
                  shell.goBranch(i);
                },
              ),
            ),
        ],
      ),
    );
  }
}
