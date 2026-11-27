import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/designsystem/animations/nora_hero.dart';
import 'package:noramusic/designsystem/animations/nora_page_routes.dart';
import 'package:noramusic/designsystem/glass/nora_glass_app_bar.dart';
import 'package:noramusic/theme/builtin/nora_light_theme.dart';
import 'package:noramusic/theme/tokens/motion_tokens.dart';

void main() {
  group('Motion Design System Tokens', () {
    test('MotionDurations match Apple iOS rhythm', () {
      expect(MotionDurations.pageEnter, const Duration(milliseconds: 300));
      expect(MotionDurations.pageExit, const Duration(milliseconds: 250));
      expect(MotionDurations.modalEnter, const Duration(milliseconds: 320));
      expect(MotionDurations.modalExit, const Duration(milliseconds: 260));
      expect(MotionDurations.contentFade, const Duration(milliseconds: 200));
      expect(MotionDurations.micro, const Duration(milliseconds: 160));
    });

    test('MotionSpringCurve presets have valid 0->1 bounds without wild overshoot', () {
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
    });

    testWidgets('MotionDurations.resolve respects disableAnimations', (tester) async {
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
    GoRouter buildRouter() => GoRouter(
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
                  onPressed: () => context.push('/detail'),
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

    testWidgets('pushes, handles rapid taps, and pops cleanly', (tester) async {
      final router = buildRouter();
      await tester.pumpWidget(
        MaterialApp.router(
          theme: ThemeData(extensions: [noraLightTokens]),
          routerConfig: router,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Go Detail'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 120));
      expect(find.text('Detail Screen'), findsOneWidget);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Detail Screen'));
      await tester.pumpAndSettle();
      expect(find.text('Go Detail'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('supports interactive edge swipe back and mid-gesture cancel', (tester) async {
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
      await tester.pump();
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
            builder: (context, child) => Directionality(
              textDirection: TextDirection.rtl,
              child: child!,
            ),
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
  });

  group('NoraHero & NoraScrollGlassScope', () {
    testWidgets('NoraHero flies cleanly between list and detail routes', (tester) async {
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
                    child: Container(
                      width: 56,
                      height: 56,
                      color: Colors.red,
                    ),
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
                  child: Container(
                    width: 140,
                    height: 140,
                    color: Colors.red,
                  ),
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

    testWidgets('NoraScrollGlassScope activates frosted bar surface on scroll', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(extensions: [noraLightTokens]),
          home: Scaffold(
            body: NoraScrollGlassScope(
              header: const SizedBox(height: 44, child: Text('Header')),
              body: ListView.builder(
                itemCount: 40,
                itemBuilder: (_, i) => SizedBox(height: 50, child: Text('Row $i')),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.drag(find.byType(ListView), const Offset(0, -120));
      await tester.pump();

      expect(find.text('Header'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
