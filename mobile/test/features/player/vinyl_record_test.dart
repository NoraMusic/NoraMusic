import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/features/player/presentation/vinyl_record.dart';

void main() {
  Widget buildSubject({
    required bool playing,
    bool disableAnimations = false,
    Object? trackKey = 'track-1',
    VoidCallback? onTap,
    VoidCallback? onNext,
    VoidCallback? onPrevious,
    List<Color> haloColors = const [Color(0xFFD4AF37), Color(0xFFFA2D48)],
  }) {
    return MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(disableAnimations: disableAnimations),
        child: Scaffold(
          body: Center(
            child: VinylRecord(
              size: 300,
              playing: playing,
              rotationDuration: 20000,
              tonearmEnabled: true,
              tonearmRotationAngle: 20,
              progress: 0.25,
              haloColors: haloColors,
              trackKey: trackKey,
              onTap: onTap,
              onNext: onNext,
              onPrevious: onPrevious,
              child: const ColoredBox(color: Colors.amber),
            ),
          ),
        ),
      ),
    );
  }

  double readDiscAngle(WidgetTester tester) {
    final transform = tester.widget<Transform>(
      find.byWidgetPredicate(
        (widget) =>
            widget is Transform &&
            widget.transform.storage[0] != 1.0 ||
            (widget is Transform &&
                widget.child is RepaintBoundary &&
                find
                    .descendant(
                      of: find.byWidget(widget),
                      matching: find.byType(ColoredBox),
                    )
                    .evaluate()
                    .isNotEmpty),
      ).first,
    );
    return math.atan2(transform.transform.storage[1], transform.transform.storage[0]);
  }

  testWidgets('paused VinylRecord settles cleanly with no active ticker', (
    tester,
  ) async {
    await tester.pumpWidget(buildSubject(playing: false));
    await tester.pumpAndSettle();

    expect(find.byType(VinylRecord), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('playing spins up smoothly and pausing spins down to settle', (
    tester,
  ) async {
    await tester.pumpWidget(buildSubject(playing: true));
    await tester.pump(const Duration(milliseconds: 100));
    final earlyAngle = readDiscAngle(tester);

    await tester.pump(const Duration(milliseconds: 600));
    final runningAngle = readDiscAngle(tester);
    expect(runningAngle, greaterThan(earlyAngle));

    await tester.pumpWidget(buildSubject(playing: false));
    await tester.pump(const Duration(milliseconds: 100));
    final coastingAngle = readDiscAngle(tester);
    expect(coastingAngle, isNot(equals(runningAngle)));

    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('disableAnimations stops continuous spin while playing', (
    tester,
  ) async {
    await tester.pumpWidget(
      buildSubject(playing: true, disableAnimations: true),
    );
    await tester.pumpAndSettle();

    final angleBefore = readDiscAngle(tester);
    await tester.pump(const Duration(milliseconds: 400));
    final angleAfter = readDiscAngle(tester);
    expect(angleAfter, closeTo(angleBefore, 0.0001));
  });

  testWidgets('tap and horizontal swipes trigger callbacks without conflicts', (
    tester,
  ) async {
    var tapped = 0;
    var nextCount = 0;
    var prevCount = 0;

    await tester.pumpWidget(
      buildSubject(
        playing: false,
        onTap: () => tapped++,
        onNext: () => nextCount++,
        onPrevious: () => prevCount++,
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byType(VinylRecord));
    await tester.pumpAndSettle();
    expect(tapped, 1);

    await tester.fling(find.byType(VinylRecord), const Offset(-120, 0), 800);
    await tester.pumpAndSettle();
    expect(nextCount, 1);

    await tester.fling(find.byType(VinylRecord), const Offset(120, 0), 800);
    await tester.pumpAndSettle();
    expect(prevCount, 1);
  });
}
