import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show PictureLayer;
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/features/player/presentation/player_cover_stage.dart';
import 'package:noramusic/features/player/presentation/vinyl_record.dart';
import 'package:noramusic/theme/builtin/nora_light_theme.dart';

const _labelKey = ValueKey('vinyl-label');

void main() {
  Widget buildSubject({
    required bool playing,
    bool disableAnimations = false,
    bool tickerEnabled = true,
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
            child: TickerMode(
              enabled: tickerEnabled,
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
                child: const ColoredBox(key: _labelKey, color: Colors.amber),
              ),
            ),
          ),
        ),
      ),
    );
  }

  double readDiscAngle(WidgetTester tester) {
    final label = tester.renderObject<RenderBox>(find.byKey(_labelKey));
    final transform = label.getTransformTo(
      tester.renderObject(find.byType(VinylRecord)),
    );
    return math.atan2(transform.entry(1, 0), transform.entry(0, 0));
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
    final stoppedAngle = readDiscAngle(tester);
    await tester.pump(const Duration(milliseconds: 400));
    expect(readDiscAngle(tester), stoppedAngle);
    expect(tester.binding.transientCallbackCount, 0);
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

  testWidgets('vinyl follows display frames and stops when hidden', (
    tester,
  ) async {
    const frame60Hz = Duration(microseconds: 16667);
    const frame120Hz = Duration(microseconds: 8333);
    const radiansPerMicrosecond =
        2 * math.pi / (20 * Duration.microsecondsPerSecond);
    await tester.pumpWidget(buildSubject(playing: true));
    await tester.pump(const Duration(milliseconds: 500));

    final pictures = tester.layers.whereType<PictureLayer>().toList();
    expect(pictures, isNotEmpty);
    final start = readDiscAngle(tester);
    await tester.pump(frame60Hz);
    final next = readDiscAngle(tester);
    expect(
      next - start,
      closeTo(radiansPerMicrosecond * frame60Hz.inMicroseconds, 0.00001),
    );
    await tester.pump(frame120Hz);
    expect(
      readDiscAngle(tester) - next,
      closeTo(radiansPerMicrosecond * frame120Hz.inMicroseconds, 0.00001),
    );
    expect(tester.layers.whereType<PictureLayer>(), unorderedEquals(pictures));

    await tester.pumpWidget(buildSubject(playing: true, tickerEnabled: false));
    final hidden = readDiscAngle(tester);
    await tester.pump(const Duration(milliseconds: 300));
    expect(readDiscAngle(tester), hidden);
    expect(tester.binding.transientCallbackCount, 0);

    await tester.pumpWidget(buildSubject(playing: true));
    await tester.pump(frame60Hz);
    expect(readDiscAngle(tester), greaterThan(hidden));
  });

  testWidgets('backgrounding and system Reduce Motion stop a running spin', (
    tester,
  ) async {
    final binding = tester.binding;
    final dispatcher = binding.platformDispatcher;
    addTearDown(dispatcher.clearAccessibilityFeaturesTestValue);
    addTearDown(
      () => binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed),
    );
    const wait = Duration(milliseconds: 300);

    await tester.pumpWidget(buildSubject(playing: true));
    await tester.pump(wait);
    final beforeBackground = readDiscAngle(tester);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump(wait);
    expect(readDiscAngle(tester), beforeBackground);
    expect(binding.transientCallbackCount, 0);

    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    await tester.pump(wait);
    final resumed = readDiscAngle(tester);
    expect(resumed, greaterThan(beforeBackground));

    dispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
      reduceMotion: true,
    );
    await tester.pump(wait);
    expect(readDiscAngle(tester), resumed);
    expect(binding.transientCallbackCount, 0);
  });

  testWidgets('cover label stops its own animation inside the vinyl', (
    tester,
  ) async {
    Widget cover({required bool embedded}) => MaterialApp(
      theme: ThemeData(extensions: [noraLightTokens]),
      home: Scaffold(
        body: Center(
          child: PlayerCoverStage(
            tokens: noraLightTokens.player.copyWith(
              haloEnabled: true,
              breathEnabled: true,
            ),
            colors: const [Colors.amber, Colors.orange],
            playing: true,
            animate: true,
            title: 'Cover',
            placeholderColors: const [Colors.amber, Colors.orange],
            embeddedInVinyl: embedded,
          ),
        ),
      ),
    );

    await tester.pumpWidget(cover(embedded: false));
    expect(tester.binding.transientCallbackCount, greaterThan(0));
    await tester.pumpWidget(cover(embedded: true));
    expect(tester.binding.transientCallbackCount, 0);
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
