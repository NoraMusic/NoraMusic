import 'package:flutter/material.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/designsystem/nora_theme.dart';
import 'package:noramusic/routing/app_router.dart';
import 'package:noramusic/routing/route_ids.dart';
import 'package:noramusic/routing/route_manifest.dart';
import 'package:noramusic/data/cloud/cloud_repository.dart';
import 'package:noramusic/data/cloud/cloud_store.dart';
import 'package:noramusic/data/services/third_party_repository.dart';

import '../cloud/test_support.dart';

void main() {
  late CloudRepository cloud;
  late ThirdPartyRepository thirdParty;
  setUp(() async {
    final secrets = MemorySecrets();
    cloud = CloudRepository(CloudStore(NativeDatabase.memory()), secrets);
    thirdParty = ThirdPartyRepository(secrets);
    await cloud.ready;
    await cloud.localPlaylists();
    addTearDown(cloud.dispose);
    addTearDown(thirdParty.dispose);
  });
  Future<GoRouter> mount(WidgetTester tester, String location) async {
    final router = AppRouter.create(initialLocation: location);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          cloudRepositoryProvider.overrideWithValue(cloud),
          thirdPartyProvider.overrideWithValue(thirdParty),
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
