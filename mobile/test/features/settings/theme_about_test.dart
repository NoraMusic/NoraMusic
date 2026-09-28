import 'dart:io';
import 'dart:ui' as ui;

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/app/theme_manager.dart';
import 'package:noramusic/app/theme_mode_controller.dart';
import 'package:noramusic/data/cloud/cloud_store.dart';
import 'package:noramusic/designsystem/ambient_blobs.dart';
import 'package:noramusic/designsystem/nora_theme.dart';
import 'package:noramusic/features/library/application/library_persistence.dart';
import 'package:noramusic/features/settings/application/about_controller.dart';
import 'package:noramusic/features/settings/presentation/settings_state.dart';
import 'package:noramusic/features/settings/presentation/theme_about_pages.dart';

class FailingStore extends CloudStore {
  FailingStore() : super(NativeDatabase.memory());
  bool fail = true;
  @override
  Future<void> put(String bucket, String id, Map<String, dynamic> value) async {
    if (fail) throw StateError('fixture failure');
    await super.put(bucket, id, value);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    for (final entry in {
      'Roboto': 'NORA_TEST_FONT',
      'MaterialIcons': 'NORA_TEST_ICON_FONT',
    }.entries) {
      final path = Platform.environment[entry.value];
      if (path == null) continue;
      final loader = FontLoader(entry.key)
        ..addFont(
          File(path).readAsBytes().then((bytes) => bytes.buffer.asByteData()),
        );
      await loader.load();
    }
  });

  test(
    'appearance rehydrates all choices and rapid palette changes keep latest',
    () async {
      final store = CloudStore(NativeDatabase.memory());
      final persistence = LibraryPersistence(store);
      await persistence.initialize();
      var container = ProviderContainer(
        overrides: [libraryPersistenceProvider.overrideWithValue(persistence)],
      );
      container.read(themeModeProvider.notifier).setMode(ThemeMode.system);
      container.read(settingsProvider.notifier).setAmbientEffects(false);
      final manager = container.read(themeManagerProvider.notifier);
      await Future.wait([
        manager.switchTheme('ocean'),
        manager.switchTheme('forest'),
      ]);
      await persistence.flush();
      container.dispose();
      final reloaded = LibraryPersistence(store);
      await reloaded.initialize();
      container = ProviderContainer(
        overrides: [libraryPersistenceProvider.overrideWithValue(reloaded)],
      );
      expect(container.read(themeModeProvider), ThemeMode.system);
      expect(container.read(currentThemeConfigProvider).id, 'forest');
      expect(container.read(settingsProvider).ambientEffects, isFalse);
      await container.read(themeManagerProvider.notifier).resetToDefault();
      expect(container.read(currentThemeConfigProvider).id, 'nora');
      container.dispose();
      await store.close();
    },
  );

  test('save failure retains choice and retry persists it', () async {
    final store = FailingStore();
    final persistence = LibraryPersistence(store);
    final container = ProviderContainer(
      overrides: [libraryPersistenceProvider.overrideWithValue(persistence)],
    );
    await container.read(themeManagerProvider.notifier).switchTheme('sunset');
    expect(persistence.error.value, isNotNull);
    expect(container.read(currentThemeConfigProvider).id, 'sunset');
    store.fail = false;
    await persistence.retry();
    expect(persistence.error.value, isNull);
    final row = await store.get(LibraryPersistence.bucket, 'theme-palette');
    expect(row!['value'], {'id': 'sunset'});
    container.dispose();
    await store.close();
  });

  test('invalid saved mode and palette recover to defaults', () async {
    final persistence = LibraryPersistence();
    await persistence.write('theme-mode', {'mode': 99});
    await persistence.write('theme-palette', {'id': []});
    final container = ProviderContainer(
      overrides: [libraryPersistenceProvider.overrideWithValue(persistence)],
    );
    expect(container.read(themeModeProvider), ThemeMode.dark);
    expect(container.read(currentThemeConfigProvider).id, 'nora');
    container.dispose();
    persistence.dispose();
  });

  for (final dark in [false, true]) {
    for (final about in [false, true]) {
      testWidgets(
        'settings page dark=$dark about=$about fits enlarged compact screen',
        (tester) async {
          tester.view.physicalSize = const Size(360, 900);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          final persistence = LibraryPersistence();
          await persistence.write('theme-effects', {'ambient': false});
          final container = ProviderContainer(
            overrides: [
              libraryPersistenceProvider.overrideWithValue(persistence),
              appVersionProvider.overrideWith(
                (_) async => const AppVersionInfo('1.2.3', '42'),
              ),
            ],
          );
          addTearDown(container.dispose);
          final key = GlobalKey();
          await tester.pumpWidget(
            UncontrolledProviderScope(
              container: container,
              child: MaterialApp(
                theme: dark ? NoraTheme.dark : NoraTheme.light,
                home: MediaQuery(
                  data: const MediaQueryData(
                    textScaler: TextScaler.linear(1.4),
                  ),
                  child: RepaintBoundary(
                    key: key,
                    child: about
                        ? const AboutPage()
                        : const ThemeSettingsPage(),
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          if (about) {
            expect(find.text('v1.2.3 · 构建 42'), findsOneWidget);
          } else {
            await tester.tap(find.byKey(const ValueKey('palette-ocean')));
            await tester.pumpAndSettle();
            expect(container.read(currentThemeConfigProvider).id, 'ocean');
            await tester.tap(find.text('系统'));
            await tester.pumpAndSettle();
            expect(container.read(themeModeProvider), ThemeMode.system);
            expect(find.byType(AmbientBlobs), findsNothing);
          }
          final output = Platform.environment['NORA_VISUAL_OUTPUT'];
          if (output != null) {
            await tester.runAsync(() async {
              final image =
                  await (key.currentContext!.findRenderObject()!
                          as RenderRepaintBoundary)
                      .toImage();
              final bytes = await image.toByteData(
                format: ui.ImageByteFormat.png,
              );
              await Directory(output).create(recursive: true);
              await File(
                '$output/${about ? 'about' : 'theme'}-${dark ? 'dark' : 'light'}.png',
              ).writeAsBytes(bytes!.buffer.asUint8List());
              image.dispose();
            });
          }
          await tester.pumpWidget(const SizedBox.shrink());
        },
      );
    }
  }

  testWidgets(
    'about retries version and external page failures, opens licenses',
    (tester) async {
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      var fail = true;
      final pages = <String>[];
      messenger.setMockMethodCallHandler(AboutRepository.channel, (call) async {
        if (fail) throw PlatformException(code: 'FIXTURE_FAILURE');
        if (call.method == 'appInfo') {
          return {'version': '2.0', 'buildNumber': '10'};
        }
        pages.add((call.arguments as Map)['page'] as String);
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(AboutRepository.channel, null),
      );
      final persistence = LibraryPersistence();
      await persistence.write('theme-effects', {'ambient': false});
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            libraryPersistenceProvider.overrideWithValue(persistence),
          ],
          child: MaterialApp(theme: NoraTheme.light, home: const AboutPage()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('版本信息读取失败，重试'), findsOneWidget);
      fail = false;
      await tester.tap(find.text('版本信息读取失败，重试'));
      await tester.pumpAndSettle();
      expect(find.text('v2.0 · 构建 10'), findsOneWidget);
      await tester.tap(find.text('项目地址'));
      await tester.pumpAndSettle();
      expect(pages, ['project']);
      await tester.tap(find.text('意见反馈'));
      await tester.pumpAndSettle();
      expect(pages.last, 'feedback');
      fail = true;
      await tester.tap(find.text('项目地址'));
      await tester.pumpAndSettle();
      expect(find.text('无法打开浏览器，请重试'), findsOneWidget);
      await tester.ensureVisible(find.text('开源依赖许可证'));
      await tester.tap(find.text('开源依赖许可证'));
      await tester.pumpAndSettle();
      expect(find.byType(LicensePage), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
