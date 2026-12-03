import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/designsystem/ambient_blobs.dart';
import 'package:noramusic/designsystem/animations/nora_hero.dart';
import 'package:noramusic/designsystem/animations/nora_page_routes.dart';
import 'package:noramusic/designsystem/glass/glass_bottom_bar.dart';
import 'package:noramusic/designsystem/glass/nora_glass_app_bar.dart';
import 'package:noramusic/designsystem/nora_backdrop.dart';
import 'package:noramusic/designsystem/nora_buttons.dart';
import 'package:noramusic/features/player/domain/playback_queue_item.dart';
import 'package:noramusic/features/player/presentation/global_player_bar.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';
import 'package:noramusic/features/player/presentation/player_page.dart';
import 'package:noramusic/features/player/presentation/vinyl_record.dart';
import 'package:noramusic/features/settings/application/appearance_controller.dart';
import 'package:noramusic/routing/app_router.dart';
import 'package:noramusic/routing/route_pages.dart';
import 'package:noramusic/theme/app_theme.dart';
import 'package:noramusic/theme/builtin/nora_dark_theme.dart';
import 'package:noramusic/theme/builtin/nora_light_theme.dart';
import 'package:noramusic/theme/theme_controller.dart';
import 'package:noramusic/theme/tokens/motion_tokens.dart';

import '../features/player/playback_test_support.dart' show song;

void main() {
  group('Motion Design System Tokens', () {
    test('navigation and modal durations use their shared tokens', () {
      expect(MotionDurations.pageEnter, const Duration(milliseconds: 300));
      expect(MotionDurations.pageExit, const Duration(milliseconds: 200));
      expect(MotionDurations.tabSwitch, const Duration(milliseconds: 150));
      expect(MotionDurations.playerEnter, const Duration(milliseconds: 250));
      expect(MotionDurations.playerExit, const Duration(milliseconds: 200));
      expect(MotionDurations.modalEnter, const Duration(milliseconds: 320));
      expect(MotionDurations.modalExit, const Duration(milliseconds: 260));
      expect(MotionDurations.contentFade, const Duration(milliseconds: 200));
      expect(MotionDurations.micro, const Duration(milliseconds: 160));
    });

    test(
      'MotionSpringCurve presets have valid 0->1 bounds without wild overshoot',
      () {
        for (final curve in const [
          MotionSpring.interactiveCurve,
          MotionSpring.navigationCurve,
          MotionSpring.sheetCurve,
          MotionSpring.gentleCurve,
        ]) {
          expect(curve.transform(0.0), closeTo(0.0, 1e-4));
          expect(curve.transform(1.0), closeTo(1.0, 1e-4));
          for (var i = 1; i < 10; i++) {
            final v = curve.transform(i / 10.0);
            expect(v, greaterThan(0.0));
            expect(v, lessThanOrEqualTo(1.02));
          }
        }
      },
    );

    testWidgets('MotionDurations.resolve respects disableAnimations', (
      tester,
    ) async {
      late Duration resolvedNormal;
      late Duration resolvedReduced;

      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(disableAnimations: false),
          child: Builder(
            builder: (context) {
              resolvedNormal = MotionDurations.resolve(
                context,
                MotionDurations.pageEnter,
              );
              return const SizedBox.shrink();
            },
          ),
        ),
      );
      expect(resolvedNormal, MotionDurations.pageEnter);

      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: Builder(
            builder: (context) {
              resolvedReduced = MotionDurations.resolve(
                context,
                MotionDurations.pageEnter,
              );
              return const SizedBox.shrink();
            },
          ),
        ),
      );
      expect(resolvedReduced, Duration.zero);
    });
  });

  group('NoraCupertinoPage & Interactive Edge Swipe', () {
    GoRouter buildRouter({
      bool slideFromEdge = false,
      bool afterPlayerMenu = false,
    }) => GoRouter(
      initialLocation: '/',
      routes: [
        GoRoute(
          path: '/',
          pageBuilder: (context, state) => NoraCupertinoPage(
            key: state.pageKey,
            title: 'Home',
            child: Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () => context.push(
                    '/detail',
                    extra: afterPlayerMenu ? NoraPageEntry.playerMenu : null,
                  ),
                  child: const Text('Go Detail'),
                ),
              ),
            ),
          ),
        ),
        GoRoute(
          path: '/detail',
          pageBuilder: (context, state) => NoraCupertinoPage(
            key: state.pageKey,
            title: 'Detail',
            slideFromEdge: slideFromEdge,
            playerMenuTransition: state.extra == NoraPageEntry.playerMenu
                ? NoraPlayerMenuTransition.parallax
                : null,
            child: Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () => context.pop(),
                  child: const Text('Detail Screen'),
                ),
              ),
            ),
          ),
        ),
      ],
    );

    testWidgets('moves only the foreground during automatic navigation', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(400, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final router = buildRouter();
      addTearDown(router.dispose);
      await tester.pumpWidget(
        MaterialApp.router(
          theme: buildThemeData(noraLightTokens),
          routerConfig: router,
        ),
      );
      await tester.pumpAndSettle();

      final home = find.text('Go Detail');
      final detail = find.text('Detail Screen');
      final homePosition = tester.getCenter(home);
      await tester.tap(home);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 40));
      final route = ModalRoute.of(tester.element(detail))! as PageRoute;
      expect(route.transitionDuration, const Duration(milliseconds: 260));
      expect(route.reverseTransitionDuration, MotionDurations.pageExit);
      expect(
        tester.getCenter(detail).dx - homePosition.dx,
        inExclusiveRange(0, 24),
      );
      expect(tester.getCenter(home), homePosition);
      await tester.pumpAndSettle();

      await tester.tap(detail);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 40));
      expect(tester.getCenter(detail).dx, greaterThan(homePosition.dx));
      expect(tester.getCenter(home), homePosition);
      await tester.pumpAndSettle();
      expect(home, findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('edge slide keeps the destination opaque during push and pop', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(400, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final router = buildRouter(slideFromEdge: true);
      addTearDown(router.dispose);
      await tester.pumpWidget(
        MaterialApp.router(
          theme: buildThemeData(noraLightTokens),
          routerConfig: router,
        ),
      );
      await tester.pumpAndSettle();

      final origin = find.text('Go Detail');
      final destination = find.text('Detail Screen');
      final destinationFade = find.ancestor(
        of: destination,
        matching: find.byType(FadeTransition),
      );
      final center = tester.getCenter(origin);
      await tester.tap(origin);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      expect(destinationFade, findsNothing);
      expect(
        tester.getCenter(destination).dx - center.dx,
        inExclusiveRange(24, 400),
      );
      expect(tester.getCenter(origin), center);
      await tester.pumpAndSettle();
      expect(tester.getCenter(destination), center);

      await tester.tap(destination);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      expect(destinationFade, findsNothing);
      expect(tester.getCenter(destination).dx, greaterThan(center.dx));
      expect(tester.getCenter(origin), center);
      await tester.pumpAndSettle();
      expect(destination, findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('player menu push animates in both directions', (tester) async {
      final router = buildRouter(slideFromEdge: true, afterPlayerMenu: true);
      addTearDown(router.dispose);
      await tester.pumpWidget(
        MaterialApp.router(
          theme: buildThemeData(noraLightTokens),
          routerConfig: router,
        ),
      );
      await tester.pumpAndSettle();

      final detail = find.text('Detail Screen');
      await tester.tap(find.text('Go Detail'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 40));
      final route = ModalRoute.of(tester.element(detail))!;
      expect(route.animation!.isCompleted, isFalse);
      expect(route.transitionDuration, MotionDurations.playerMenuPush);
      expect(route.reverseTransitionDuration, MotionDurations.playerMenuPush);
      final start = tester.getCenter(detail);
      await tester.pumpAndSettle();

      final position = tester.getCenter(detail);
      expect(start.dx, greaterThan(position.dx));
      await tester.tap(detail);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      expect(tester.getCenter(detail).dx, greaterThan(position.dx));
      await tester.pumpAndSettle();
      expect(detail, findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('supports interactive edge swipe back and mid-gesture cancel', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(400, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final router = buildRouter();
      await tester.pumpWidget(
        MaterialApp.router(
          theme: ThemeData(extensions: [noraLightTokens]),
          routerConfig: router,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Go Detail'));
      await tester.pumpAndSettle();
      expect(find.text('Detail Screen'), findsOneWidget);

      // Mid-gesture cancel: drag 48px from left edge and release -> stays on Detail
      final cancelGesture = await tester.startGesture(const Offset(5, 400));
      await cancelGesture.moveBy(const Offset(48, 0));
      await cancelGesture.moveBy(const Offset(28, 0));
      await tester.pump();
      expect(tester.getCenter(find.text('Detail Screen')).dx, greaterThan(224));
      await cancelGesture.up();
      await tester.pumpAndSettle();
      expect(find.text('Detail Screen'), findsOneWidget);

      // Full edge swipe: drag 300px from left edge -> pops back to Home
      await tester.timedDragFrom(
        const Offset(5, 400),
        const Offset(300, 0),
        const Duration(milliseconds: 220),
      );
      await tester.pumpAndSettle();
      expect(find.text('Go Detail'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('mirrors interactive edge swipe in RTL layout', (tester) async {
      await tester.binding.setSurfaceSize(const Size(400, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final router = buildRouter();
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.rtl,
          child: MaterialApp.router(
            theme: ThemeData(extensions: [noraLightTokens]),
            routerConfig: router,
            builder: (context, child) =>
                Directionality(textDirection: TextDirection.rtl, child: child!),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Go Detail'));
      await tester.pumpAndSettle();
      expect(find.text('Detail Screen'), findsOneWidget);

      // RTL pops from right edge (x = 395) dragging left (-300)
      await tester.timedDragFrom(
        const Offset(395, 400),
        const Offset(-300, 0),
        const Duration(milliseconds: 220),
      );
      await tester.pumpAndSettle();
      expect(find.text('Go Detail'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('shows the final page immediately with animations disabled', (
      tester,
    ) async {
      final router = buildRouter();
      addTearDown(router.dispose);
      await tester.pumpWidget(
        MaterialApp.router(
          theme: buildThemeData(noraDarkTokens),
          routerConfig: router,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: true),
            child: child!,
          ),
        ),
      );
      await tester.pumpAndSettle();

      final home = find.text('Go Detail');
      final detail = find.text('Detail Screen');
      final position = tester.getCenter(home);
      await tester.tap(home);
      await tester.pump();
      expect(tester.getCenter(detail), position);
      expect(
        ModalRoute.of(tester.element(detail))!.animation!.isCompleted,
        isTrue,
      );

      await tester.tap(detail);
      await tester.pump();
      expect(home.hitTestable(), findsOneWidget);
      expect(detail, findsNothing);
    });
  });

  group('Tab navigation', () {
    testWidgets('pauses discovery glow until the root player uncovers it', (
      tester,
    ) async {
      final router = _branchRouter(withAmbientBackdrop: true);
      addTearDown(router.dispose);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            playerProvider.overrideWith(
              () => _MotionTestPlayer(playing: true),
            ),
          ],
          child: MaterialApp.router(
            theme: buildThemeData(noraLightTokens),
            routerConfig: router,
          ),
        ),
      );
      bool glowAnimates() =>
          tester.widget<AmbientBlobs>(find.byType(AmbientBlobs)).animate;
      expect(glowAnimates(), isTrue);

      final closed = router.push<void>('/player');
      await tester.pump();
      await tester.pump(MotionDurations.playerEnter);
      expect(glowAnimates(), isFalse);

      router.pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(glowAnimates(), isFalse);
      await tester.pump(MotionDurations.playerExit);
      await tester.pump();
      expect(glowAnimates(), isTrue);
      await closed;
    });

    testWidgets('keeps the bottom bars anchored while the IME opens', (
      tester,
    ) async {
      final router = _branchRouter(useProductionChrome: true);
      final keyboard = ValueNotifier(false);
      addTearDown(router.dispose);
      addTearDown(keyboard.dispose);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [playerProvider.overrideWith(_MotionTestPlayer.new)],
          child: MaterialApp.router(
            theme: buildThemeData(noraLightTokens),
            routerConfig: router,
            builder: (context, child) => ValueListenableBuilder(
              valueListenable: keyboard,
              child: child,
              builder: (context, visible, child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  viewPadding: const EdgeInsets.only(bottom: 24),
                  padding: EdgeInsets.only(bottom: visible ? 0 : 24),
                  viewInsets: EdgeInsets.only(bottom: visible ? 270 : 0),
                ),
                child: child!,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final tabBar = find.byType(NoraFloatingDock);
      final playerBar = find.byType(GlobalPlayerBar);
      final tabTop = tester.getTopLeft(tabBar);
      final playerTop = tester.getTopLeft(playerBar);
      keyboard.value = true;
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(tabBar), tabTop);
      expect(tester.getTopLeft(playerBar), playerTop);
    });

    testWidgets(
      'keeps one branch opaque and starts detail motion during a switch',
      (tester) async {
        final router = _branchRouter();
        addTearDown(router.dispose);
        await tester.pumpWidget(
          MaterialApp.router(
            theme: buildThemeData(noraLightTokens),
            routerConfig: router,
          ),
        );
        await tester.pumpAndSettle();

        final discover = find.text('Open detail');
        final profile = find.text('Profile page');
        double opacityOf(Finder child) => tester
            .widget<Opacity>(
              find.ancestor(of: child, matching: find.byType(Opacity)).first,
            )
            .opacity;

        await tester.tap(find.text('Profile tab'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 36));
        expect(opacityOf(discover), 1.0);
        final partialFade = opacityOf(profile);
        expect(partialFade, inExclusiveRange(0, 1));

        await tester.tap(find.text('Discover tab'));
        await tester.pump();
        expect(opacityOf(profile), closeTo(partialFade, 0.0001));
        await tester.tap(discover);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 32));
        final detail = find.text('Branch detail');
        final route = ModalRoute.of(tester.element(detail))!;
        expect(route.animation!.value, greaterThan(0));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Profile tab'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Discover tab'));
        await tester.pumpAndSettle();
        expect(ModalRoute.of(tester.element(detail)), same(route));
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'switches directly to the selected branch with reduced motion',
      (tester) async {
        final router = _branchRouter();
        addTearDown(router.dispose);
        await tester.pumpWidget(
          MaterialApp.router(
            theme: buildThemeData(noraDarkTokens),
            routerConfig: router,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(disableAnimations: true),
              child: child!,
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Profile tab'));
        await tester.pump();
        expect(find.text('Profile page').hitTestable(), findsOneWidget);
        expect(find.text('Open detail'), findsNothing);
      },
    );
  });

  group('Fullscreen player', () {
    testWidgets(
      'drag cancellation restores origin and release continues from the handoff',
      (tester) async {
        await _openPlayer(
          tester,
          size: const Size(390, 844),
          theme: const NoraLightTheme(),
        );
        final player = find.byType(PlayerPage);
        double top() => tester.getTopLeft(player).dy;
        expect(top(), 0.0);
        expect(find.byType(VinylRecord), findsOneWidget);
        expect(
          find.descendant(of: player, matching: find.byType(Hero)),
          findsNothing,
        );

        final cancel = await tester.startGesture(const Offset(195, 179));
        await cancel.moveBy(const Offset(0, 24));
        await cancel.moveBy(const Offset(0, 42));
        await tester.pump();
        expect(top(), inExclusiveRange(0, 100));
        await cancel.cancel();
        await tester.pumpAndSettle();
        expect(top(), closeTo(0, 0.01));

        final dismiss = await tester.startGesture(const Offset(195, 179));
        await dismiss.moveBy(const Offset(0, 24));
        await dismiss.moveBy(const Offset(0, 130));
        await tester.pump();
        final handoff = top();
        expect(handoff, greaterThan(100));
        await dismiss.up();
        await tester.pump();
        expect(top(), closeTo(handoff, 0.01));
        await tester.pump(const Duration(milliseconds: 80));
        expect(top(), inExclusiveRange(handoff, 844));
        await tester.pumpAndSettle();
        expect(player, findsNothing);
        expect(find.byType(GlobalPlayerBar), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('opens and dismisses at large text scale with reduced motion', (
      tester,
    ) async {
      await _openPlayer(
        tester,
        size: const Size(800, 1024),
        theme: const NoraDarkTheme(),
        disableMotion: true,
        textScale: 1.4,
      );
      final player = find.byType(PlayerPage);
      expect(tester.getTopLeft(player), Offset.zero);
      expect(find.byType(Hero), findsNothing);

      final dismiss = await tester.startGesture(const Offset(400, 179));
      await dismiss.moveBy(const Offset(0, 24));
      await dismiss.moveBy(const Offset(0, 130));
      await tester.pump();
      expect(tester.getTopLeft(player), Offset.zero);
      await dismiss.up();
      await tester.pump();
      expect(player, findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  group('NoraHero & ImmersiveGlassAppBar', () {
    testWidgets('NoraHero flies cleanly between list and detail routes', (
      tester,
    ) async {
      final router = GoRouter(
        initialLocation: '/',
        routes: [
          GoRoute(
            path: '/',
            pageBuilder: (context, state) => NoraCupertinoPage(
              key: state.pageKey,
              child: Scaffold(
                body: GestureDetector(
                  onTap: () => context.push('/hero-detail'),
                  child: NoraHero(
                    tag: 'cover-1',
                    borderRadius: BorderRadius.circular(10),
                    child: Container(width: 56, height: 56, color: Colors.red),
                  ),
                ),
              ),
            ),
          ),
          GoRoute(
            path: '/hero-detail',
            pageBuilder: (context, state) => NoraCupertinoPage(
              key: state.pageKey,
              child: Scaffold(
                body: NoraHero(
                  tag: 'cover-1',
                  borderRadius: BorderRadius.circular(20),
                  child: Container(width: 140, height: 140, color: Colors.red),
                ),
              ),
            ),
          ),
        ],
      );

      await tester.pumpWidget(
        MaterialApp.router(
          theme: ThemeData(extensions: [noraLightTokens]),
          routerConfig: router,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byType(NoraHero));
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.takeException(), isNull);
      await tester.pumpAndSettle();
      expect(find.byType(NoraHero), findsOneWidget);
    });

    testWidgets('immersive glass follows the first 40 dp of scrolling', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      tester.view.padding = const FakeViewPadding(top: 24);
      addTearDown(tester.view.reset);
      final controller = ScrollController();
      addTearDown(controller.dispose);
      const rowKey = ValueKey('first-row');

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(extensions: [noraLightTokens]),
          home: Scaffold(
            body: ImmersiveGlassAppBar(
              header: const Text('Header'),
              bodyBuilder: (topPadding) => ListView.builder(
                controller: controller,
                padding: EdgeInsets.only(top: topPadding),
                itemCount: 40,
                itemBuilder: (_, i) => SizedBox(
                  key: i == 0 ? rowKey : null,
                  height: 50,
                  child: Text('Row $i'),
                ),
              ),
            ),
          ),
        ),
      );

      const toolbarBottom = 24 + kToolbarHeight;
      final surface = find.byType(BackdropFilter);
      expect(surface, findsNothing);
      expect(tester.getTopLeft(find.byType(ListView)).dy, 0);
      expect(tester.getTopLeft(find.byKey(rowKey)).dy, toolbarBottom + 8);

      void checkGlass(double sigma, double tintOpacity, double borderOpacity) {
        final filter = tester.widget<BackdropFilter>(surface);
        final decoration =
            (filter.child! as DecoratedBox).decoration as BoxDecoration;
        final border = (decoration.border! as Border).bottom;
        expect(filter.filter, ImageFilter.blur(sigmaX: sigma, sigmaY: sigma));
        expect(decoration.color!.a, closeTo(tintOpacity, 1e-6));
        expect(border.width, 0.5);
        expect(border.color.a, closeTo(borderOpacity, 1e-6));
      }

      controller.jumpTo(20);
      await tester.pump();
      expect(tester.getTopLeft(find.byKey(rowKey)).dy, toolbarBottom - 12);
      expect(tester.getBottomLeft(surface).dy, toolbarBottom);
      checkGlass(10, 0.36, 0.03);

      controller.jumpTo(72);
      await tester.pump();
      checkGlass(20, 0.72, 0.06);

      controller.jumpTo(0);
      await tester.pump();
      expect(surface, findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('glass toolbar fits long titles with large text in dark mode', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(375, 812);
      tester.view.padding = const FakeViewPadding(top: 24);
      addTearDown(tester.view.reset);
      final controller = ScrollController(initialScrollOffset: 20);
      addTearDown(controller.dispose);
      const title = '经典回响｜音乐没有辜负8090后，收藏的歌单标题很长';
      var backCount = 0;
      var actionCount = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(
            brightness: Brightness.dark,
            extensions: [noraDarkTokens],
          ),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: const TextScaler.linear(2),
              disableAnimations: true,
            ),
            child: child!,
          ),
          home: Scaffold(
            body: ImmersiveGlassAppBar(
              header: NoraGlassToolbar(
                title: title,
                onBack: () => backCount++,
                trailing: NoraGlassIconButton(
                  icon: Icons.more_vert,
                  tooltip: '更多操作',
                  minTapSize: kMinInteractiveDimension,
                  onTap: () => actionCount++,
                ),
              ),
              bodyBuilder: (topPadding) => ListView(
                controller: controller,
                padding: EdgeInsets.only(top: topPadding),
                children: const [SizedBox(height: 1200)],
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      final region = tester.widget<AnnotatedRegion<SystemUiOverlayStyle>>(
        find.byType(AnnotatedRegion<SystemUiOverlayStyle>),
      );
      expect(region.value.statusBarColor, Colors.transparent);
      expect(region.value.statusBarIconBrightness, Brightness.light);

      final halfBlur = ImageFilter.blur(sigmaX: 10, sigmaY: 10);
      final glass = tester.widget<BackdropFilter>(
        find.byWidgetPredicate(
          (widget) => widget is BackdropFilter && widget.filter == halfBlur,
        ),
      );
      final decoration =
          (glass.child! as DecoratedBox).decoration as BoxDecoration;
      expect(
        decoration.color,
        noraDarkTokens.colors.canvasElevated.withValues(alpha: 0.36),
      );

      final titleFinder = find.text(title);
      expect(
        find.ancestor(of: titleFinder, matching: find.byType(ShaderMask)),
        findsOneWidget,
      );
      expect(tester.widget<Text>(titleFinder).maxLines, 1);
      expect(tester.widget<Text>(titleFinder).overflow, TextOverflow.fade);
      final back = find.byTooltip('返回');
      final actions = find.byTooltip('更多操作');
      expect(tester.getSize(back), const Size.square(kMinInteractiveDimension));
      expect(
        tester.getSize(actions),
        const Size.square(kMinInteractiveDimension),
      );

      for (final size in [const Size(375, 812), const Size(812, 375)]) {
        tester.view.physicalSize = size;
        await tester.pump();
        final titleRect = tester.getRect(titleFinder);
        expect(titleRect.left, greaterThan(tester.getRect(back).right));
        expect(titleRect.right, lessThan(tester.getRect(actions).left));
        expect(titleRect.top, greaterThan(24));
      }
      await tester.tap(back);
      await tester.tap(actions);
      expect(backCount, 1);
      expect(actionCount, 1);
      expect(tester.takeException(), isNull);
    });
  });
}

GoRouter _branchRouter({
  bool useProductionChrome = false,
  bool withAmbientBackdrop = false,
}) {
  final productionRouter = AppRouter.create();
  final productionShell = productionRouter.configuration.routes
      .whereType<StatefulShellRoute>()
      .single;
  productionRouter.dispose();

  return GoRouter(
    initialLocation: '/discover',
    routes: [
      StatefulShellRoute(
        navigatorContainerBuilder: productionShell.navigatorContainerBuilder,
        pageBuilder: withAmbientBackdrop
            ? (context, state, shell) =>
                  NoTransitionPage(key: state.pageKey, child: shell)
            : null,
        builder: useProductionChrome
            ? productionShell.builder
            : (context, state, shell) => Scaffold(
                body: shell,
                bottomNavigationBar: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    TextButton(
                      onPressed: () => shell.goBranch(0),
                      child: const Text('Discover tab'),
                    ),
                    TextButton(
                      onPressed: () => shell.goBranch(1),
                      child: const Text('Profile tab'),
                    ),
                  ],
                ),
              ),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/discover',
                builder: (context, state) {
                  final body = Center(
                    child: TextButton(
                      onPressed: () => context.push('/discover/detail'),
                      child: const Text('Open detail'),
                    ),
                  );
                  return Scaffold(
                    body: withAmbientBackdrop
                        ? NoraPageBackdrop(child: body)
                        : body,
                  );
                },
                routes: [
                  GoRoute(
                    path: 'detail',
                    pageBuilder: (context, state) => NoraCupertinoPage(
                      key: state.pageKey,
                      child: const Scaffold(
                        body: Center(child: Text('Branch detail')),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/profile',
                builder: (context, state) =>
                    const Scaffold(body: Center(child: Text('Profile page'))),
              ),
            ],
          ),
        ],
      ),
      if (withAmbientBackdrop)
        GoRoute(
          path: '/player',
          pageBuilder: (context, state) => NoraModalSheetPage(
            key: state.pageKey,
            child: const Scaffold(body: Text('Player')),
          ),
        ),
    ],
  );
}

class _MotionTestPlayer extends PlayerNotifier {
  _MotionTestPlayer({this.playing = false});

  final bool playing;

  @override
  PlayerState build() => PlayerState(
    currentTrack: PlaybackQueueItem(track: song('transition')),
    isPlaying: playing,
  );
}

Future<void> _openPlayer(
  WidgetTester tester, {
  required Size size,
  required AppTheme theme,
  bool disableMotion = false,
  double textScale = 1.0,
}) async {
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));
  final router = GoRouter(
    initialLocation: '/discover',
    routes: [
      GoRoute(
        path: '/discover',
        builder: (context, state) => const Scaffold(
          body: Center(child: Text('Discover page')),
          bottomNavigationBar: GlobalPlayerBar(),
        ),
      ),
      GoRoute(
        path: '/player',
        pageBuilder: (context, state) => NoraModalSheetPage(
          key: state.pageKey,
          child: const RouteFallbackScope(
            fallback: '/discover',
            child: PlayerPage(),
          ),
        ),
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        playerProvider.overrideWith(_MotionTestPlayer.new),
        activeThemeProvider.overrideWithValue(theme),
        appearanceEffectiveThemeProvider.overrideWithValue(theme),
      ],
      child: MaterialApp.router(
        theme: buildThemeData(theme.tokens),
        routerConfig: router,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            disableAnimations: disableMotion,
            textScaler: TextScaler.linear(textScale),
          ),
          child: child!,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('歌曲transition'));
  await tester.pumpAndSettle();
}
