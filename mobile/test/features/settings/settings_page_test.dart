import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/features/settings/presentation/settings_kit.dart';
import 'package:noramusic/features/settings/presentation/settings_page.dart';
import 'package:noramusic/theme/builtin/nora_dark_theme.dart';
import 'package:noramusic/theme/builtin/nora_light_theme.dart';

Widget _wrap({required bool dark, double textScale = 1.0}) {
  final tokens = dark ? noraDarkTokens : noraLightTokens;
  return ProviderScope(
    child: MaterialApp(
      theme: ThemeData(brightness: tokens.brightness, extensions: [tokens]),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(textScale),
        ),
        child: child!,
      ),
      home: const SettingsPage(),
    ),
  );
}

void main() {
  testWidgets(
    'renders grouped liquid glass settings cards without BlurStyle.outer shadows',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(375, 812));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(_wrap(dark: false));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('设置'), findsOneWidget);
      expect(find.text('搜索设置项…'), findsOneWidget);
      expect(find.text('NAS 备份'), findsOneWidget);
      expect(find.text('外观与主题'), findsOneWidget);
      expect(find.text('主题设置'), findsOneWidget);
      expect(find.text('通知设置'), findsOneWidget);
      expect(find.text('播放'), findsOneWidget);
      expect(find.byType(SettingsGroupCard), findsWidgets);

      // 确认页面内不存在会造成“双下巴”锐利边框伪影的 BlurStyle.outer DecoratedBox 阴影
      final decoratedBoxes = tester.widgetList<DecoratedBox>(
        find.byType(DecoratedBox),
      );
      for (final box in decoratedBoxes) {
        final decoration = box.decoration;
        if (decoration is BoxDecoration && decoration.boxShadow != null) {
          for (final shadow in decoration.boxShadow!) {
            expect(shadow.blurStyle, isNot(BlurStyle.outer));
          }
        }
      }
      expect(tester.takeException(), isNull);
    },
  );

  for (final dark in [false, true]) {
    for (final size in [const Size(375, 812), const Size(768, 1024)]) {
      testWidgets(
        'renders settings page without overflow dark=$dark size=$size with enlarged text',
        (tester) async {
          await tester.binding.setSurfaceSize(size);
          addTearDown(() => tester.binding.setSurfaceSize(null));

          await tester.pumpWidget(_wrap(dark: dark, textScale: 1.35));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 300));

          expect(find.text('NAS 备份'), findsOneWidget);
          expect(find.text('主题设置'), findsOneWidget);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
}
