import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/features/library/application/library_persistence.dart';
import 'package:noramusic/features/settings/presentation/settings_state.dart';
import 'package:noramusic/features/settings/presentation/startup_playback_toggle.dart';
import 'package:noramusic/theme/builtin/nora_dark_theme.dart';
import 'package:noramusic/theme/builtin/nora_light_theme.dart';

void main() {
  testWidgets(
    'switch defaults off, persists and preserves other playback settings',
    (tester) async {
      final persistence = LibraryPersistence();
      await persistence.write('playback-settings', {
        'autoSourceSwitchEnabled': false,
        'skipOnPlaybackFailure': false,
      });
      final container = ProviderContainer(
        overrides: [libraryPersistenceProvider.overrideWithValue(persistence)],
      );
      addTearDown(container.dispose);
      addTearDown(persistence.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: const NoraLightTheme().build(),
            home: const Scaffold(body: StartupPlaybackToggle()),
          ),
        ),
      );
      expect(tester.widget<Switch>(find.byType(Switch)).value, isFalse);
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      expect(tester.widget<Switch>(find.byType(Switch)).value, isTrue);
      expect(persistence.read('playback-settings'), {
        'crossfade': true,
        'autoPlayOnStartup': true,
        'autoSourceSwitchEnabled': false,
        'skipOnPlaybackFailure': false,
      });
      final restarted = ProviderContainer(
        overrides: [libraryPersistenceProvider.overrideWithValue(persistence)],
      );
      addTearDown(restarted.dispose);
      expect(restarted.read(settingsProvider).autoPlayOnStartup, isTrue);
    },
  );

  test(
    'saves fade preference independently of other playback settings',
    () async {
      final persistence = LibraryPersistence();
      addTearDown(persistence.dispose);
      await persistence.writeConfirmed('playback-settings', {
        'autoPlayOnStartup': true,
        'autoSourceSwitchEnabled': false,
        'skipOnPlaybackFailure': false,
      });
      ProviderContainer createContainer() => ProviderContainer(
        overrides: [libraryPersistenceProvider.overrideWithValue(persistence)],
      );
      final container = createContainer();
      addTearDown(container.dispose);
      expect(container.read(settingsProvider).crossfade, isTrue);
      await container.read(settingsProvider.notifier).setCrossfade(false);

      final restarted = createContainer();
      addTearDown(restarted.dispose);
      final settings = restarted.read(settingsProvider);
      expect(settings.crossfade, isFalse);
      expect(settings.autoPlayOnStartup, isTrue);
      expect(settings.autoSourceSwitchEnabled, isFalse);
      expect(settings.skipOnPlaybackFailure, isFalse);
    },
  );

  for (final size in [
    const Size(375, 667),
    const Size(667, 375),
    const Size(1024, 768),
  ]) {
    for (final brightness in Brightness.values) {
      testWidgets(
        'toggle fits $size, $brightness, large text and reduced motion',
        (tester) async {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          await tester.pumpWidget(
            ProviderScope(
              child: MaterialApp(
                theme: brightness == Brightness.dark
                    ? const NoraDarkTheme().build()
                    : const NoraLightTheme().build(),
                home: MediaQuery(
                  data: MediaQueryData(
                    size: size,
                    textScaler: const TextScaler.linear(2),
                    disableAnimations: true,
                  ),
                  child: const Scaffold(
                    body: SafeArea(
                      child: Padding(
                        padding: EdgeInsets.all(16),
                        child: StartupPlaybackToggle(),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
          expect(find.text('打开软件自动播放'), findsOneWidget);
          expect(find.text('恢复本机上次的队列、歌曲和播放模式'), findsOneWidget);
          expect(tester.takeException(), isNull);
          expect(
            tester.getSize(find.byType(Switch)).height,
            greaterThanOrEqualTo(48),
          );
        },
      );
    }
  }
}
