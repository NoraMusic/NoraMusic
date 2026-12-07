import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:liquid_glass_easy/liquid_glass_easy.dart';
import 'package:noramusic/core/platform/app_platform.dart';
import 'package:noramusic/designsystem/animations/nora_page_routes.dart';
import 'package:noramusic/designsystem/animations/nora_motion.dart';
import 'package:noramusic/theme/tokens/playlist_detail_tokens.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';
import 'package:noramusic/features/album/presentation/album_page.dart';
import 'package:noramusic/features/artist/presentation/artist_page.dart';
import 'package:noramusic/features/discover/presentation/discover_page.dart';
import 'package:noramusic/features/discover/presentation/discover_subpages.dart';
import 'package:noramusic/features/library/presentation/library_page.dart';
import 'package:noramusic/features/library/presentation/offline_page.dart';
import 'package:noramusic/features/player/presentation/global_player_bar.dart';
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
import 'package:noramusic/features/settings/presentation/settings_state.dart';
import 'package:noramusic/features/settings/presentation/system_pages.dart';
import 'package:noramusic/features/settings/presentation/remaining_pages.dart';
import 'package:noramusic/features/settings/presentation/missing_pages.dart';
import 'package:noramusic/features/settings/presentation/notifications_page.dart';
import 'package:noramusic/features/cloud/presentation/cloud_pages.dart';
import 'package:noramusic/features/together/presentation/together_page.dart';
import 'package:noramusic/features/together/presentation/room_pages.dart';
import 'package:noramusic/designsystem/glass/glass_bottom_bar.dart';
import 'package:noramusic/designsystem/glass/nora_floating_chrome.dart';
import 'package:noramusic/designsystem/glass/nora_liquid_glass.dart';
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
                  child: _buildTabShell(state, navigationShell),
                )
              : null,
          builder: (_, state, navigationShell) =>
              _buildTabShell(state, navigationShell),
          navigatorContainerBuilder: (_, navigationShell, children) =>
              _AnimatedBranchContainer(
                navigationShell: navigationShell,
                children: children,
              ),
          branches: [
            StatefulShellBranch(
              navigatorKey: discoverKey,
              initialLocation: AppRoutePaths.discover,
              routes: [
                GoRoute(
                  path: AppRoutePaths.discover,
                  name: 'discover',
                  builder: (_, _) => const DiscoverPage(),
                  routes: [
                    _page(
                      'playlists',
                      'discoverPlaylists',
                      '推荐歌单',
                      AppRoutePaths.discover,
                      builder: (_, state) => DiscoverPlaylistsPage(
                        initialCategory: state.uri.queryParameters['category'],
                        initialCategorySource: state.uri.queryParameters['source'],
                      ),
                    ),
                    _page(
                      'charts',
                      'discoverCharts',
                      '排行榜',
                      AppRoutePaths.discover,
                      builder: (_, _) => const DiscoverChartsPage(),
                    ),
                  ],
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

  static Widget _buildTabShell(
    GoRouterState state,
    StatefulNavigationShell shell,
  ) {
    final name = state.topRoute?.name;
    final isHomeRoot = name == 'discover' || name == 'profile';
    return _HomeTabShell(
      shell: shell,
      isHomeRoot: isHomeRoot,
      hideTabBar: name == _offlineRouteName,
      usePlaylistGrid: name == _playlistRouteName,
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

/// 全应用分支页面统一共用的液态玻璃悬浮底栏与迷你播放器壳层。
class _HomeTabShell extends ConsumerStatefulWidget {
  const _HomeTabShell({
    required this.shell,
    this.isHomeRoot = true,
    this.hideTabBar = false,
    this.usePlaylistGrid = false,
  });

  final StatefulNavigationShell shell;
  final bool isHomeRoot;
  final bool hideTabBar;
  final bool usePlaylistGrid;

  @override
  ConsumerState<_HomeTabShell> createState() => _HomeTabShellState();
}

class _HomeTabShellState extends ConsumerState<_HomeTabShell> {
  static const _collapseThreshold = 24.0;
  static const _expandThreshold = 16.0;
  static const _topExpandOffset = 10.0;
  static const _toggleCooldown = Duration(milliseconds: 180);
  static const _dockCurve = Cubic(0.22, 1.0, 0.36, 1.0);
  static const _dockDuration = Duration(milliseconds: 380);

  bool _compact = false;
  double _distance = 0;
  ScrollDirection _direction = ScrollDirection.idle;
  ScrollDirection _lastDirection = ScrollDirection.idle;
  DateTime? _lastToggleAt;

  @override
  void didUpdateWidget(covariant _HomeTabShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.shell.currentIndex != widget.shell.currentIndex) {
      _compact = false;
      _resetScroll();
    }
  }

  void _resetScroll() {
    _direction = ScrollDirection.idle;
    _lastDirection = ScrollDirection.idle;
    _distance = 0;
  }

  void _setCompact(bool next, {bool bypassCooldown = false}) {
    if (_compact == next) return;
    final now = DateTime.now();
    if (!bypassCooldown &&
        _lastToggleAt != null &&
        now.difference(_lastToggleAt!) < _toggleCooldown) {
      return;
    }
    _lastToggleAt = now;
    _distance = 0;
    setState(() => _compact = next);
  }

  void _expandDock() {
    _resetScroll();
    _setCompact(false, bypassCooldown: true);
  }

  bool _onScroll(ScrollNotification notification) {
    if (notification.depth != 0 || notification.metrics.axis != Axis.vertical) {
      return false;
    }
    switch (notification) {
      case UserScrollNotification(:final direction):
        _direction = direction;
        if (direction != ScrollDirection.idle && _lastDirection != direction) {
          _distance = 0;
          _lastDirection = direction;
        }
      case ScrollUpdateNotification(:final metrics, :final scrollDelta):
        if (_compact && metrics.pixels <= _topExpandOffset) {
          _setCompact(false, bypassCooldown: true);
          return false;
        }
        // 忽略顶部/底部回弹（Overscroll/Bounce）阶段的位移，避免底部栏抽搐。
        if (metrics.outOfRange) return false;
        final rawDelta = scrollDelta ?? 0;
        if (rawDelta.abs() < 0.5) return false;
        double withinContent(double offset) =>
            offset.clamp(metrics.minScrollExtent, metrics.maxScrollExtent);
        final delta =
            withinContent(metrics.pixels) -
            withinContent(metrics.pixels - rawDelta);
        if (delta.abs() < 0.5) return false;

        final movingUp = delta < 0;
        final nextDirection = movingUp
            ? ScrollDirection.forward
            : ScrollDirection.reverse;
        if (_lastDirection != nextDirection) {
          _distance = 0;
          _lastDirection = nextDirection;
        }
        if (_direction == ScrollDirection.idle || _direction == nextDirection) {
          _distance += delta.abs();
        }
        if (_compact && movingUp && _distance >= _expandThreshold) {
          _setCompact(false);
        } else if (!_compact &&
            !movingUp &&
            metrics.pixels > _topExpandOffset &&
            _distance >= _collapseThreshold) {
          _setCompact(true);
        }
      case ScrollEndNotification():
        _direction = ScrollDirection.idle;
        _distance = 0;
    }
    return false;
  }

  void _activateTab(int index) {
    if (_compact) _setCompact(false, bypassCooldown: true);
    _resetScroll();
    if (index != widget.shell.currentIndex) widget.shell.goBranch(index);
  }

  @override
  Widget build(BuildContext context) {
    final hasTrack = ref.watch(
      playerProvider.select(
        (s) => s.currentTrack != null || s.catalogTrack != null,
      ),
    );
    final animate = noraAllowsMotion(context, ref);
    final tokens = NoraThemeTokens.of(context);
    final space = tokens.space;
    final media = MediaQuery.of(context);
    final showChrome = !widget.hideTabBar || hasTrack;
    double lineHeight(TextStyle style) =>
        media.textScaler.scale(style.fontSize!) * (style.height ?? 1.2);
    final tabHeight = math.max(
      tokens.heights.navBar,
      tokens.heights.iconLg +
          1 +
          space.xxs +
          lineHeight(tokens.typo.label) +
          space.md,
    );
    final playerHeight = math.max(
      52.0,
      lineHeight(tokens.typo.body) + space.lg,
    );
    final dockGap = space.sm;
    final safeBottom = math.max(media.padding.bottom, media.viewPadding.bottom);
    final bottom = safeBottom > 0 ? math.max(12.0, safeBottom - 14.0) : 10.0;
    final canvas = tokens.colors.canvas;
    final dockInsets = widget.usePlaylistGrid
        ? NoraPlaylistDetailTokens.pageInsets +
              EdgeInsets.only(
                left: media.padding.left,
                right: media.padding.right,
              )
        : NoraFloatingHeader.contentInsetsOf(context);
    final expandedClearance = !showChrome
        ? 0.0
        : widget.hideTabBar
        ? bottom + playerHeight
        : bottom +
              NoraFloatingDock.heightAt(
                progress: 0,
                tabHeight: tabHeight,
                gap: dockGap,
                playerHeight: hasTrack ? playerHeight : null,
              );

    return NoraFloatingGlassScope(
      mode: NoraFloatingGlassMode.liquid,
      child: Scaffold(
        resizeToAvoidBottomInset: false,
        body: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: (!widget.hideTabBar && _compact) ? 1 : 0),
          duration: animate ? _dockDuration : Duration.zero,
          curve: _dockCurve,
          child: NotificationListener<ScrollNotification>(
            onNotification: _onScroll,
            child: widget.shell,
          ),
          builder: (context, progress, content) {
            final wrappedContent = widget.isHomeRoot || !showChrome
                ? content!
                : MediaQuery(
                    data: media.copyWith(
                      padding: media.padding.copyWith(
                        bottom: expandedClearance + space.md,
                      ),
                    ),
                    child: content!,
                  );
            return Stack(
              fit: StackFit.expand,
              children: [
                NoraFloatingDockClearance(
                  height: expandedClearance,
                  child: wrappedContent,
                ),
                if (showChrome)
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    child: Stack(
                      alignment: Alignment.bottomCenter,
                      clipBehavior: Clip.none,
                      children: [
                        // 底部软羽化滚动边缘（Scroll Edge Effect）：
                        // 替代 98% 不透明底色遮罩，让滚动内容自然虚化并穿过液态玻璃底栏。
                        Positioned.fill(
                          top: -space.lg,
                          child: IgnorePointer(
                            child: NoraGlassEffectsScope.enabledOf(context)
                                ? LiquidGlassScrollEdge(
                                    edge: LiquidGlassEdge.bottom,
                                    color: canvas.withValues(
                                      alpha:
                                          tokens.brightness == Brightness.dark
                                          ? 0.30
                                          : 0.24,
                                    ),
                                    blur: 5.0,
                                    curve: Curves.easeInCubic,
                                    blurCurve:
                                        LiquidGlassScrollEdge.defaultBlurCurve,
                                    style: LiquidGlassScrollEdgeStyle.soft,
                                  )
                                : DecoratedBox(
                                    decoration: BoxDecoration(
                                      gradient: LinearGradient(
                                        begin: Alignment.topCenter,
                                        end: Alignment.bottomCenter,
                                        colors: [
                                          canvas.withValues(alpha: 0),
                                          canvas.withValues(alpha: 0.92),
                                          canvas,
                                        ],
                                        stops: const [0, 0.55, 1],
                                      ),
                                    ),
                                  ),
                          ),
                        ),
                        Padding(
                          padding: dockInsets.copyWith(bottom: bottom),
                          child: widget.hideTabBar
                              ? SizedBox(
                                  height: playerHeight,
                                  child: GlobalPlayerBar(
                                    fillWidth: true,
                                    shellChrome: true,
                                    glassHeight: playerHeight,
                                  ),
                                )
                              : NoraFloatingDock(
                                  progress: progress,
                                  tabHeight: tabHeight,
                                  playerHeight: playerHeight,
                                  selectedIndex: widget.shell.currentIndex,
                                  onChanged: _activateTab,
                                  onExpand: _expandDock,
                                  playerBuilder: hasTrack
                                      ? (compactProgress, height) =>
                                            GlobalPlayerBar(
                                              fillWidth: true,
                                              shellChrome: true,
                                              compactProgress: compactProgress,
                                              glassHeight: height,
                                            )
                                      : null,
                                ),
                        ),
                      ],
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// 保留各分支的导航栈、滚动位置和 Hero，切 Tab 时直接切换而不套整页 Opacity saveLayer，
/// 避免 Android Impeller 上叠加 ImageFiltered/BackdropFilter 时出现整页图片闪烁与重影。
/// 当「首页左右滑动」开启且当前处于主 Tab 根页面时，支持左右滑动切换 Tab。
class _AnimatedBranchContainer extends ConsumerStatefulWidget {
  const _AnimatedBranchContainer({
    required this.navigationShell,
    required this.children,
  });

  final StatefulNavigationShell navigationShell;
  final List<Widget> children;

  @override
  ConsumerState<_AnimatedBranchContainer> createState() =>
      _AnimatedBranchContainerState();
}

class _AnimatedBranchContainerState
    extends ConsumerState<_AnimatedBranchContainer> {
  static const _edgeExclusion = 24.0;
  static const _swipeDistanceThreshold = 64.0;
  static const _swipeVelocityThreshold = 420.0;
  static const _maxPreviewShift = 18.0;

  late final List<HeroController> _heroControllers;
  bool _trackingSwipe = false;
  double _dragDelta = 0.0;

  int get _currentIndex => widget.navigationShell.currentIndex;

  @override
  void initState() {
    super.initState();
    _heroControllers = List<HeroController>.generate(
      widget.children.length,
      (_) => MaterialApp.createMaterialHeroController(),
    );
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
    if (oldWidget.navigationShell.currentIndex != _currentIndex &&
        _dragDelta != 0.0) {
      _dragDelta = 0.0;
      _trackingSwipe = false;
    }
  }

  @override
  void dispose() {
    for (final heroController in _heroControllers) {
      heroController.dispose();
    }
    super.dispose();
  }

  bool _canSwipeCurrentBranch() {
    final branches = widget.navigationShell.route.branches;
    if (_currentIndex < 0 || _currentIndex >= branches.length) return false;
    final navigator = branches[_currentIndex].navigatorKey.currentState;
    return navigator == null || !navigator.canPop();
  }

  void _onHorizontalDragStart(DragStartDetails details) {
    final width = MediaQuery.sizeOf(context).width;
    final dx = details.globalPosition.dx;
    // 避开屏幕左右系统返回边缘，且仅在主 Tab 根页面启用。
    if (dx < _edgeExclusion ||
        dx > width - _edgeExclusion ||
        !_canSwipeCurrentBranch()) {
      _trackingSwipe = false;
      return;
    }
    _trackingSwipe = true;
    _dragDelta = 0.0;
  }

  void _onHorizontalDragUpdate(DragUpdateDetails details) {
    if (!_trackingSwipe) return;
    final nextDelta = _dragDelta + details.delta.dx;
    final canGoNext = _currentIndex < widget.children.length - 1;
    final canGoPrev = _currentIndex > 0;
    final clamped = nextDelta.clamp(
      canGoNext ? -180.0 : 0.0,
      canGoPrev ? 180.0 : 0.0,
    );
    if ((clamped - _dragDelta).abs() > 0.5) {
      setState(() => _dragDelta = clamped);
    }
  }

  void _onHorizontalDragEnd(DragEndDetails details) {
    if (!_trackingSwipe) return;
    final delta = _dragDelta;
    final velocity = details.primaryVelocity ?? 0.0;
    _trackingSwipe = false;
    if (_dragDelta != 0.0) {
      setState(() => _dragDelta = 0.0);
    }

    int? target;
    if ((delta <= -_swipeDistanceThreshold ||
            velocity <= -_swipeVelocityThreshold) &&
        _currentIndex < widget.children.length - 1) {
      target = _currentIndex + 1;
    } else if ((delta >= _swipeDistanceThreshold ||
            velocity >= _swipeVelocityThreshold) &&
        _currentIndex > 0) {
      target = _currentIndex - 1;
    }
    if (target != null) {
      widget.navigationShell.goBranch(target);
    }
  }

  void _onHorizontalDragCancel() {
    if (!_trackingSwipe && _dragDelta == 0.0) return;
    _trackingSwipe = false;
    setState(() => _dragDelta = 0.0);
  }

  @override
  Widget build(BuildContext context) {
    final canvas = NoraTokens.of(context).colors.canvas;
    final homeSwipe = ref.watch(settingsProvider.select((s) => s.homeSwipe));
    final previewShift = (_dragDelta * 0.14).clamp(
      -_maxPreviewShift,
      _maxPreviewShift,
    );

    Widget content = ClipRect(
      child: Stack(
        fit: StackFit.expand,
        children: [
          for (var i = 0; i < widget.children.length; i++)
            _buildBranch(
              index: i,
              canvas: canvas,
              shiftX: i == _currentIndex ? previewShift : 0.0,
              child: widget.children[i],
            ),
        ],
      ),
    );

    if (homeSwipe && widget.children.length > 1) {
      content = GestureDetector(
        behavior: HitTestBehavior.translucent,
        onHorizontalDragStart: _onHorizontalDragStart,
        onHorizontalDragUpdate: _onHorizontalDragUpdate,
        onHorizontalDragEnd: _onHorizontalDragEnd,
        onHorizontalDragCancel: _onHorizontalDragCancel,
        child: content,
      );
    }
    return content;
  }

  Widget _buildBranch({
    required int index,
    required Color canvas,
    required double shiftX,
    required Widget child,
  }) {
    final isCurrent = index == _currentIndex;
    Widget page = ColoredBox(color: canvas, child: child);
    if (shiftX != 0.0) {
      page = Transform.translate(offset: Offset(shiftX, 0), child: page);
    }

    return Offstage(
      offstage: !isCurrent,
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
                child: RepaintBoundary(child: page),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
