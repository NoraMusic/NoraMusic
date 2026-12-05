import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/features/profile/presentation/user_avatar_crop_page.dart';
import 'package:noramusic/theme/builtin/nora_dark_theme.dart';
import 'package:noramusic/theme/builtin/nora_light_theme.dart';

const _captureKey = ValueKey('crop-page-capture');

void main() {
  testWidgets('the visible preview follows drag and matches the saved crop', (
    tester,
  ) async {
    final original = await tester.runAsync(_makePhoto);
    Uint8List? cropped;
    await _openCropEditor(
      tester,
      original!,
      size: const Size(375, 680),
      theme: const NoraLightTheme().build(),
      onResult: (result) => cropped = result,
    );

    final preview = find.bySemanticsLabel('圆形头像预览');
    expect(await _previewCenterPixel(tester, preview), [21, 92, 236, 255]);

    await tester.drag(preview, const Offset(-280, 0));
    await tester.pump();
    final visiblePixel = await _previewCenterPixel(tester, preview);
    expect(visiblePixel, [38, 217, 106, 255]);

    await tester.runAsync(() async {
      await tester.tap(find.text('确认上传'));
      await tester.pump();
      await _waitFor(() => cropped != null);
    });
    await tester.pumpAndSettle();
    final pixel = await tester.runAsync(() => _centerPixel(cropped!));
    expect(pixel, visiblePixel);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'landscape with large text supports pinch, slider, reset and cancel',
    (tester) async {
      final original = await tester.runAsync(_makePhoto);
      var returned = false;
      Uint8List? cropped;
      await _openCropEditor(
        tester,
        original!,
        size: const Size(667, 375),
        theme: const NoraDarkTheme().build(),
        textScale: 2,
        onResult: (result) {
          returned = true;
          cropped = result;
        },
      );

      final zoom = find.byType(Slider);
      final preview = tester.getCenter(find.bySemanticsLabel('圆形头像预览'));
      final left = await tester.startGesture(preview - const Offset(24, 0));
      final right = await tester.startGesture(preview + const Offset(24, 0));
      await left.moveBy(const Offset(-28, 0));
      await right.moveBy(const Offset(28, 0));
      await left.up();
      await right.up();
      await tester.pumpAndSettle();
      final pinchZoom = tester.widget<Slider>(zoom).value;
      expect(pinchZoom, greaterThan(1));

      final slider = tester.getRect(zoom);
      await tester.tapAt(Offset(slider.right - 25, slider.center.dy));
      await tester.pumpAndSettle();
      expect(tester.widget<Slider>(zoom).value, greaterThan(pinchZoom));
      await tester.tap(find.text('重置'));
      await tester.pumpAndSettle();
      expect(tester.widget<Slider>(zoom).value, 1);
      expect(find.text('确认上传').hitTestable(), findsOneWidget);

      await tester.runAsync(() async {
        await tester.tap(find.byTooltip('取消裁剪'));
        await tester.pump();
        await _waitFor(() => returned);
      });
      await tester.pumpAndSettle();
      expect(returned, isTrue);
      expect(cropped, isNull);
      expect(tester.takeException(), isNull);
    },
  );
}

Future<void> _openCropEditor(
  WidgetTester tester,
  Uint8List original, {
  required Size size,
  required ThemeData theme,
  double textScale = 1,
  required ValueChanged<Uint8List?> onResult,
}) async {
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    MaterialApp(
      theme: theme,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(textScale),
          disableAnimations: true,
        ),
        child: RepaintBoundary(key: _captureKey, child: child!),
      ),
      home: Builder(
        builder: (context) => Scaffold(
          body: FilledButton(
            onPressed: () async =>
                onResult(await showUserAvatarCropPage(context, original)),
            child: const Text('选择图片'),
          ),
        ),
      ),
    ),
  );
  await tester.runAsync(() async {
    await tester.tap(find.text('选择图片'));
    await tester.pump();
    await _waitFor(
      () => find.bySemanticsLabel('圆形头像预览').evaluate().isNotEmpty,
      onWait: tester.pump,
    );
  });
  await tester.pumpAndSettle();
}

Future<void> _waitFor(
  bool Function() done, {
  Future<void> Function()? onWait,
}) async {
  for (var i = 0; i < 100; i++) {
    if (done()) return;
    await Future<void>.delayed(const Duration(milliseconds: 10));
    await onWait?.call();
  }
  fail('Timed out waiting for the avatar editor');
}

Future<Uint8List> _makePhoto() async {
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  final paint = ui.Paint();
  const colors = [Color(0xFFDA2835), Color(0xFF155CEC), Color(0xFF26D96A)];
  for (var i = 0; i < colors.length; i++) {
    canvas.drawRect(Rect.fromLTWH(i * 64, 0, 64, 64), paint..color = colors[i]);
  }
  final picture = recorder.endRecording();
  final image = await picture.toImage(192, 64);
  try {
    final png = (await image.toByteData(format: ui.ImageByteFormat.png))!;
    return png.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes);
  } finally {
    image.dispose();
    picture.dispose();
  }
}

Future<List<int>> _centerPixel(Uint8List bytes) async {
  final codec = await ui.instantiateImageCodec(bytes);
  final frame = await codec.getNextFrame();
  try {
    expect(frame.image.width, frame.image.height);
    final middle = frame.image.width ~/ 2;
    return await _readPixel(frame.image, middle, middle);
  } finally {
    frame.image.dispose();
    codec.dispose();
  }
}

Future<List<int>?> _previewCenterPixel(WidgetTester tester, Finder preview) {
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(_captureKey),
  );
  final center = boundary.globalToLocal(tester.getCenter(preview));
  return tester.runAsync(() async {
    final frame = await boundary.toImage();
    try {
      return await _readPixel(frame, center.dx.floor(), center.dy.floor());
    } finally {
      frame.dispose();
    }
  });
}

Future<List<int>> _readPixel(ui.Image image, int x, int y) async {
  final pixels = (await image.toByteData())!;
  final offset = 4 * (y * image.width + x);
  return [for (var i = 0; i < 4; i++) pixels.getUint8(offset + i)];
}
