import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/features/player/presentation/vinyl_record.dart';

const _labelKey = ValueKey('vinyl-label');
const _vsync60 = Duration(microseconds: 16667);

void main() {
  for (final hz in [60, 90, 120]) {
    testWidgets('vinyl requests about 30 frames per second at $hz Hz', (
      tester,
    ) async {
      final vsync = Duration(
        microseconds: (Duration.microsecondsPerSecond / hz).round(),
      );
      await tester.pumpWidget(_record());
      await _countFrames(tester, vsync: vsync, vsyncs: hz);

      final start = _labelAngle(tester);
      final frames = await _countFrames(tester, vsync: vsync, vsyncs: hz);
      final angleTravelled = (_labelAngle(tester) - start) % (2 * math.pi);

      expect(frames, inInclusiveRange(29, 31));
      // The record takes four seconds per turn, regardless of frame rate.
      expect(angleTravelled, closeTo(math.pi / 2, 0.06));
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets('vinyl coasts to a stop on pause and idles when hidden', (
    tester,
  ) async {
    await tester.pumpWidget(_record());
    await _countFrames(tester, vsyncs: 40);

    final beforePause = _labelAngle(tester);
    await tester.pumpWidget(_record(playing: false));
    await _countFrames(tester, vsyncs: 40);
    final stoppedAt = _labelAngle(tester);

    expect(stoppedAt, isNot(closeTo(beforePause, 0.01)));
    expect(await _countFrames(tester, vsyncs: 20), 0);
    expect(_labelAngle(tester), stoppedAt);

    await tester.pumpWidget(_record());
    expect(await _countFrames(tester, vsyncs: 40), greaterThan(20));
    await tester.pumpWidget(_record(tickersEnabled: false));
    expect(await _countFrames(tester, vsyncs: 20), 0);
  });

  testWidgets('vinyl stops requesting frames when motion is disabled', (
    tester,
  ) async {
    await tester.pumpWidget(_record());
    await _countFrames(tester, vsyncs: 40);
    await tester.pumpWidget(_record(reduceMotion: true));
    expect(await _countFrames(tester, vsyncs: 20), 0);

    await tester.pumpWidget(_record());
    expect(await _countFrames(tester, vsyncs: 40), greaterThan(20));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    expect(await _countFrames(tester, vsyncs: 20), 0);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    expect(await _countFrames(tester, vsyncs: 40), greaterThan(20));
    await tester.pumpWidget(const SizedBox.shrink());
    expect(await _countFrames(tester, vsyncs: 20), 0);
  });
}

Widget _record({
  bool playing = true,
  bool tickersEnabled = true,
  bool reduceMotion = false,
}) => Directionality(
  textDirection: TextDirection.ltr,
  child: MediaQuery(
    data: MediaQueryData(disableAnimations: reduceMotion),
    child: TickerMode(
      enabled: tickersEnabled,
      child: Center(
        child: VinylRecord(
          size: 240,
          playing: playing,
          rotationDuration: 4000,
          tonearmEnabled: false,
          tonearmRotationAngle: 0,
          child: const ColoredBox(key: _labelKey, color: Colors.blue),
        ),
      ),
    ),
  ),
);

double _labelAngle(WidgetTester tester) {
  final transform = tester
      .renderObject(find.byKey(_labelKey))
      .getTransformTo(null);
  return math.atan2(transform.entry(1, 0), transform.entry(0, 0));
}

Future<int> _countFrames(
  WidgetTester tester, {
  required int vsyncs,
  Duration vsync = _vsync60,
}) async {
  var counting = true;
  var frames = 0;

  // A post-frame callback observes a frame without requesting one.
  void countFrame(Duration _) {
    if (!counting) return;
    frames++;
    tester.binding.addPostFrameCallback(countFrame);
  }

  tester.binding.addPostFrameCallback(countFrame);
  for (var i = 0; i < vsyncs; i++) {
    await tester.pump(vsync);
  }
  counting = false;
  return frames;
}
