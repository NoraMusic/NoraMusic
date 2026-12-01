import 'dart:io' show Platform;
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/core/platform/app_platform.dart';
import 'package:noramusic/designsystem/animations/nora_page_routes.dart';
import 'package:noramusic/designsystem/nora_backdrop.dart';
import 'package:noramusic/theme/tokens/playlist_detail_tokens.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';
import 'package:noramusic/features/album/presentation/album_page.dart';
import 'package:noramusic/features/artist/presentation/artist_page.dart';
import 'package:noramusic/features/discover/presentation/discover_page.dart';
import 'package:noramusic/features/library/presentation/library_page.dart';
import 'package:noramusic/features/library/presentation/offline_page.dart';
import 'package:noramusic/features/player/presentation/global_player_bar.dart';
import 'package:noramusic/features/player/presentation/player_artwork.dart';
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
import 'package:noramusic/features/agent/presentation/agent_settings_page.dart';
import 'package:noramusic/features/agent/presentation/agent_assistant_page.dart';
import 'package:noramusic/features/nas_backup/presentation/nas_backup_page.dart';
import 'package:noramusic/features/settings/presentation/theme_about_pages.dart';
import 'package:noramusic/features/settings/presentation/appearance_pages.dart';
import 'package:noramusic/features/settings/presentation/settings_search_page.dart';
import 'package:noramusic/features/theme_store/presentation/theme_store_page.dart';
import 'package:noramusic/features/settings/presentation/nav_settings_page.dart';
import 'package:noramusic/features/settings/presentation/system_pages.dart';
import 'package:noramusic/features/settings/presentation/remaining_pages.dart';
import 'package:noramusic/features/settings/presentation/missing_pages.dart';
import 'package:noramusic/features/settings/presentation/notifications_page.dart';
import 'package:noramusic/features/cloud/presentation/cloud_pages.dart';
import 'package:noramusic/features/together/presentation/together_page.dart';
import 'package:noramusic/features/together/presentation/room_pages.dart';
import 'package:noramusic/designsystem/glass/glass_bottom_bar.dart';
import 'package:noramusic/designsystem/glass/ios_chrome.dart';
import 'package:noramusic/routing/route_ids.dart';
import 'package:noramusic/routing/route_pages.dart';

/// 底部主导航各 tab 的路径常量。
abstract final class AppRoutePaths {
  static const discover = '/discover';
  static const library = '/library';
  static const together = '/together';
  static const profile = '/profile';
}

/// 路由 ID 参数的种类，决定进入页面前使用哪一套校验规则。
enum _IdKind { catalog, playlist }

/// 应用路由装配入口：构建 GoRouter，定义底部 tab 分支、推入页面的转场与参数校验。
class AppRouter {
  /// 纯静态工具类，不允许实例化。
  const AppRouter._();

  static const _playlistRouteName = 'playlist';
  static const _offlineRouteName = 'offlineListening';

  /// 创建 [GoRouter]：根级推入页 + 发现/我的两个状态保持分支，可指定初始位置与根导航 key。
  static GoRouter create({
    String initialLocation = AppRoutePaths.discover,
    GlobalKey<NavigatorState>? navigatorKey,
  }) {
    final rootKey =
        navigatorKey ?? GlobalKey<NavigatorState>(debugLabel: 'root');
    final discoverKey = GlobalKey<NavigatorState>(debugLabel: 'discover');
    final profileKey = GlobalKey<NavigatorState>(debugLabel: 'profile');

    return GoRouter(
      navigatorKey: rootKey,
      initialLocation: initialLocation,
      redirect: (_, state) {
        if (!isIOS) return null;
        final path = state.uri.path;
        if (!RouteIds.supportsIOS(path)) {
          return '/ios-unavailable';
        }
        return null;
      },
      onException: (_, _, router) => router.go('/route-error'),
      routes: [
        if (isIOS)
          GoRoute(
            path: '/ios-unavailable',
            builder: (_, _) => const CapabilityStatusPage(
              title: '暂不可用',
              capability: 'iOS 支持',
              backFallback: AppRoutePaths.profile,
              description: '这项功能将在后续 iOS 版本中提供。',
            ),
          ),
        GoRoute(path: '/', redirect: (_, _) => AppRoutePaths.discover),
        GoRoute(
          path: '/route-error',
          builder: (_, _) => const RouteErrorPage(
            title: '页面不存在',
            fallback: AppRoutePaths.discover,
          ),
        ),
        _page(
          '/agent',
          'agent',
          'Nora Agent',
          AppRoutePaths.discover,
          builder: (_, _) => const AgentAssistantPage(),
        ),
        // 一起听已移出底部导航，作为根级推入页面，入口在「我的 → 离线随身听」下方
        _page(
          AppRoutePaths.together,
          'together',
          '一起听',
          AppRoutePaths.profile,
          builder: (_, _) => const TogetherPage(),
          routes: [
            _page(
              'create',
              'roomCreate',
              '创建房间',
              AppRoutePaths.together,
              builder: (_, _) => const RoomEntryPage(create: true),
            ),
            _page(
              'join',
              'roomJoin',
              '加入房间',
              AppRoutePaths.together,
              builder: (_, _) => const RoomEntryPage(create: false),
            ),
            _page(
              'recent',
              'recentRooms',
              '最近房间',
              AppRoutePaths.together,
              builder: (_, _) => const RecentRoomsPage(),
            ),
            _roomRoute(),
          ],
        ),
        // 账号及其三个云服务子页都是一次性任务页：整棵子树挂在根级并推入根导航器，
        // 盖住底部悬浮 Tab 栏与其渐隐遮罩，避免二级页出现导航栈混乱。
        // 这些路由必须留在根级而不能挂在 profile 分支下 —— go_router 要求
        // StatefulShellBranch 的直接子路由只能使用分支自己的导航器。
        _page(
          '/account',
          'account',
          '账号',
          AppRoutePaths.profile,
          parentNavigatorKey: rootKey,
          builder: (_, _) => const CloudPage(section: CloudSection.account),
          routes: [
            _page(
              'profile',
              'accountProfile',
              '个人资料',
              '/account',
              parentNavigatorKey: rootKey,
              builder: (_, _) => const CloudPage(section: CloudSection.account),
            ),
            _page(
              'server',
              'accountServer',
              '云服务器',
              '/account',
              parentNavigatorKey: rootKey,
              builder: (_, _) => const CloudPage(section: CloudSection.server),
            ),
            _page(
              'sync',
              'accountSync',
              '云歌单与同步',
              '/account',
              parentNavigatorKey: rootKey,
              builder: (_, _) =>
                  const CloudPage(section: CloudSection.playlists),
            ),
            _page(
              'backup',
              'accountBackup',
              '云备份',
              '/account',
              parentNavigatorKey: rootKey,
              builder: (_, _) => const CloudPage(section: CloudSection.backup),
            ),
          ],
        ),
        StatefulShellRoute(
          // iOS needs the root sheet's secondary animation to keep UIKit
          // chrome detached until the sheet has fully left the screen.
          pageBuilder: isIOS
              ? (_, state, navigationShell) => NoTransitionPage<void>(
                  key: state.pageKey,
                  restorationId: state.pageKey.value,
                  child: _IosTabShell(
                    shell: navigationShell,
                    hideTabBar: state.topRoute?.name == _offlineRouteName,
                  ),
                )
              : null,
          builder: (_, state, navigationShell) => _TabShell(
            shell: navigationShell,
            usePlaylistGrid: state.topRoute?.name == _playlistRouteName,
            hideTabBar: state.topRoute?.name == _offlineRouteName,
          ),
          navigatorContainerBuilder: (context, navigationShell, children) {
            final rootRoute = ModalRoute.of(context);
            final coverAnimation =
                rootRoute?.secondaryAnimation ?? kAlwaysDismissedAnimation;
            return AnimatedBuilder(
              animation: coverAnimation,
              child: _AnimatedBranchContainer(
                currentIndex: navigationShell.currentIndex,
                children: children,
              ),
              builder: (context, branches) => NoraAmbientMotionScope(
                enabled:
                    rootRoute?.isCurrent != false && coverAnimation.isDismissed,
                child: branches!,
              ),
            );
          },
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
                  _playlistRouteName,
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
                        // 导入歌单是一次性任务页：推入根导航器，脱离底部 Tab 栏与
                        // 其渐隐遮罩，避免二级页面出现导航栈混乱与底部按钮冲突。
                        _page(
                          'import',
                          'playlistImport',
                          '导入歌单',
                          '/library/playlists',
                          parentNavigatorKey: rootKey,
                          builder: (_, _) => const PlaylistImportPage(),
                          routes: [
                            _page(
                              'json-help',
                              'playlistImportJsonHelp',
                              'JSON 歌单格式',
                              '/library/playlists/import',
                              parentNavigatorKey: rootKey,
                              builder: (_, _) =>
                                  const JsonPlaylistHelpPage(),
                            ),
                          ],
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
                      'offline',
                      _offlineRouteName,
                      '离线与本地',
                      AppRoutePaths.library,
                      builder: (_, _) => const OfflinePage(),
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
                      parentNavigatorKey: rootKey,
                      builder: (_, _) => const DownloadsPage(),
                      routes: [
                        _page(
                          'completed',
                          'downloadsCompleted',
                          '已完成下载',
                          '/library/downloads',
                          parentNavigatorKey: rootKey,
                          builder: (_, _) => const DownloadsCompletedPage(),
                        ),
                      ],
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
                          'playback-controls',
                          'playbackControlsAppearanceSettings',
                          '播放控件',
                          '/settings/theme',
                          builder: (_, _) =>
                              const PlaybackControlsAppearancePage(),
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
                      'agent',
                      'agentSettings',
                      'Agent 配置',
                      '/settings',
                      builder: (_, _) => const AgentSettingsPage(),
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
                      'nas-backup',
                      'nasBackup',
                      'NAS 备份',
                      '/settings',
                      parentNavigatorKey: rootKey,
                      builder: (_, _) => const NasBackupPage(),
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
              ],
            ),
          ],
        ),
        _page(
          '/player',
          'player',
          '播放器',
          AppRoutePaths.discover,
          modalFromBottom: true,
          builder: (_, state) {
            final showLyrics = state.uri.queryParameters['view'] == 'lyrics';
            return PlayerPage(
              key: ValueKey(showLyrics),
              initiallyShowsLyrics: showLyrics,
            );
          },
          routes: [
            _page(
              'queue',
              'playerQueue',
              '播放队列',
              '/player',
              builder: (_, _) => const PlayerQueuePage(),
            ),
            GoRoute(
              path: 'lyrics',
              name: 'playerLyrics',
              redirect: (_, _) => '/player?view=lyrics',
            ),
            _page(
              'effects',
              'playerEffects',
              '音效',
              '/player',
              slideFromEdge: true,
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
                useFixedHeader: true,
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
          slideFromEdge: true,
          builder: (_, _) => const DriveModePage(),
        ),
        _page(
          '/song/:trackKey/info',
          'songInfo',
          '歌曲信息',
          AppRoutePaths.discover,
          slideFromEdge: true,
          idParameter: 'trackKey',
          idKind: _IdKind.catalog,
          builder: (_, state) =>
              SongInfoPage(trackKey: state.pathParameters['trackKey']!),
        ),
      ],
    );
  }

  /// 统一构建带滑入转场与路由参数校验的 GoRoute：
  /// ID 或音源编码非法时渲染错误页，合法时包一层返回兜底 scope。
  static GoRoute _page(
    String path,
    String name,
    String title,
    String? fallback, {
    String? idParameter,
    _IdKind? idKind,
    bool validateSource = false,
    bool modalFromBottom = false,
    bool slideFromEdge = false,
    GlobalKey<NavigatorState>? parentNavigatorKey,
    required Widget Function(BuildContext, GoRouterState) builder,
    List<RouteBase> routes = const [],
  }) => GoRoute(
    path: path,
    name: name,
    routes: routes,
    parentNavigatorKey: parentNavigatorKey,
    pageBuilder: (context, state) {
      final id = idParameter == null ? null : state.pathParameters[idParameter];
      final validId = switch (idKind) {
        _IdKind.catalog => RouteIds.validCatalogId(id),
        _IdKind.playlist => RouteIds.validPlaylistId(id),
        null => true,
      };
      if (!validId ||
          (validateSource &&
              !RouteIds.validSourceCode(state.uri.queryParameters['source']))) {
        return NoraCupertinoPage(
          key: state.pageKey,
          name: '$name-error',
          title: '路由参数无效',
          child: RouteErrorPage(
            title: '路由参数无效',
            fallback: fallback ?? AppRoutePaths.discover,
          ),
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
      if (modalFromBottom) {
        return NoraModalSheetPage(
          key: state.pageKey,
          name: name,
          child: page,
        );
      }
      return NoraCupertinoPage(
        key: state.pageKey,
        name: name,
        title: title,
        slideFromEdge: slideFromEdge,
        playerMenuTransition: state.extra != NoraPageEntry.playerMenu
            ? null
            : switch (name) {
                'playerEffects' ||
                'songInfo' => NoraPlayerMenuTransition.parallax,
                'driveMode' => NoraPlayerMenuTransition.drive,
                _ => null,
              },
        child: page,
      );
    },
  );

  /// 一起听房间路由：先校验房间 ID 合法，再进入承接重连逻辑的房间路由页。
  static GoRoute _roomRoute() => _page(
    'room/:roomId',
    'room',
    '一起听房间',
    AppRoutePaths.together,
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
      _page(
        'settings',
        'roomSettings',
        '房间设置',
        AppRoutePaths.together,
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

/// 承载 shell 分支堆栈、底部导航栏和迷你播放条。
class _TabShell extends ConsumerWidget {
  const _TabShell({
    required this.shell,
    required this.usePlaylistGrid,
    required this.hideTabBar,
  });

  final StatefulNavigationShell shell;
  final bool usePlaylistGrid;
  final bool hideTabBar;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hasTrack = ref.watch(
      playerProvider.select(
        (s) => s.currentTrack != null || s.catalogTrack != null,
      ),
    );
    if (hideTabBar) {
      final tokens = NoraTokens.of(context);
      final space = tokens.space;
      final media = MediaQuery.of(context);
      double lineHeight(TextStyle style) =>
          media.textScaler.scale(style.fontSize!) * (style.height ?? 1.2);
      final playerHeight = math.max(
        tokens.heights.miniPlayer,
        lineHeight(tokens.typo.caption) +
            lineHeight(tokens.typo.label) +
            space.lg,
      );
      return Scaffold(
        extendBody: true,
        resizeToAvoidBottomInset: false,
        body: shell,
        bottomNavigationBar: hasTrack && media.viewInsets.bottom == 0
            ? SafeArea(
                top: false,
                child: Padding(
                  padding: space.pageInsets.copyWith(
                    top: space.sm,
                    bottom: space.md,
                  ),
                  // 液态玻璃镜头需要有限的高度，滚动区会自动避让此栏。
                  child: SizedBox(
                    height: playerHeight,
                    child: const GlobalPlayerBar(fillWidth: true),
                  ),
                ),
              )
            : null,
      );
    }
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final mq = MediaQuery.of(context);
    final padBottom = mq.viewPadding.bottom;
    final chromeClearance = hasTrack ? 134.0 : 72.0;
    final chromeInsets = usePlaylistGrid
        ? NoraPlaylistDetailTokens.pageInsets +
              EdgeInsets.only(left: mq.padding.left, right: mq.padding.right)
        : null;

    final paddedShell = MediaQuery(
      data: mq.copyWith(
        padding: mq.padding.copyWith(bottom: padBottom + chromeClearance),
      ),
      child: shell,
    );

    final tabBar = buildNoraLiquidTabBar(
      context,
      selectedIndex: shell.currentIndex,
      onChanged: shell.goBranch,
      horizontalInsets: chromeInsets,
    );
    final isFlutterTest =
        !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');

    final scrollEdge = Positioned(
      left: 0,
      right: 0,
      bottom: 0,
      height: padBottom + (hasTrack ? 148.0 : 88.0),
      child: IgnorePointer(
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Colors.transparent,
                (isDark ? const Color(0xFF090B10) : const Color(0xFFF4F6FA))
                    .withValues(alpha: isDark ? 0.42 : 0.28),
              ],
            ),
          ),
        ),
      ),
    );

    final bodyWithEdge = Stack(
      fit: StackFit.expand,
      children: [paddedShell, scrollEdge],
    );

    final playerSlot = Positioned(
      left: chromeInsets?.left ?? 0,
      right: chromeInsets?.right ?? 0,
      bottom: padBottom + 56 + 10 + 8,
      child: RepaintBoundary(
        child: Material(
          type: MaterialType.transparency,
          child: GlobalPlayerBar(fillWidth: usePlaylistGrid),
        ),
      ),
    );

    if (!isFlutterTest && tabBar.resolveGlassPill()) {
      return Scaffold(
        resizeToAvoidBottomInset: false,
        body: tabBar.buildGlassPillBar(
          body: bodyWithEdge,
          chromeChild: Stack(
            fit: StackFit.expand,
            children: [playerSlot],
          ),
          bottomInset: padBottom,
          realTimeCapture: false,
        ),
      );
    }

    return Scaffold(
      resizeToAvoidBottomInset: false,
      body: Stack(
        fit: StackFit.expand,
        children: [
          bodyWithEdge,
          playerSlot,
          Positioned(
            left: chromeInsets?.left ?? 0,
            right: chromeInsets?.right ?? 0,
            bottom: padBottom + 10,
            child: Material(
              type: MaterialType.transparency,
              child: Center(child: tabBar),
            ),
          ),
        ],
      ),
    );
  }
}

class _IosTabShell extends ConsumerWidget {
  const _IosTabShell({required this.shell, required this.hideTabBar});

  final StatefulNavigationShell shell;
  final bool hideTabBar;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final player = ref.watch(
      playerProvider.select(
        (state) => (
          title: state.currentTrack?.title ?? state.catalogTrack?.title,
          artist:
              state.currentTrack?.artist ??
              state.catalogTrack?.artists
                  .map((artist) => artist.name)
                  .join(' / '),
          playing: state.isPlaying,
          loading: state.isLoading,
          hasNext: state.queue.length > 1,
          original: state.catalogTrack,
          resource: state.resourceTrack,
        ),
      ),
    );
    final media = MediaQuery.of(context);
    final tokens = NoraTokens.of(context);
    final labelSize = tokens.typo.caption.fontSize ?? 14;
    final scaledLabel = media.textScaler.scale(labelSize);
    final tabHeight = math.max(54.0, scaledLabel * 1.35 + tokens.space.xl);
    final playerHeight = math.max(58.0, 2 * scaledLabel + tokens.space.xl);
    final gap = tokens.space.sm;
    final mini = tokens.components.miniPlayer;
    final coverLeading = tokens.space.md;
    final bottom = media.viewPadding.bottom + gap;
    final hasTrack = player.title != null;
    final tabClearance = hideTabBar ? 0.0 : tabHeight + gap;
    final chromeHeight = tabClearance + (hasTrack ? playerHeight + gap : 0);
    if (media.viewInsets.bottom > 0) return Scaffold(body: shell);

    final route = ModalRoute.of(context);
    final coverAnimation =
        route?.secondaryAnimation ?? kAlwaysDismissedAnimation;

    return Scaffold(
      resizeToAvoidBottomInset: false,
      body: AnimatedBuilder(
        animation: coverAnimation,
        child: MediaQuery(
          data: media.copyWith(
            padding: media.padding.copyWith(bottom: bottom + chromeHeight),
          ),
          child: shell,
        ),
        builder: (context, content) {
          // Detach UIKit glass while a root route covers the shell, including
          // the exit transition where the shell becomes current before it is visible.
          final showChrome =
              route?.isCurrent != false && coverAnimation.isDismissed;
          return Stack(
            fit: StackFit.expand,
            children: [
              content!,
              if (showChrome && hasTrack)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: bottom + tabClearance,
                  child: Center(
                    child: SizedBox(
                      width: noraFloatingCapsuleWidth(context),
                      height: playerHeight,
                      child: Consumer(
                        builder: (context, ref, _) {
                          final artwork = playerArtwork(
                            ref,
                            original: player.original,
                            resource: player.resource,
                          );
                          return Consumer(
                            builder: (context, ref, _) {
                              final playback = ref.watch(
                                playerProvider.select(
                                  (state) => (
                                    trackId:
                                        state.currentTrack?.id ??
                                        state.catalogTrack?.key.toString(),
                                    positionMs:
                                        state
                                            .playbackPosition
                                            ?.inMilliseconds ??
                                        state.progress * 1000,
                                    durationMs:
                                        state.duration?.inMilliseconds ?? 0,
                                    rate: state.catalogTrack == null
                                        ? 1.0
                                        : state.rate,
                                    moving:
                                        state.isPlaying &&
                                        !state.isLoading &&
                                        state.playbackError == null,
                                  ),
                                ),
                              );
                              return IosChrome(
                                key: const ValueKey('ios-player-chrome'),
                                artwork: artwork.image,
                                fallbackArtwork: artwork.fallback,
                                playback: playback,
                                data: {
                                  'mode': 'player',
                                  'title': player.title,
                                  'artist': player.artist,
                                  'playing': player.playing,
                                  'loading': player.loading,
                                  'hasNext': player.hasNext,
                                  'coverLeading': coverLeading,
                                  'coverSize': mini.coverSize,
                                  'coverGap': mini.gap,
                                },
                                onAction: (action) {
                                  switch (action) {
                                    case 'player':
                                      context.push('/player');
                                    case 'toggle':
                                      ref
                                          .read(playerProvider.notifier)
                                          .togglePlay();
                                    case 'next':
                                      ref.read(playerProvider.notifier).next();
                                  }
                                },
                              );
                            },
                          );
                        },
                      ),
                    ),
                  ),
                ),
              if (showChrome && !hideTabBar)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: bottom,
                  child: Center(
                    child: SizedBox(
                      width: noraFloatingCapsuleWidth(context),
                      height: tabHeight,
                      child: IosChrome(
                        key: const ValueKey('ios-tab-chrome'),
                        data: {
                          'mode': 'tabs',
                          'selected': shell.currentIndex,
                          'showIcons': scaledLabel <= labelSize * 1.6,
                        },
                        onAction: (action) {
                          if (action == 'discover') shell.goBranch(0);
                          if (action == 'profile') shell.goBranch(1);
                        },
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

/// 保留各分支的导航栈、滚动位置和 Hero，固定绘制顺序以便淡化中途反转。
class _AnimatedBranchContainer extends StatefulWidget {
  const _AnimatedBranchContainer({
    required this.currentIndex,
    required this.children,
  });

  final int currentIndex;
  final List<Widget> children;

  @override
  State<_AnimatedBranchContainer> createState() =>
      _AnimatedBranchContainerState();
}

class _AnimatedBranchContainerState extends State<_AnimatedBranchContainer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final List<HeroController> _heroControllers;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController.unbounded(
      vsync: this,
      value: widget.currentIndex.toDouble(),
    );
    _heroControllers = List<HeroController>.generate(
      widget.children.length,
      (_) => MaterialApp.createMaterialHeroController(),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.value = widget.currentIndex.toDouble();
    }
  }

  @override
  void didUpdateWidget(covariant _AnimatedBranchContainer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.children.length != _heroControllers.length) {
      while (_heroControllers.length < widget.children.length) {
        _heroControllers.add(MaterialApp.createMaterialHeroController());
      }
      while (_heroControllers.length > widget.children.length) {
        _heroControllers.removeLast().dispose();
      }
    }
    if (widget.currentIndex != oldWidget.currentIndex) {
      final target = widget.currentIndex.toDouble();
      if (MediaQuery.disableAnimationsOf(context)) {
        _controller.value = target;
      } else {
        _controller.animateTo(
          target,
          duration: MotionDurations.tabSwitch,
          curve: MotionCurves.fadeThrough,
        );
      }
    }
  }

  @override
  void dispose() {
    for (final heroController in _heroControllers) {
      heroController.dispose();
    }
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final canvas = NoraTokens.of(context).colors.canvas;

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final position = _controller.value;
        final lower = position.floor();
        final upper = position.ceil();

        return ClipRect(
          child: Stack(
            fit: StackFit.expand,
            children: [
              for (var i = 0; i < widget.children.length; i++)
                _buildBranch(
                  index: i,
                  isVisible: i == lower || i == upper,
                  opacity: i <= lower ? 1.0 : (position - lower).clamp(0.0, 1.0),
                  canvas: canvas,
                  child: widget.children[i],
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildBranch({
    required int index,
    required bool isVisible,
    required double opacity,
    required Color canvas,
    required Widget child,
  }) {
    final isCurrent = index == widget.currentIndex;

    return Offstage(
      offstage: !isCurrent && !isVisible,
      child: IgnorePointer(
        ignoring: !isCurrent,
        child: ExcludeFocus(
          excluding: !isCurrent,
          child: TickerMode(
            enabled: isCurrent,
            child: ExcludeSemantics(
              excluding: !isCurrent,
              child: HeroControllerScope(
                controller: _heroControllers[index],
                child: Opacity(
                  opacity: opacity,
                  alwaysIncludeSemantics: isCurrent,
                  child: RepaintBoundary(
                    child: ColoredBox(color: canvas, child: child),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
