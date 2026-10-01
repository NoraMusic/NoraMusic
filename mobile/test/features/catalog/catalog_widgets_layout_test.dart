import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/theme/app_theme.dart';
import 'package:noramusic/theme/builtin/nora_light_theme.dart';
import 'package:noramusic/features/catalog/presentation/catalog_widgets.dart';

void main() {
  testWidgets('narrow recommendation cards reserve two title lines', (
    tester,
  ) async {
    double extent = 0;
    const width = 189.0;

    await tester.pumpWidget(
      MaterialApp(
        theme: buildThemeData(noraLightTokens),
        home: Builder(
          builder: (context) {
            extent = playlistTileMainAxisExtent(context, width);
            return const SizedBox.shrink();
          },
        ),
      ),
    );

    // The two-line Nora body style is 42px high at the default scale.
    // Include the cover, vertical padding, and the one-pixel safety guard.
    expect(extent, greaterThanOrEqualTo(width * 2 / 3 + 18 + 43));
    expect(tester.takeException(), isNull);
  });
}
