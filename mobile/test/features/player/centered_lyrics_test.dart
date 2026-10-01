import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/theme/app_theme.dart';
import 'package:noramusic/theme/builtin/nora_light_theme.dart';
import 'package:noramusic/domain/models/lyrics.dart';
import 'package:noramusic/features/player/presentation/centered_lyrics.dart';

void main() {
  final lines = List.generate(
    80,
    (i) => LyricLine(
      start: Duration(seconds: i * 3),
      text: i % 3 == 0
          ? '$i A long lyric that wraps across several lines at a narrow width and must still be centered'
          : 'Lyric $i',
    ),
  );

  Future<void> render(
    WidgetTester tester,
    int index, {
    double font = 15,
    double width = 320,
    double height = 400,
    List<LyricLine>? content,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildThemeData(noraLightTokens),
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: width,
              height: height,
              child: CenteredLyrics(
                lines: content ?? lines,
                position: Duration(seconds: index * 3),
                fontSize: font,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  void expectCentered(WidgetTester tester, int index) {
    final viewport = tester.getRect(
      find.byKey(const ValueKey('lyrics-viewport')),
    );
    final line = tester.getRect(find.byKey(ValueKey('lyric-line-$index')));
    expect(line.center.dy, closeTo(viewport.center.dy, 1));
    expect(line.center.dx, closeTo(viewport.center.dx, 1));
    expect(tester.takeException(), isNull);
  }

  testWidgets(
    'entry, continuous playback, large seeks and first/last rows center',
    (tester) async {
      for (final index in [0, 1, 2, 3, 50, 79, 0]) {
        await render(tester, index);
        expectCentered(tester, index);
      }
    },
  );

  testWidgets(
    'font, viewport resize and replaced lyrics remeasure actual rows',
    (tester) async {
      await render(tester, 48);
      expectCentered(tester, 48);
      await render(tester, 48, font: 24, width: 260, height: 500);
      expectCentered(tester, 48);
      await render(tester, 1, content: lines.take(2).toList(), height: 300);
      expectCentered(tester, 1);
    },
  );

  testWidgets('manual scroll temporarily suspends follow then recenters', (
    tester,
  ) async {
    await render(tester, 20);
    final viewport = find.byKey(const ValueKey('lyrics-viewport'));
    await tester.drag(viewport, const Offset(0, -160));
    await tester.pump(const Duration(milliseconds: 500));
    final rect = tester.getRect(viewport);
    expect(
      (tester.getCenter(find.byKey(const ValueKey('lyric-line-20'))).dy -
              rect.center.dy)
          .abs(),
      greaterThan(30),
    );
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expectCentered(tester, 20);
  });

  testWidgets('dispose cancels manual-follow timer and pending callbacks', (
    tester,
  ) async {
    await render(tester, 15);
    await tester.drag(
      find.byKey(const ValueKey('lyrics-viewport')),
      const Offset(0, -100),
    );
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 3));
    expect(tester.takeException(), isNull);
  });
}
