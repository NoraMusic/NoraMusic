import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/core/debug/debug_overlay.dart';
import 'package:noramusic/core/logging/app_error_reporting.dart';

void main() {
  testWidgets(
    'debug window drags, expands, shows sanitized errors and clears',
    (tester) async {
      final logger = AppLogger(write: (_) {});
      var taps = 0;
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (_, _) => const Scaffold(body: Text('Home')),
          ),
        ],
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: DebugOverlay(
            logger: logger,
            router: router,
            child: Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () => taps++,
                  child: const Text('Content'),
                ),
              ),
            ),
          ),
        ),
      );

      final toggle = find.byKey(const ValueKey('debug-overlay-toggle'));
      final before = tester.getTopLeft(toggle);
      await tester.drag(toggle, const Offset(-40, 50));
      await tester.pump();
      final after = tester.getTopLeft(toggle);
      expect(after.dx, lessThan(before.dx));
      expect(after.dy, greaterThan(before.dy));

      await tester.tap(toggle);
      await tester.pump();
      final panel = tester.widget<Material>(
        find
            .ancestor(of: find.text('调试'), matching: find.byType(Material))
            .first,
      );
      expect(panel.color?.a, 1);
      expect(find.text('路由  /'), findsOneWidget);
      expect(find.text('暂无错误记录'), findsOneWidget);

      await tester.tap(find.text('Content'));
      await tester.pump();
      expect(taps, 1);

      logger.record('playback', StateError('secret-value'));
      await tester.pump();
      expect(
        find.textContaining('NoraMusic playback failed (StateError)'),
        findsOneWidget,
      );
      expect(find.textContaining('secret-value'), findsNothing);

      await tester.tap(find.byIcon(Icons.delete_outline));
      await tester.pump();
      expect(find.text('暂无错误记录'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('debug-overlay-collapse')));
      await tester.pump();
      expect(toggle, findsOneWidget);
      expect(find.text('Content'), findsOneWidget);
    },
  );

  testWidgets('debug window stays within a compact viewport', (tester) async {
    tester.view.physicalSize = const Size(280, 400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final router = GoRouter(
      routes: [GoRoute(path: '/', builder: (_, _) => const Scaffold())],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: DebugOverlay(
          logger: AppLogger(write: (_) {}),
          router: router,
          child: const Scaffold(),
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('debug-overlay-toggle')));
    await tester.pump();
    expect(tester.takeException(), isNull);
    final rect = tester.getRect(find.byType(DebugOverlay));
    final panel = tester.getRect(find.text('调试'));
    expect(rect.contains(panel.topLeft), isTrue);
    expect(rect.contains(panel.bottomRight), isTrue);
  });
}
