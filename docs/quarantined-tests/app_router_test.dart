import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/designsystem/nora_theme.dart';
import 'package:noramusic/designsystem/source_chip.dart';
import 'package:noramusic/infrastructure/persistence/app_database.dart';
import 'package:noramusic/infrastructure/persistence/persistence_providers.dart';
import 'package:noramusic/routing/app_router.dart';
import 'package:noramusic/routing/route_ids.dart';
import 'package:noramusic/routing/route_manifest.dart';
import 'package:noramusic/data/cloud/cloud_repository.dart';
import 'package:noramusic/data/cloud/cloud_store.dart';
import 'package:noramusic/data/services/third_party_repository.dart';
import 'package:noramusic/data/catalog/catalog_providers.dart';
import 'package:noramusic/domain/models/song_key.dart';

import '../../mobile/test/cloud/test_support.dart';
import '../../mobile/test/support/catalog_test_doubles.dart';

import '../../mobile/test/features/together/room_test_doubles.dart';

void main() {
  late CloudRepository cloud;
  late ThirdPartyRepository thirdParty;
  late AppDatabase database;
  setUp(() async {
    final secrets = MemorySecrets();
    cloud = CloudRepository(CloudStore(NativeDatabase.memory()), secrets);
    thirdParty = ThirdPartyRepository(secrets);
    database = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(database.close);
    await cloud.ready;
    await cloud.localPlaylists();
    addTearDown(cloud.dispose);
    addTearDown(thirdParty.dispose);
  });
  Future<GoRouter> mount(WidgetTester tester, String location) async {
    final router = AppRouter.create(initialLocation: location);
    await tester.pumpWidget(
      ProviderScope(
        // 音源管理页会引导读取脚本记录；用内存库替换，避免依赖 path_provider
        // 且让首帧加载立即完成，pumpAndSettle 不会卡在不确定进度指示器上。
        // 房间路由需要一个在线会话才能渲染 RoomPage，用测试替身注入 room-42。
        overrides: [
          cloudRepositoryProvider.overrideWithValue(cloud),
          thirdPartyProvider.overrideWithValue(thirdParty),
          appDatabaseProvider.overrideWithValue(database),
          musicPlatformStrategiesProvider.overrideWithValue([
            RecordingPlatformStrategy(platform: SourceCode.kw),
          ]),
          ...roomSessionOverrides(roomId: 'room-42'),
        ],
        child: MaterialApp.router(theme: NoraTheme.light, routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
    return router;
  }

  testWidgets('all designed paths resolve to their route destinations', (
    tester,
  ) async {
    expect(RouteManifest.reachableRoutes, hasLength(50));

    for (final entry in RouteManifest.reachableRoutes) {
      final router = await mount(tester, entry.location);
      if (entry.routeKey == 'discover') {
        expect(
          find.byKey(const ValueKey('route-discover')),
          findsOneWidget,
          reason: entry.location,
        );
      } else {
        expect(
          find.byKey(ValueKey('route-${entry.routeKey}')),
          findsOneWidget,
          reason: entry.location,
        );
      }
      expect(
        find.byKey(const ValueKey('route-error')),
        findsNothing,
        reason: entry.location,
      );
      await tester.pumpWidget(const SizedBox.shrink());
      router.dispose();
    }
  });

  test('prototype registry has a complete production route mapping', () {
    final mappings = RouteManifest.prototypeMappings;
    expect(mappings, hasLength(48));
    expect(
      mappings.map((mapping) => mapping.prototypeId).toSet(),
      hasLength(mappings.length),
    );
    expect(
      mappings.map((mapping) => mapping.path).toSet(),
      hasLength(mappings.length),
    );
    expect(
      mappings.map((mapping) => mapping.location).toSet(),
      hasLength(mappings.length),
    );
    expect(
      mappings.map((mapping) => mapping.routeKey).toSet(),
      hasLength(mappings.length),
    );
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
      expect(
        find.byKey(const ValueKey('route-discover')),
        findsNothing,
        reason: location,
      );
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
    expect(find.text('退出房间页面？'), findsNothing);
    await tester.tap(find.text('一起听').last);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('route-room')), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('退出房间页面？'), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('route-room')), findsOneWidget);

    await tester.tap(find.byTooltip('返回'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('退出'));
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

  for (final page in ['discover', 'search']) {
    testWidgets('$page source selection dismisses only the root sheet', (
      tester,
    ) async {
      final router = await mount(tester, '/discover');
      addTearDown(router.dispose);
      if (page == 'search') {
        router.go('/search');
        await tester.pumpAndSettle();
      }
      final pageKey = ValueKey('route-$page');
      final chip = find.byType(SourceChip);
      final sheet = find.byType(BottomSheet);

      await tester.tap(chip);
      await tester.pumpAndSettle();
      await tester.tap(find.descendant(of: sheet, matching: find.text('酷我')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(sheet, findsNothing);
      expect(find.byKey(pageKey), findsOneWidget);
      expect(tester.widget<SourceChip>(chip).value, 'kw');
      expect(router.routeInformationProvider.value.uri.path, '/$page');

      // A second opening and selection must still leave the page mounted.
      await tester.tap(chip);
      await tester.pumpAndSettle();
      final choice = find.descendant(of: sheet, matching: find.text('酷狗'));
      await tester.tap(choice);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(sheet, findsNothing);
      expect(find.byKey(pageKey), findsOneWidget);
      expect(tester.widget<SourceChip>(chip).value, 'kg');

      await tester.tap(chip);
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(sheet, findsNothing);
      expect(find.byKey(pageKey), findsOneWidget);
      expect(tester.widget<SourceChip>(chip).value, 'kg');

      if (page == 'search') {
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('route-discover')), findsOneWidget);
      }
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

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

  testWidgets(
    'cold-start room settings and player output return to their parent',
    (tester) async {
      var router = await mount(tester, '/together/room/room-42/settings');
      await tester.tap(find.byTooltip('返回'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('route-room')), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      router.dispose();

      router = await mount(tester, '/player/output');
      await tester.tap(find.byTooltip('返回'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('route-player')), findsOneWidget);
      router.dispose();
    },
  );
}
