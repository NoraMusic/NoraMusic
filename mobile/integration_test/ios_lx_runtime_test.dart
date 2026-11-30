import 'dart:async';
import 'dart:io';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:integration_test/integration_test.dart';
import 'package:noramusic/data/catalog/adapters/demo/demo_catalog.dart';
import 'package:noramusic/domain/models/provider_payload.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/source_record.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/features/catalog/presentation/catalog_track_actions.dart';
import 'package:noramusic/features/catalog/presentation/catalog_widgets.dart';
import 'package:noramusic/features/discover/presentation/discover_notifier.dart';
import 'package:noramusic/features/library/application/download_rules.dart';
import 'package:noramusic/features/library/presentation/library_page.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';
import 'package:noramusic/features/sources/application/source_manager_providers.dart';
import 'package:noramusic/main.dart' as app;

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('iOS activates LX sources, plays and downloads songs', (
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
    Future<void> importSelectedScript() async {
      await _waitFor(
        tester,
        () => importButton.evaluate().isNotEmpty,
        'import control',
      );
      await tester.pump(const Duration(milliseconds: 420));
      await tester.ensureVisible(importButton);
      final visibleImport = importButton.hitTestable();
      await _waitFor(
        tester,
        () => visibleImport.evaluate().isNotEmpty,
        'visible import control',
      );
      await tester.tap(visibleImport);
    }

    await importSelectedScript();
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
      await tester.ensureVisible(toggle);
      final visibleToggle = toggle.hitTestable();
      await _waitFor(
        tester,
        () => visibleToggle.evaluate().isNotEmpty &&
            tester.widget<Switch>(visibleToggle).onChanged != null,
        'source switch ready',
      );
      if (tester.widget<Switch>(visibleToggle).value) return;
      await tester.tap(visibleToggle);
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
    await importSelectedScript();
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

    // Serve an original fixture over HTTP. The LX bridge and the normal
    // download service handle these tracks as ordinary online catalog songs.
    final player = container.read(playerProvider.notifier);
    await player.pause();
    final sample = await DemoPlaybackResolver(
      cacheDirectory: () async => temporary,
      enabled: true,
      mediaBase: '',
    ).resolve(container.read(playerProvider).catalogTrack!);
    final audio = await File.fromUri(Uri.parse(sample.url)).readAsBytes();
    final midpoint = audio.length ~/ 2;
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final finishTransfers = Completer<void>();
    addTearDown(() async {
      await server.close(force: true);
      if (!finishTransfers.isCompleted) finishTransfers.complete();
    });
    server.listen((request) async {
      try {
        final response = request.response
          ..headers.contentType = ContentType('audio', 'wav')
          ..contentLength = audio.length;
        response.add(audio.sublist(0, midpoint));
        await response.flush();
        await finishTransfers.future;
        response.add(audio.sublist(midpoint));
        await response.close();
      } on IOException {
        // The fixture server may be closed during test cleanup.
      }
    });

    const downloadSource = 'NoraMusic 下载测试';
    selected = await File('${temporary.path}/nora-lx-download-test.js')
        .writeAsString('''
/*
 * @name $downloadSource
 */
lx.on(lx.EVENT_NAMES.request, ({info}) => new Promise(resolve => {
  setTimeout(() => resolve('http://127.0.0.1:${server.port}/' + info.musicInfo.songmid + '.wav'), 800);
}));
lx.send(lx.EVENT_NAMES.inited, {sources: {
  kw: {name: '酷我', type: 'music', actions: ['musicUrl'], qualitys: ['128k']}
}});
''');
    router.push('/settings/sources');
    await importSelectedScript();
    await _waitFor(
      tester,
      () => record(downloadSource) != null,
      'download script',
    );
    await activate(downloadSource);
    await _waitFor(tester, () {
      final active = container.read(sourceManagerProvider).active;
      return active.isReady && active.scriptId == record(downloadSource)!.id;
    }, 'download source active');

    Track onlineTrack(String id, String title) {
      final key = SongKey(sourceCode: SourceCode.kw, remoteSongId: id);
      final now = DateTime.now().toUtc();
      return Track(
        key: key,
        title: title,
        artists: const [ArtistRef(name: 'NoraMusic')],
        sourceLabel: '酷我',
        providerPayload: ProviderPayload(
          key: key,
          fetchedAt: now,
          completeness: PayloadCompleteness.complete,
          musicInfo: {
            'source': 'kw',
            'songmid': id,
            'name': title,
            'singer': 'NoraMusic',
            'meta': {'songId': id},
          },
        ),
        createdAt: now,
        updatedAt: now,
      );
    }

    final first = onlineTrack('nora-download-a', '下载测试曲 A');
    final second = onlineTrack('nora-download-b', '下载测试曲 B');
    final library = container.read(libraryProvider.notifier);
    container
        .read(downloadRulesProvider.notifier)
        .update(const DownloadRules(basic: false, cover: false, lyrics: false));
    unawaited(showCatalogTrackActions(tester.element(importButton), first));
    final downloadAction = find.text('下载').hitTestable();
    await _waitFor(
      tester,
      () => downloadAction.evaluate().isNotEmpty,
      'download action',
    );
    await tester.pump(const Duration(milliseconds: 420));
    await tester.tap(downloadAction);
    final quality = find.text('标准 128k').hitTestable();
    await _waitFor(
      tester,
      () => quality.evaluate().isNotEmpty,
      'LX quality choice',
    );
    await tester.pump(const Duration(milliseconds: 420));
    await tester.tap(quality);
    await tester.pump();
    expect(
      library.createDownloadTask(second, quality: AudioQuality.standard),
      isTrue,
    );

    final keys = {first.key, second.key};
    Iterable<DownloadTask> tasks() =>
        library.downloads.where((task) => keys.contains(task.track.key));
    expect(tasks().length, 2);
    expect(
      tasks().map((task) => task.status),
      everyElement(DownloadTaskStatus.resolving),
    );
    router.go('/library/downloads');
    await _waitFor(tester, () {
      return tasks().every(
        (task) =>
            task.status == DownloadTaskStatus.downloading &&
            (task.progress ?? 0) > 0 &&
            (task.progress ?? 0) < 1,
      );
    }, 'both downloads report bytes');
    expect(find.byTooltip('取消').hitTestable(), findsWidgets);
    finishTransfers.complete();
    await _waitFor(
      tester,
      () =>
          tasks().every((task) => task.status == DownloadTaskStatus.completed),
      'both online songs are downloaded',
    );
    for (final task in tasks()) {
      expect(task.resolvedQuality, '128k');
      expect(await File(task.path!).length(), audio.length);
    }
    await server.close(force: true);
    await container.read(sourceManagerProvider.notifier).manager.deactivate();

    router.go('/library/offline');
    final downloaded = find.widgetWithText(TextButton, '已下载').hitTestable();
    await _waitFor(
      tester,
      () => downloaded.evaluate().isNotEmpty,
      'offline filter',
    );
    await tester.pump(const Duration(milliseconds: 420));
    await tester.tap(downloaded);
    final saved = find.text(first.title).hitTestable();
    await _waitFor(
      tester,
      () => saved.evaluate().isNotEmpty,
      'downloaded song in offline library',
    );
    await tester.tap(saved.first);
    await _waitFor(tester, () {
      final state = container.read(playerProvider);
      return state.currentTrack?.title == first.title &&
          state.isPlaying &&
          (state.playbackPosition ?? Duration.zero) >
              const Duration(milliseconds: 250);
    }, 'downloaded song plays without the media server or script');
    await player.pause();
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
