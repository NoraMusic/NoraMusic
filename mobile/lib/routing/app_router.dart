import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:liquid_glass_easy/liquid_glass_easy.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';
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
        GoRoute(path: '/agent', builder: (_, _) => const AgentAssistantPage()),
        // 一起听已移出底部导航，作为根级推入页面，入口在「我的 → 离线随身听」下方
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
          builder: (_, _, navigationShell) => _TabShell(shell: navigationShell),
          navigatorContainerBuilder: (context, navigationShell, children) =>
              _AnimatedBranchContainer(
                currentIndex: navigationShell.currentIndex,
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
                      'offlineListening',
                      '离线随身听',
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
          transitionDuration: const Duration(milliseconds: 350),
          reverseTransitionDuration: const Duration(milliseconds: 280),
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
    GlobalKey<NavigatorState>? parentNavigatorKey,
    required Widget Function(BuildContext, GoRouterState) builder,
    List<RouteBase> routes = const [],
    Duration transitionDuration = const Duration(milliseconds: 260),
    Duration reverseTransitionDuration = const Duration(milliseconds: 210),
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
        transitionsBuilder: modalFromBottom
            ? _modalUpTransition
            : _slideTransition,
        transitionDuration: transitionDuration,
        reverseTransitionDuration: reverseTransitionDuration,
      );
    },
  );

  static const Curve _appleOutCurve = Cubic(0.32, 0.72, 0.0, 1.0);

  /// 页面转场动画：纯 GPU 合成层 Cupertino 式水平推入（无 SaveLayer 透明穿透与下层重复重绘）。
  static Widget _slideTransition(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (MediaQuery.disableAnimationsOf(context)) {
      return child;
    }

    final curved = CurvedAnimation(
      parent: animation,
      curve: _appleOutCurve,
      reverseCurve: Curves.easeInCubic,
    );

    final enterSlide = Tween<Offset>(
      begin: const Offset(1.0, 0.0),
      end: Offset.zero,
    ).animate(curved);

    return RepaintBoundary(
      child: SlideTransition(
        position: enterSlide,
        child: AnimatedBuilder(
          animation: curved,
          builder: (context, inner) {
            final shadowAlpha = (0.10 * (1.0 - (curved.value - 0.85).clamp(0.0, 0.15) / 0.15))
                .clamp(0.0, 0.10);
            if (curved.value >= 0.999 || curved.value <= 0.001) {
              return inner!;
            }
            return DecoratedBox(
              decoration: BoxDecoration(
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: shadowAlpha),
                    blurRadius: 18,
                    offset: const Offset(-4, 0),
                  ),
                ],
              ),
              child: inner,
            );
          },
          child: child,
        ),
      ),
    );
  }

  /// 全屏播放器模态展开转场：纯 GPU 合成层底部顺滑推入（无缩放重栅格化与 SaveLayer 闪烁）。
  static Widget _modalUpTransition(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (MediaQuery.disableAnimationsOf(context)) {
      return child;
    }

    final curved = CurvedAnimation(
      parent: animation,
      curve: _appleOutCurve,
      reverseCurve: Curves.easeInCubic,
    );

    final slide = Tween<Offset>(
      begin: const Offset(0.0, 1.0),
      end: Offset.zero,
    ).animate(curved);

    return RepaintBoundary(
      child: SlideTransition(
        position: slide,
        child: child,
      ),
    );
  }

  /// 一起听房间路由：先校验房间 ID 合法，再进入承接重连逻辑的房间路由页。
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

/// 底部 tab 脚手架：承载 shell 分支堆栈，并挂上真 Shader 液态玻璃双层胶囊（迷你播放条 + 3D 水滴导航栏）。
class _TabShell extends ConsumerWidget {
  const _TabShell({required this.shell});

  final StatefulNavigationShell shell;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hasTrack = ref.watch(
      playerProvider.select(
        (s) => s.currentTrack != null || s.catalogTrack != null,
      ),
    );
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final mq = MediaQuery.of(context);
    final padBottom = mq.padding.bottom;
    final chromeClearance = hasTrack ? 134.0 : 72.0;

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
    );
    final isFlutterTest =
        !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');

    final scrollEdge = Positioned(
      left: 0,
      right: 0,
      bottom: 0,
      height: padBottom + (hasTrack ? 148.0 : 88.0),
      child: IgnorePointer(
        child: LiquidGlassScrollEdge(
          edge: LiquidGlassEdge.bottom,
          blur: isFlutterTest ? 0 : 2.0,
          color: (isDark ? const Color(0xFF090B10) : const Color(0xFFF4F6FA))
              .withValues(alpha: isDark ? 0.28 : 0.14),
        ),
      ),
    );

    final bodyWithEdge = Stack(
      fit: StackFit.expand,
      children: [paddedShell, scrollEdge],
    );

    final playerSlot = Positioned(
      left: 0,
      right: 0,
      bottom: padBottom + 56 + 10 + 8,
      child: const Material(
        type: MaterialType.transparency,
        child: GlobalPlayerBar(),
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
            left: 0,
            right: 0,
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

/// 底部 Tab 分支切换容器：
/// 保持各分支在 `Stack` 中的固定槽位与滚动状态，直接通过 `Offstage` + `TickerMode`
/// 切换，避免全屏 `Opacity` SaveLayer 与横移在液态玻璃下产生闪烁。
class _AnimatedBranchContainer extends StatelessWidget {
  const _AnimatedBranchContainer({
    required this.currentIndex,
    required this.children,
  });

  final int currentIndex;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        for (var i = 0; i < children.length; i++)
          Offstage(
            offstage: i != currentIndex,
            child: IgnorePointer(
              ignoring: i != currentIndex,
              child: TickerMode(
                enabled: i == currentIndex,
                child: children[i],
              ),
            ),
          ),
      ],
    );
  }
}
