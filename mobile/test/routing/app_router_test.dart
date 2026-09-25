import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/designsystem/nora_theme.dart';
import 'package:noramusic/infrastructure/persistence/app_database.dart';
import 'package:noramusic/infrastructure/persistence/persistence_providers.dart';
import 'package:noramusic/routing/app_router.dart';
import 'package:noramusic/routing/route_ids.dart';

void main() {
  Future<GoRouter> mount(WidgetTester tester, String location) async {
    final router = AppRouter.create(initialLocation: location);
    await tester.pumpWidget(
      ProviderScope(
        // 音源管理页会引导读取脚本记录；用内存库替换，避免依赖 path_provider
        // 且让首帧加载立即完成，pumpAndSettle 不会卡在不确定进度指示器上。
        overrides: [
          appDatabaseProvider.overrideWithValue(
            AppDatabase.forTesting(NativeDatabase.memory()),
          ),
        ],
        child: MaterialApp.router(
          theme: NoraTheme.light,
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();
    return router;
  }

  testWidgets('all designed paths resolve to their route destinations', (
    tester,
  ) async {
    final destinations = <String, String>{
      '/discover': 'discover',
      '/library': 'library',
      '/together': 'together',
      '/profile': 'profile',
      '/search?q=anything&source=kw': 'search',
      RouteIds.artist('kw', 'artist-42'): 'artist',
      RouteIds.album('kw', 'album-42'): 'album',
      RouteIds.playlist('kw:playlist-42'): 'playlist',
      '/player': 'player',
      '/player/queue': 'playerQueue',
      '/player/lyrics': 'playerLyrics',
      '/library/favorites': 'favorites',
      '/library/playlists': 'userPlaylists',
      '/library/playlists/import': 'playlistImport',
      '/library/playlists/refresh': 'playlistRefresh',
      '/library/local': 'localMusic',
      '/library/recent': 'recent',
      '/library/downloads': 'downloads',
      '/together/create': 'roomCreate',
      '/together/join': 'roomJoin',
      '/together/recent': 'recentRooms',
      RouteIds.room('room-42'): 'room',
      '${RouteIds.room('room-42')}/settings': 'roomSettings',
      '/account': 'account',
      '/account/profile': 'accountProfile',
      '/account/server': 'accountServer',
      '/account/sync': 'accountSync',
      '/settings': 'settings',
      '/settings/search?q=audio': 'settingsSearch',
      '/settings/navigation': 'navigationSettings',
      '/settings/sources': 'sources',
      '/settings/lx-sync': 'lxSync',
      '/settings/storage': 'storage',
      '/settings/directories': 'directories',
      '/settings/permissions': 'permissions',
      '/settings/maintenance': 'maintenance',
      '/settings/update': 'update',
      '/settings/effects': 'effects',
      '/settings/output': 'output',
      '/settings/floating-lyrics': 'floatingLyrics',
      '/settings/bluetooth-lyrics': 'bluetoothLyrics',
      '/recognition': 'recognition',
      '/assistant': 'assistant',
      '/assistant/settings': 'assistantSettings',
      '/assistant/tools': 'assistantTools',
      '/share/create': 'shareCreate',
      RouteIds.share('share-42'): 'share',
      '/cast': 'cast',
      '/drive-mode': 'driveMode',
      RouteIds.trackInfo('kw', 'track/42'): 'songInfo',
    };
    expect(destinations, hasLength(50));

    for (final entry in destinations.entries) {
      final router = await mount(tester, entry.key);
      if (entry.value == 'discover') {
        expect(
          find.byKey(const ValueKey('route-discover')),
          findsOneWidget,
          reason: entry.key,
        );
      } else {
        expect(
          find.byKey(ValueKey('route-${entry.value}')),
          findsOneWidget,
          reason: entry.key,
        );
      }
      expect(
        find.byKey(const ValueKey('route-error')),
        findsNothing,
        reason: entry.key,
      );
      await tester.pumpWidget(const SizedBox.shrink());
      router.dispose();
    }
  });

  testWidgets('invalid IDs, invalid source and unknown paths show errors', (
    tester,
  ) async {
    for (final location in [
      '/artist/display-name',
      '/album/kw%3A',
      '/playlist/display-name',
      '/together/room/bad%20id',
      '/share/bad%20id',
      '/song/display-name/info',
      '/search?source=UPPER',
      '/unknown/path',
    ]) {
      final router = await mount(tester, location);
      expect(
        find.byKey(const ValueKey('route-error')),
        findsOneWidget,
        reason: location,
      );
      expect(find.byKey(const ValueKey('route-discover')), findsNothing, reason: location);
      await tester.pumpWidget(const SizedBox.shrink());
      router.dispose();
    }
  });

  testWidgets('tab switches preserve independent detail stacks and back', (
    tester,
  ) async {
    final router = await mount(tester, '/discover');
    router.push(RouteIds.artist('kw', 'artist-42'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('route-artist')), findsOneWidget);

    await tester.tap(find.text('音乐库').last);
    await tester.pumpAndSettle();
    router.push('/library/favorites');
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('route-favorites')), findsOneWidget);

    await tester.tap(find.text('发现').last);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('route-artist')), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('route-discover')), findsOneWidget);

    await tester.tap(find.text('音乐库').last);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('route-favorites')), findsOneWidget);
    router.dispose();
  });

  testWidgets('room back requires leave confirmation', (tester) async {
    final router = await mount(tester, '/together');
    router.push(RouteIds.room('room-42'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('发现').last);
    await tester.pumpAndSettle();
    expect(find.text('离开房间？'), findsNothing);
    await tester.tap(find.text('一起听').last);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('route-room')), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('离开房间？'), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('route-room')), findsOneWidget);

    await tester.tap(find.byTooltip('返回'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('离开'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('route-together')), findsOneWidget);
    router.dispose();
  });

  testWidgets('root system back does not redirect to another tab', (
    tester,
  ) async {
    final router = await mount(tester, '/discover');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('route-discover')), findsOneWidget);
    expect(find.byKey(const ValueKey('route-error')), findsNothing);
    router.dispose();
  });

  testWidgets('direct detail and unknown links have a usable return path', (
    tester,
  ) async {
    var router = await mount(tester, RouteIds.artist('kw', 'artist-42'));
    await tester.tap(find.byTooltip('返回'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('route-discover')), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    router.dispose();

    router = await mount(tester, '/settings/navigation');
    await tester.tap(find.byTooltip('返回'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('route-settings')), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    router.dispose();

    router = await mount(tester, '/not-a-page');
    await tester.tap(find.widgetWithText(FilledButton, '返回'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('route-discover')), findsOneWidget);
    router.dispose();
  });

  testWidgets('system back from a cold-start detail uses its fallback', (
    tester,
  ) async {
    var router = await mount(tester, RouteIds.artist('kw', 'artist-42'));
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('route-discover')), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    router.dispose();

    router = await mount(tester, '/not-a-page');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('route-discover')), findsOneWidget);
    router.dispose();
  });
}
