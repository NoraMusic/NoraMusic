import 'dart:io';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:integration_test/integration_test.dart';
import 'package:noramusic/data/catalog/adapters/demo/demo_catalog.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/features/library/application/library_persistence.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';
import 'package:noramusic/features/settings/application/audio_effects_controller.dart';
import 'package:noramusic/features/settings/presentation/settings_kit.dart';
import 'package:noramusic/features/settings/presentation/settings_state.dart';
import 'package:noramusic/main.dart' as app;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('iOS saves playback settings and switches tracks with fades', (
    tester,
  ) async {
    final flutterErrorHandler = FlutterError.onError;
    final platformErrorHandler = PlatformDispatcher.instance.onError;
    final errorWidgetBuilder = ErrorWidget.builder;
    await app.main();
    FlutterError.onError = flutterErrorHandler;
    PlatformDispatcher.instance.onError = platformErrorHandler;
    ErrorWidget.builder = errorWidgetBuilder;

    final discover = find.byKey(const ValueKey('route-discover'));
    await _waitFor(tester, () => discover.evaluate().isNotEmpty, 'app starts');
    final context = tester.element(discover);
    final container = ProviderScope.containerOf(context);
    final persistence = container.read(libraryPersistenceProvider);
    GoRouter.of(context).go('/settings');

    final fadeRow = find.widgetWithText(ToggleRow, '淡入淡出');
    await _waitFor(tester, () => fadeRow.evaluate().isNotEmpty, 'fade setting');
    await tester.pump(const Duration(milliseconds: 450));
    await Scrollable.ensureVisible(tester.element(fadeRow), alignment: 0.4);
    await tester.pump();
    final toggle = find.descendant(of: fadeRow, matching: find.byType(Switch));
    Future<void> toggleFade() async {
      final enabled = !tester.widget<Switch>(toggle).value;
      await tester.tap(toggle.hitTestable());
      await _waitFor(
        tester,
        () =>
            container.read(settingsProvider).crossfade == enabled &&
            persistence.read('playback-settings')?['crossfade'] == enabled,
        'saved fade preference',
      );
      await tester.pump();
      expect(tester.widget<Switch>(toggle).value, enabled);
    }

    if (!tester.widget<Switch>(toggle).value) await toggleFade();
    await toggleFade();
    await toggleFade();

    final quality = find.widgetWithText(EntryRow, '最高音质');
    await Scrollable.ensureVisible(tester.element(quality), alignment: 0.4);
    await tester.pump();
    await tester.tap(quality.hitTestable());
    final lossless = find.widgetWithText(InkWell, '无损');
    await _waitFor(
      tester,
      () => lossless.evaluate().isNotEmpty,
      'quality options',
    );
    await tester.pump(const Duration(milliseconds: 450));
    await Scrollable.ensureVisible(tester.element(lossless), alignment: 0.4);
    await tester.pump();
    await tester.tap(lossless.hitTestable());
    await _waitFor(
      tester,
      () =>
          container.read(audioEffectsProvider).settings.quality ==
              AudioQuality.lossless &&
          persistence.read(AudioEffectsController.storageKey)?['quality'] ==
              'lossless',
      'saved lossless quality',
    );

    final cancellation = CancellationSignal();
    addTearDown(cancellation.cancel);
    final scope = RequestScope(
      requestId: 'ios-playback-settings',
      generation: 0,
      deadline: DateTime.now().toUtc().add(const Duration(seconds: 10)),
      cancellation: cancellation,
    );
    final demo = DemoCatalog();
    final tracks = [
      for (final id in ['morning', 'rain', 'evening'])
        await demo.getTrack(
          SongKey(sourceCode: SourceCode.demo, remoteSongId: id),
          scope: scope,
        ),
    ];
    final player = container.read(playerProvider.notifier);
    player.setMode(PlaybackMode.sequence);
    Future<void> waitForTrack(Track track) => _waitFor(tester, () {
      final state = container.read(playerProvider);
      return state.catalogTrack?.key == track.key &&
          state.isPlaying &&
          (state.playbackPosition ?? Duration.zero) >
              const Duration(milliseconds: 200);
    }, 'playing ${track.title}');

    await player.playCatalogQueue(tracks);
    await waitForTrack(tracks[0]);
    player.next();
    await waitForTrack(tracks[1]);
    await player.seekPosition(const Duration(milliseconds: 23650));
    await waitForTrack(tracks[2]);
    await player.pause();
  }, skip: !Platform.isIOS);
}

Future<void> _waitFor(
  WidgetTester tester,
  bool Function() ready,
  String phase,
) async {
  final timer = Stopwatch()..start();
  while (!ready() && timer.elapsed < const Duration(seconds: 15)) {
    await tester.pump(const Duration(milliseconds: 100));
    await Future<void>.delayed(const Duration(milliseconds: 40));
  }
  expect(ready(), isTrue, reason: phase);
}
