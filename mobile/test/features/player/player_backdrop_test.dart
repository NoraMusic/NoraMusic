import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/features/player/presentation/player_backdrop.dart';
import 'package:noramusic/theme/tokens/player_scene_tokens.dart';

void main() {
  testWidgets('static iOS backdrop refreshes for late artwork and resizing', (
    tester,
  ) async {
    final cover = _PendingImage();
    Widget buildBackdrop(Color color, Size size) => ProviderScope(
      child: MaterialApp(
        theme: ThemeData(platform: TargetPlatform.iOS),
        home: Center(
          child: SizedBox.fromSize(
            size: size,
            child: PlayerBackdrop(
              spec: const PlayerBackgroundSpec(),
              colors: [color],
              image: cover,
              overlay: const LinearGradient(
                colors: [Colors.transparent, Colors.black38],
              ),
              blur: 12,
            ),
          ),
        ),
      ),
    );

    bool hasLiveBlur() {
      final boundary = tester.renderObject<RenderRepaintBoundary>(
        find.byType(PlayerBackdrop),
      );
      return boundary.debugLayer!.depthFirstIterateChildren().any(
        (layer) => layer is ImageFilterLayer,
      );
    }

    Future<void> expectCachedBackdrop() async {
      await tester.pump(const Duration(milliseconds: 200));
      for (var i = 0; i < 50 && hasLiveBlur(); i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump();
      }
      expect(hasLiveBlur(), isFalse);
      expect(tester.binding.hasScheduledFrame, isFalse);
    }

    await tester.pumpWidget(buildBackdrop(Colors.red, const Size(120, 200)));
    expect(hasLiveBlur(), isTrue);
    await expectCachedBackdrop();

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.drawColor(Colors.green, BlendMode.src);
    final picture = recorder.endRecording();
    cover.frame.complete(ImageInfo(image: picture.toImageSync(8, 8)));
    picture.dispose();
    await tester.pump(const Duration(milliseconds: 16));
    expect(find.byType(RawImage), findsOneWidget);
    expect(hasLiveBlur(), isTrue);
    await expectCachedBackdrop();

    await tester.pumpWidget(buildBackdrop(Colors.blue, const Size(200, 120)));
    expect(hasLiveBlur(), isTrue);
    await expectCachedBackdrop();
  });
}

class _PendingImage extends ImageProvider<_PendingImage> {
  final frame = Completer<ImageInfo>();

  @override
  Future<_PendingImage> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(
    _PendingImage key,
    ImageDecoderCallback decode,
  ) => OneFrameImageStreamCompleter(key.frame.future);
}
