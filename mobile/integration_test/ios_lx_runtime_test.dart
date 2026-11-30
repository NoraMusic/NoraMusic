import 'dart:io';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:integration_test/integration_test.dart';
import 'package:noramusic/data/catalog/adapters/demo/demo_catalog.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/source_record.dart';
import 'package:noramusic/features/catalog/presentation/catalog_widgets.dart';
import 'package:noramusic/features/discover/presentation/discover_notifier.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';
import 'package:noramusic/features/sources/application/source_manager_providers.dart';
import 'package:noramusic/main.dart' as app;

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('iOS imports, activates and plays an LX file alongside Mock', (
    tester,
  ) async {
    final temporary = await Directory.systemTemp.createTemp('nora-lx-test');
    addTearDown(() => temporary.delete(recursive: true));
    final asset = await rootBundle.load(iosLxTestScriptAsset);
    final script = await File('${temporary.path}/nora-lx-test.js').writeAsBytes(
      asset.buffer.asUint8List(asset.offsetInBytes, asset.lengthInBytes),
    );
    final stalled = await File('${temporary.path}/nora-lx-timeout.js')
        .writeAsString('/*\n * @name NoraMusic 超时测试\n */\nwhile (true) {}');
    var selected = script;

    // Replace the system Files selection only. Persistence, Pigeon, QuickJS
    // execution, and playback all run through their production entry points.
    const picker = MethodChannel('miguelruivo.flutter.plugins.filepicker');
    binding.defaultBinaryMessenger.setMockMethodCallHandler(picker, (
      call,
    ) async {
      expect(call.method, 'custom');
      expect(call.arguments['allowedExtensions'], ['js']);
      return [
        {
          'path': selected.path,
          'name': selected.uri.pathSegments.last,
          'size': await selected.length(),
        },
      ];
    });
    addTearDown(
      () =>
          binding.defaultBinaryMessenger.setMockMethodCallHandler(picker, null),
    );

    final flutterErrorHandler = FlutterError.onError;
    final platformErrorHandler = PlatformDispatcher.instance.onError;
    final errorWidgetBuilder = ErrorWidget.builder;
    await app.main();
    FlutterError.onError = flutterErrorHandler;
    PlatformDispatcher.instance.onError = platformErrorHandler;
    ErrorWidget.builder = errorWidgetBuilder;

    final discover = find.byKey(const ValueKey('route-discover'));
    await _waitFor(tester, () => discover.evaluate().isNotEmpty, 'discover');
    final context = tester.element(discover.first);
    final router = GoRouter.of(context);
    final container = ProviderScope.containerOf(context);
    container.read(discoverSourceProvider.notifier).set('demo');
    final mockPlaylist = find.text('NoraMusic 试听歌单');
    router.push('/settings/sources');

    final importButton = find.byKey(const ValueKey('import-source'));
    await _waitFor(
      tester,
      () => importButton.evaluate().isNotEmpty,
      'import control',
    );
    await tester.pump(const Duration(milliseconds: 400));
    await tester.ensureVisible(importButton);
    await tester.tap(importButton);
    SourceRecord? record(String name) => container
        .read(sourceManagerProvider)
        .records
        .where((record) => record.displayName == name)
        .firstOrNull;
    const sampleName = 'NoraMusic 洛雪测试';
    await _waitFor(tester, () => record(sampleName) != null, 'imported script');

    Future<void> activate(String name) async {
      final id = record(name)!.id;
      final toggle = find.byKey(ValueKey('source-toggle-${id.value}'));
      await _waitFor(
        tester,
        () => toggle.evaluate().isNotEmpty,
        'source switch',
      );
      if (tester.widget<Switch>(toggle).value) return;
      await tester.ensureVisible(toggle);
      await tester.tap(toggle);
    }

    await activate(sampleName);
    await _waitFor(tester, () {
      final active = container.read(sourceManagerProvider).active;
      return active.isReady && active.scriptId == record(sampleName)!.id;
    }, 'native inited handshake');

    final play = find.text('播放洛雪测试曲');
    await _waitFor(
      tester,
      () => play.evaluate().isNotEmpty,
      'sample playback action',
    );
    await tester.ensureVisible(play);
    await tester.tap(play);
    await _waitFor(tester, () {
      final player = container.read(playerProvider);
      return player.catalogTrack?.key == iosLxTestTrack.key &&
          player.isPlaying &&
          (player.playbackPosition ?? Duration.zero) >
              const Duration(milliseconds: 250);
    }, 'audio from native musicUrl');
    expect(
      container.read(playerProvider).duration,
      const Duration(seconds: 24),
    );
    await container.read(playerProvider.notifier).pause();
    if (router.canPop() && router.state.uri.path == '/player') router.pop();
    await tester.pump(const Duration(milliseconds: 420));

    selected = stalled;
    await tester.ensureVisible(importButton);
    await tester.tap(importButton);
    const stalledName = 'NoraMusic 超时测试';
    await _waitFor(
      tester,
      () => record(stalledName) != null,
      'timeout fixture imported',
    );
    await activate(stalledName);
    await _waitFor(tester, () {
      final source = container.read(sourceManagerProvider);
      return !source.busy &&
          record(stalledName)?.runtimeStatus == SourceRuntimeStatus.failed;
    }, 'infinite loop deadline');
    await activate(sampleName);
    await _waitFor(tester, () {
      final active = container.read(sourceManagerProvider).active;
      return active.isReady && active.scriptId == record(sampleName)!.id;
    }, 'valid source works after timeout');

    router.go('/discover');
    await _waitFor(
      tester,
      () => mockPlaylist.hitTestable().evaluate().isNotEmpty,
      'return to Mock',
    );
    await tester.tap(mockPlaylist.hitTestable().first);
    final mockTrack = find
        .byWidgetPredicate(
          (widget) =>
              widget is CatalogTrackRow &&
              widget.track.key.remoteSongId == 'evening',
        )
        .hitTestable();
    await _waitFor(
      tester,
      () => mockTrack.evaluate().isNotEmpty,
      'Mock playlist track',
    );
    await tester.pump(const Duration(milliseconds: 420));
    await tester.tap(mockTrack.first);
    await _waitFor(tester, () {
      final player = container.read(playerProvider);
      return player.catalogTrack?.key.sourceCode == SourceCode.demo &&
          player.isPlaying &&
          (player.playbackPosition ?? Duration.zero) >
              const Duration(milliseconds: 250);
    }, 'Mock playback while LX is active');
    expect(container.read(sourceManagerProvider).active.isReady, isTrue);
  }, skip: !Platform.isIOS);
}

Future<void> _waitFor(
  WidgetTester tester,
  bool Function() ready,
  String phase,
) async {
  final time = Stopwatch()..start();
  while (!ready() && time.elapsed < const Duration(seconds: 20)) {
    await tester.pump(const Duration(milliseconds: 100));
    await Future<void>.delayed(const Duration(milliseconds: 40));
  }
  expect(ready(), isTrue, reason: phase);
}
