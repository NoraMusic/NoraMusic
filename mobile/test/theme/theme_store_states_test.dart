import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/features/theme_store/application/theme_store_controller.dart';
import 'package:noramusic/features/theme_store/domain/theme_store_item.dart';
import 'package:noramusic/features/theme_store/presentation/theme_store_page.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

class FixedStore extends ThemeStoreController {
  FixedStore(this.initial);
  final ThemeStoreState initial;
  @override
  ThemeStoreState build() => initial;
  @override
  Future<void> refresh() async {}
}

void main() {
  Future<void> mount(WidgetTester tester, ThemeStoreState state) async {
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          themeStoreControllerProvider.overrideWith(() => FixedStore(state)),
        ],
        child: MaterialApp(
          theme: ThemeData(extensions: [NoraThemeTokens.lightFallback]),
          home: const RepaintBoundary(
            key: ValueKey('capture'),
            child: ThemeStorePage(),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  testWidgets('connection error is distinct from an empty backend', (
    tester,
  ) async {
    await mount(tester, const ThemeStoreState(error: '连接后端后才能浏览和下载主题。'));
    expect(find.text('连接后端后才能浏览和下载主题。'), findsOneWidget);
    expect(find.text('暂无主题'), findsNothing);
    expect(find.text('后端设置'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'empty backend explains administrator upload, with no built-in cards',
    (tester) async {
      await mount(tester, const ThemeStoreState());
      expect(find.text('暂无主题'), findsOneWidget);
      expect(find.text('管理员还没有发布主题，请在后端上传并发布。'), findsOneWidget);
      expect(find.text('下载'), findsNothing);
      expect(tester.takeException(), isNull);
      final output = Platform.environment['NORA_THEME_SCREENSHOT_DIR'];
      if (output != null) {
        final boundary = tester.renderObject<RenderRepaintBoundary>(
          find.byKey(const ValueKey('capture')),
        );
        await tester.runAsync(() async {
          final image = await boundary.toImage(pixelRatio: 2);
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          await Directory(output).create(recursive: true);
          await File('$output/app-theme-store-empty.png')
              .writeAsBytes(bytes!.buffer.asUint8List());
          image.dispose();
        });
      }
    },
  );
  testWidgets('login requirement exposes retry without fake empty content', (
    tester,
  ) async {
    await mount(tester, const ThemeStoreState(error: '此后端要求登录后使用主题。'));
    expect(find.text('此后端要求登录后使用主题。'), findsOneWidget);
    expect(find.text('暂无主题'), findsNothing);
    await tester.tap(find.text('重试'));
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('package metadata wraps on a narrow phone without overflow', (
    tester,
  ) async {
    await mount(
      tester,
      ThemeStoreState(
        themes: [
          ThemeStoreItem(
            id: 'lan-green',
            name: '局域网青绿',
            description: 'Physical device review theme',
            author: 'A very long theme author name that must wrap safely',
            version: '1.0.0',
            previewColors: const [0xffeaf4ef, 0xff1f8a70],
            downloadUrl: 'api/v1/themes/lan-green/download',
            isPackage: true,
            packageSize: '510 B',
          ),
        ],
      ),
    );
    expect(
      find.text('A very long theme author name that must wrap safely'),
      findsOneWidget,
    );
    expect(find.text('Pro'), findsNothing);
    expect(find.text('0'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
