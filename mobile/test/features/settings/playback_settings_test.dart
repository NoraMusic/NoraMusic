import 'dart:io';
import 'dart:ui' as ui;

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/data/cloud/cloud_store.dart';
import 'package:noramusic/theme/app_theme.dart';
import 'package:noramusic/theme/builtin/nora_light_theme.dart';
import 'package:noramusic/features/library/application/library_persistence.dart';
import 'package:noramusic/features/settings/presentation/settings_kit.dart';
import 'package:noramusic/features/settings/presentation/settings_page.dart';
import 'package:noramusic/features/settings/presentation/settings_state.dart';

import '../../library/library_persistence_test.dart' show FailingStore;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    for (final entry in {
      'Roboto': 'NORA_TEST_FONT',
      'MaterialIcons': 'NORA_TEST_ICON_FONT',
    }.entries) {
      final path = Platform.environment[entry.value];
      if (path == null) continue;
      await (FontLoader(entry.key)..addFont(
            File(path).readAsBytes().then((bytes) => bytes.buffer.asByteData()),
          ))
          .load();
    }
  });

  test(
    'playback settings default on and survive a real database reopen',
    () async {
      final dir = await Directory.systemTemp.createTemp(
        'nora-playback-settings',
      );
      final file = File('${dir.path}/settings.sqlite');
      var store = CloudStore(NativeDatabase(file));
      var persistence = LibraryPersistence(store);
      await persistence.initialize();
      var container = ProviderContainer(
        overrides: [libraryPersistenceProvider.overrideWithValue(persistence)],
      );
      expect(container.read(settingsProvider).autoSourceSwitchEnabled, isTrue);
      expect(container.read(settingsProvider).skipOnPlaybackFailure, isTrue);
      expect(container.read(settingsProvider).crossfade, isTrue);
      expect(container.read(settingsProvider).preloadPages, isTrue);
      expect(container.read(settingsProvider).cacheLimitLabel, '4GB');
      await container
          .read(settingsProvider.notifier)
          .setAutoSourceSwitchEnabled(true);
      await container
          .read(settingsProvider.notifier)
          .setSkipOnPlaybackFailure(true);
      container.dispose();
      persistence.dispose();
      await store.close();
      store = CloudStore(NativeDatabase(file));
      persistence = LibraryPersistence(store);
      await persistence.initialize();
      container = ProviderContainer(
        overrides: [libraryPersistenceProvider.overrideWithValue(persistence)],
      );
      try {
        expect(
          container.read(settingsProvider).autoSourceSwitchEnabled,
          isTrue,
        );
        expect(container.read(settingsProvider).skipOnPlaybackFailure, isTrue);
      } finally {
        container.dispose();
        persistence.dispose();
        await store.close();
        await dir.delete(recursive: true);
      }
    },
  );

  test('failed save stays visible and can be retried', () async {
    final store = FailingStore();
    final persistence = LibraryPersistence(store);
    final container = ProviderContainer(
      overrides: [libraryPersistenceProvider.overrideWithValue(persistence)],
    );
    try {
      final settings = container.read(settingsProvider.notifier);
      await settings.setSkipOnPlaybackFailure(true);
      expect(container.read(settingsProvider).skipOnPlaybackFailure, isTrue);
      expect(container.read(settingsProvider).playbackSettingsError, isNotNull);
      expect(persistence.read('playback-settings'), isNull);
      store.fail = false;
      await settings.setSkipOnPlaybackFailure(true);
      expect(container.read(settingsProvider).skipOnPlaybackFailure, isTrue);
      expect(container.read(settingsProvider).autoSourceSwitchEnabled, isTrue);
      expect(container.read(settingsProvider).playbackSettingsError, isNull);
    } finally {
      container.dispose();
      persistence.dispose();
      await store.close();
    }
  });

  for (final scale in [1.0, 1.5, 2.0]) {
    testWidgets('independent switches at compact width and text scale=$scale', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final boundary = GlobalKey();
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: buildThemeData(noraLightTokens),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(scale)),
              child: child!,
            ),
            home: RepaintBoundary(key: boundary, child: const SettingsPage()),
          ),
        ),
      );
      final skip = find.widgetWithText(ToggleRow, '失败继续下一首');
      await tester.ensureVisible(skip);
      await tester.pump(const Duration(milliseconds: 500));
      await tester.tap(
        find.descendant(of: skip, matching: find.byType(Switch)),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(container.read(settingsProvider).skipOnPlaybackFailure, isFalse);
      expect(container.read(settingsProvider).autoSourceSwitchEnabled, isTrue);
      expect(
        tester.getTopLeft(find.text('失败继续下一首')).dy,
        greaterThan(tester.getTopLeft(find.text('自动换源')).dy),
      );
      expect(tester.takeException(), isNull);
      final output = Platform.environment['NORA_VISUAL_OUTPUT'];
      if (output != null) {
        await tester.ensureVisible(find.widgetWithText(ToggleRow, '自动换源'));
        await tester.pump(const Duration(milliseconds: 500));
        await tester.runAsync(() async {
          final image =
              await (boundary.currentContext!.findRenderObject()!
                      as RenderRepaintBoundary)
                  .toImage();
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          await Directory(output).create(recursive: true);
          await File('$output/playback-settings-$scale.png')
              .writeAsBytes(bytes!.buffer.asUint8List());
          image.dispose();
        });
      }
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
}
