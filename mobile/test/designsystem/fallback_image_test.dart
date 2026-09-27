import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/designsystem/fallback_image.dart';

class ControlledImage extends ImageProvider<ControlledImage> {
  final result = Completer<ImageInfo>();
  int loads = 0;
  @override
  Future<ControlledImage> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);
  @override
  ImageStreamCompleter loadImage(
    ControlledImage key,
    ImageDecoderCallback decode,
  ) {
    loads++;
    return OneFrameImageStreamCompleter(result.future);
  }
}

void main() {
  Future<void> mount(
    WidgetTester tester,
    ControlledImage primary,
    ControlledImage original,
  ) => tester.pumpWidget(
    MaterialApp(
      home: SizedBox.square(
        dimension: 200,
        child: FallbackImage(
          image: primary,
          fallbackImage: original,
          placeholder: const Text('placeholder'),
        ),
      ),
    ),
  );

  testWidgets('original pixels remain during loading and CDN/decode failure', (
    tester,
  ) async {
    final primary = ControlledImage();
    final original = ControlledImage();
    final pixels = await tester.runAsync(
      () => createTestImage(width: 80, height: 80),
    );
    original.result.complete(ImageInfo(image: pixels!));
    await mount(tester, primary, original);
    await tester.pump();
    expect(tester.widget<RawImage>(find.byType(RawImage)).image?.width, 80);
    primary.result.completeError(StateError('image download or decode failed'));
    await tester.pump();
    await tester.pump();
    expect(tester.widget<RawImage>(find.byType(RawImage)).image?.width, 80);
    expect(find.text('placeholder'), findsNothing);
  });

  testWidgets(
    'replacement appears only after decode; old pixels removed on switch',
    (tester) async {
      final primary = ControlledImage();
      final original = ControlledImage();
      final small = await tester.runAsync(() => createTestImage(width: 80));
      final large = await tester.runAsync(() => createTestImage(width: 500));
      final other = await tester.runAsync(() => createTestImage(width: 90));
      original.result.complete(ImageInfo(image: small!));
      await mount(tester, primary, original);
      await tester.pump();
      primary.result.complete(ImageInfo(image: large!));
      await tester.pump();
      await tester.pump();
      expect(tester.widget<RawImage>(find.byType(RawImage)).image?.width, 500);
      final next = ControlledImage();
      final nextOriginal = ControlledImage();
      nextOriginal.result.complete(ImageInfo(image: other!));
      await mount(tester, next, nextOriginal);
      await tester.pump();
      expect(tester.widget<RawImage>(find.byType(RawImage)).image?.width, 90);
      next.result.completeError(StateError('offline'));
      await tester.pump();
    },
  );

  testWidgets('same URL is not retried recursively on failure', (tester) async {
    final image = ControlledImage();
    await mount(tester, image, image);
    image.result.completeError(StateError('offline'));
    await tester.pump();
    expect(find.text('placeholder'), findsOneWidget);
    expect(image.loads, 1);
  });
}
