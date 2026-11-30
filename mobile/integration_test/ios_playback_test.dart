import 'dart:io';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:integration_test/integration_test.dart';
import 'package:noramusic/core/services/service_support.dart';
import 'package:noramusic/data/catalog/catalog_providers.dart';
import 'package:noramusic/data/cloud/backup_repository.dart';
import 'package:noramusic/data/cloud/cloud_repository.dart';
import 'package:noramusic/designsystem/glass/ios_chrome.dart';
import 'package:noramusic/designsystem/source_chip.dart';
import 'package:noramusic/designsystem/track_row.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/features/catalog/presentation/catalog_widgets.dart';
import 'package:noramusic/features/discover/presentation/discover_notifier.dart';
import 'package:noramusic/features/library/application/download_metadata.dart';
import 'package:noramusic/features/library/application/download_rules.dart';
import 'package:noramusic/features/library/application/library_persistence.dart';
import 'package:noramusic/features/library/application/local_music.dart';
import 'package:noramusic/features/library/presentation/library_page.dart';
import 'package:noramusic/features/library/presentation/offline_page.dart';
import 'package:noramusic/features/player/application/audio_cache_providers.dart';
import 'package:noramusic/features/player/application/audio_playback_service.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';
import 'package:noramusic/features/settings/application/cache_storage.dart';
import 'package:noramusic/features/settings/application/audio_effects_controller.dart';
import 'package:noramusic/main.dart' as app;
import 'package:noramusic/routing/route_ids.dart';
import 'package:path/path.dart' as p;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('iOS Mock playback, downloads, equalizer, settings and backup', (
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
    final playlist = find.text('NoraMusic 试听歌单');
    await _until(tester, () => discover.evaluate().isNotEmpty, 'discover');
    final context = tester.element(discover);
    final container = ProviderScope.containerOf(context);
    final router = GoRouter.of(context);
    final player = container.read(playerProvider.notifier);

    expect(
      container
          .read(musicPlatformRegistryProvider)
          .registeredSources
          .map((source) => source.value),
      orderedEquals(['kw', 'kg', 'tx', 'wy', 'mg', 'demo']),
    );
    await tester.tap(find.text('搜索歌曲、歌手、歌单…').hitTestable());
    await _until(
      tester,
      () => find.text('热门搜索').hitTestable().evaluate().isNotEmpty,
      'platform hot searches',
    );
    await tester.pump(const Duration(milliseconds: 420));
    final sourcePicker = find.byType(InlineSourceSelector).hitTestable();
    expect(tester.widget<InlineSourceSelector>(sourcePicker).value, 'all');
    await tester.tap(sourcePicker);
    await _until(
      tester,
      () => find.text('选择音源').hitTestable().evaluate().isNotEmpty,
      'search source sheet',
    );
    await tester.pump(const Duration(milliseconds: 420));
    for (final label in ['聚合', '酷我', '酷狗', 'QQ', '网易', '咪咕']) {
      expect(find.text(label).hitTestable(), findsWidgets);
    }
    expect(find.text('演示'), findsNothing);
    await tester.tap(find.text('网易').hitTestable());
    await _until(
      tester,
      () =>
          sourcePicker.evaluate().length == 1 &&
          tester.widget<InlineSourceSelector>(sourcePicker).value == 'wy',
      'search source changed',
    );
    router.pop();
    container.read(discoverSourceProvider.notifier).set('demo');
    await _until(
      tester,
      () => playlist.hitTestable().evaluate().isNotEmpty,
      'mock playlist in the selected demo source',
    );

    router.push(RouteIds.search('暮色', sourceCode: 'demo'));
    final evening = find
        .byWidgetPredicate(
          (widget) => widget is CatalogTrackRow && widget.track.title == '暮色',
        )
        .hitTestable();
    await _until(tester, () => evening.evaluate().isNotEmpty, 'search results');
    await tester.pump(const Duration(milliseconds: 420));
    await tester.tap(evening);
    await _until(tester, () {
      final state = container.read(playerProvider);
      return state.currentTrack?.title == '暮色' && state.isPlaying;
    }, 'audio from a search result');
    await player.pause();
    router.pop();
    await _until(
      tester,
      () => playlist.evaluate().isNotEmpty,
      'return to discover',
    );
    await tester.pump(const Duration(milliseconds: 420));
    await tester.tap(playlist.first);

    final playAll = find.text('播放全部');
    await _until(
      tester,
      () => playAll.evaluate().isNotEmpty,
      'playlist play all',
    );
    await tester.pump(const Duration(milliseconds: 420));
    await tester.tap(playAll.first);
    final replace = find.text('替换并播放');
    await _until(
      tester,
      () => replace.evaluate().isNotEmpty,
      'playlist confirmation',
    );
    await tester.pump(const Duration(milliseconds: 250));
    await tester.tap(replace);
    await _until(tester, () {
      final state = container.read(playerProvider);
      return state.currentTrack?.title == '晨光' &&
          state.isPlaying &&
          (state.playbackPosition ?? Duration.zero) >
              const Duration(milliseconds: 250);
    }, 'audio position advancing');
    expect(
      container.read(playerProvider).duration,
      const Duration(seconds: 24),
    );

    final nativeChrome = find.byType(IosChrome, skipOffstage: false);
    expect(nativeChrome, findsNWidgets(2));

    await player.seekPosition(const Duration(seconds: 7));
    router.push('/player?view=lyrics');
    await _until(
      tester,
      () => find.text('第一段旋律').evaluate().isNotEmpty,
      'timed lyrics',
    );
    expect(nativeChrome, findsNothing);
    await player.pause();
    await _until(
      tester,
      () => !container.read(playerProvider).isPlaying,
      'pause',
    );
    player.next();
    await _until(tester, () {
      final state = container.read(playerProvider);
      return state.currentTrack?.title == '雨后' && state.isPlaying;
    }, 'next queued track');
    await player.pause();
    expect(
      container.read(playerProvider).recentTracks.map((track) => track.title),
      containsAll(['晨光', '雨后']),
    );
    router.pop();
    await tester.pump();
    if (!MediaQuery.disableAnimationsOf(context)) {
      expect(nativeChrome, findsNothing);
    }
    await _until(
      tester,
      () => nativeChrome.evaluate().length == 2,
      'native chrome restored after dismissing the player',
    );

    final track = container.read(playerProvider).catalogTrack!;
    final library = container.read(libraryProvider.notifier);
    final title = 'iOS smoke ${DateTime.now().microsecondsSinceEpoch}';
    expect(library.createPlaylist(title), isTrue);
    final id = library.playlists
        .singleWhere((playlist) => playlist.title == title)
        .id;
    expect(library.addTrack(id, track), isTrue);
    if (!container
        .read(playerProvider)
        .favorites
        .contains(track.key.toString())) {
      player.toggleFav(track.key.toString(), track: track);
    }
    final persistence = container.read(libraryPersistenceProvider);
    await persistence.flush();
    final stored = await persistence.store!.get(
      LibraryPersistence.bucket,
      'player-library',
    );
    expect(stored?['value']?['favorites'], contains(track.key.toString()));
    expect(
      persistence
          .load()
          .playlists
          .singleWhere((playlist) => playlist.id == id)
          .tracks
          .single
          .key,
      track.key,
    );

    final audioCache = container.read(audioFileCacheProvider);
    final localMock = const String.fromEnvironment('NORA_IOS_MOCK_MEDIA_BASE')
        .isEmpty;
    if (localMock) {
      expect(
        (await audioCache.cachedTracks()).map((track) => track.title),
        containsAll(['晨光', '雨后']),
      );
      router.go('/library/offline');
      await _until(
        tester,
        () => find.byType(OfflinePage).evaluate().isNotEmpty,
        'offline library opens',
      );
      await _until(
        tester,
        () => find.text('雨后').evaluate().isNotEmpty,
        'cached Mock track is listed offline',
      );
    }

    router.go('/settings');
    final settingsSearch = find.text('搜索设置项…').hitTestable();
    await _until(
      tester,
      () => settingsSearch.evaluate().isNotEmpty,
      'settings search entry',
    );
    await tester.pump(const Duration(milliseconds: 420));
    await tester.tap(settingsSearch);
    final query = find.byType(TextField);
    await _until(tester, () => query.evaluate().isNotEmpty, 'settings search');
    await tester.enterText(query, '权限与后台');
    await _until(
      tester,
      () => find.text('没有匹配的设置项').evaluate().isNotEmpty,
      'unavailable controls omitted from settings search',
    );
    await tester.enterText(query, '均衡器');
    await _until(
      tester,
      () => find.text('均衡器与音效').evaluate().isNotEmpty,
      'equalizer in settings search',
    );
    await tester.enterText(query, '缓存');
    final storage = find.text('存储与缓存').hitTestable();
    await _until(tester, () => storage.evaluate().isNotEmpty, 'storage result');
    await tester.tap(storage);
    final limit = find.text('512MB');
    await _until(tester, () => limit.evaluate().isNotEmpty, 'storage settings');
    await tester.ensureVisible(limit);
    await tester.pump(const Duration(milliseconds: 420));
    await tester.tap(limit);
    await _until(
      tester,
      () =>
          container.read(cacheUsageProvider).asData?.value.maxBytes ==
          cacheLimits['512MB'],
      'cache limit updates',
    );

    if (localMock) {
      expect(await audioCache.usedBytes(), greaterThan(0));
      await container.read(audioPlaybackServiceProvider).stop();
      final clear = find.byTooltip('清除音频缓存');
      await tester.ensureVisible(clear);
      await tester.pump();
      await tester.tap(clear);
      final confirm = find.text('清理').hitTestable();
      await _until(
        tester,
        () => confirm.evaluate().isNotEmpty,
        'cache clearing confirmation',
      );
      await tester.pump(const Duration(milliseconds: 250));
      await tester.tap(confirm);
      await _until(
        tester,
        () => container.read(audioCacheUsageProvider).asData?.value == 0,
        'audio cache cleared',
      );

      router.go('/library/downloads');
      await _until(
        tester,
        () => find.text('下载管理').evaluate().isNotEmpty,
        'download manager',
      );
      container
          .read(downloadRulesProvider.notifier)
          .update(const DownloadRules(cover: false));
      expect(library.createDownloadTask(track), isTrue);
      bool showsProgress() => find
          .byWidgetPredicate(
            (widget) =>
                widget is LinearProgressIndicator &&
                widget.semanticsLabel == '下载进度' &&
                widget.value != null &&
                widget.value! > 0 &&
                widget.value! < 1,
          )
          .evaluate()
          .isNotEmpty;
      await _until(tester, showsProgress, 'byte progress on the task card');
      await tester.tap(find.byTooltip('取消').hitTestable());
      final retry = find.byTooltip('重试').hitTestable();
      await _until(
        tester,
        () =>
            library.downloads.single.status == DownloadTaskStatus.cancelled &&
            retry.evaluate().isNotEmpty,
        'cancelled task',
      );
      await tester.tap(retry);
      await _until(tester, showsProgress, 'progress after retry');
      await _until(tester, () {
        final task = library.downloads.single;
        return task.status == DownloadTaskStatus.completed &&
            task.metadataStatus == 'complete';
      }, 'completed download and timed lyrics');
      final downloaded = library.downloads.single;
      expect(await File(downloaded.path!).exists(), isTrue);
      expect(
        await File(p.setExtension(downloaded.path!, '.lrc')).exists(),
        isTrue,
      );
      await persistence.flush();
      final disk = await persistence.store!.get(
        LibraryPersistence.bucket,
        LibraryPersistence.id,
      );
      final files = disk!['value']['downloads'] as List;
      expect(files.single['path'], p.basename(downloaded.path!));
      expect(
        await container
            .read(localMusicRepositoryProvider)
            .resolveDownloaded(track),
        File(downloaded.path!).uri,
      );

      final recorder = PictureRecorder();
      Canvas(recorder)
        ..drawColor(const Color(0xff166ea1), BlendMode.src)
        ..drawRect(
          const Rect.fromLTWH(64, 0, 64, 128),
          Paint()..color = const Color(0xffffda6e),
        );
      final picture = recorder.endRecording();
      final cover = picture.toImageSync(128, 128);
      final bytes = (await cover.toByteData(format: ImageByteFormat.png))!
          .buffer
          .asUint8List();
      cover.dispose();
      picture.dispose();
      final call = ServiceCall();
      try {
        final outcome =
            await FileDownloadMetadataService(
              loadDetails: (track, _) async => track,
              loadLyrics: (_, _) async => null,
              loadCover: (_, _) async => bytes,
              writer: null,
            ).process(
              track,
              downloaded.path!,
              const DownloadRules(basic: false, lyrics: false),
              call,
            );
        expect(outcome.pendingReason, isNull);
      } finally {
        call.finish();
      }
      container.read(localMusicRepositoryProvider).invalidate();
      container.invalidate(localAudioTagsProvider);
      container.invalidate(localEmbeddedTagsProvider);

      final rowWithArtwork = find
          .byWidgetPredicate(
            (widget) =>
                widget is TrackRow &&
                widget.title == track.title &&
                widget.cover is MemoryImage,
          )
          .hitTestable();
      router.go('/library/local');
      await _until(
        tester,
        () => rowWithArtwork.evaluate().isNotEmpty,
        'cover in local music',
      );

      router.go('/library/offline');
      final onlyDownloads = find
          .widgetWithText(TextButton, '已下载')
          .hitTestable();
      await _until(
        tester,
        () => onlyDownloads.evaluate().isNotEmpty,
        'downloaded offline filter',
      );
      await tester.tap(onlyDownloads);
      final localTrack = find.text(track.title).hitTestable();
      await _until(
        tester,
        () =>
            localTrack.evaluate().isNotEmpty &&
            rowWithArtwork.evaluate().isNotEmpty,
        'downloaded song and cover in offline library',
      );
      await tester.tap(localTrack.first);
      await _until(tester, () {
        final playing = container.read(playerProvider);
        final effects = container.read(audioEffectsProvider);
        return playing.currentTrack?.title == track.title &&
            playing.isPlaying &&
            effects.sessionId != null &&
            effects.capabilities.equalizer;
      }, 'native equalizer playback after clearing the cache');
      expect(await audioCache.usedBytes(), 0);
      final cancellation = CancellationSignal();
      try {
        final lyrics = await container
            .read(localMusicRepositoryProvider)
            .lyrics(
              container.read(playerProvider).catalogTrack!.key,
              container.read(localMusicProvider).files,
              cancellation,
            );
        expect(lyrics?.lines, isNotEmpty);
      } finally {
        cancellation.cancel();
      }

      final miniPlayer = find.byKey(const ValueKey('ios-player-chrome'));
      await _until(
        tester,
        () =>
            miniPlayer.evaluate().length == 1 &&
            tester.widget<IosChrome>(miniPlayer).artwork is MemoryImage,
        'downloaded artwork in the native mini player',
      );
      IosChromePlayback miniPlayback() =>
          tester.widget<IosChrome>(miniPlayer).playback!;
      final start = miniPlayback().positionMs;
      await _until(tester, () {
        final sample = miniPlayback();
        return sample.moving &&
            sample.durationMs == 24000 &&
            sample.positionMs >= start + 1400;
      }, 'advancing native mini player timeline');

      await player.pause();
      await _until(tester, () => !miniPlayback().moving, 'mini player pauses');
      final paused = miniPlayback().positionMs;
      await tester.pump(const Duration(milliseconds: 450));
      expect(miniPlayback().positionMs, paused);
      await player.seekPosition(const Duration(seconds: 16));
      await _until(
        tester,
        () => miniPlayback().positionMs == 16000 && !miniPlayback().moving,
        'mini player snaps to the paused seek position',
      );
      await tester.pump(const Duration(milliseconds: 450));
      await player.resume();
      await _until(
        tester,
        () => miniPlayback().moving && miniPlayback().positionMs > 16250,
        'mini player resumes from the new position',
      );

      router.push('/player/effects');
      final vocal = find.text('人声').hitTestable();
      await _until(
        tester,
        () => vocal.evaluate().isNotEmpty,
        'equalizer choices',
      );
      await tester.tap(vocal);
      await _until(tester, () {
        final effects = container.read(audioEffectsProvider);
        return effects.temporarySettings?.preset == '人声' &&
            effects.applyError == null &&
            !effects.pending;
      }, 'vocal EQ applied by the active file engine');
      await player.pause();
    }

    router.go('/account');
    final backup = find.text('云备份');
    await _until(tester, () => backup.evaluate().isNotEmpty, 'backup entry');
    await tester.ensureVisible(backup);
    await tester.pump(const Duration(milliseconds: 420));
    await tester.tap(backup);
    await _until(
      tester,
      () => find.text('生成本地备份').evaluate().isNotEmpty,
      'backup export opens without signing in',
    );
    expect(find.text('选择备份文件恢复'), findsOneWidget);

    final cloud = container.read(cloudRepositoryProvider);
    final backups = BackupRepository(cloud);
    final backupId = 'ios-backup-${DateTime.now().microsecondsSinceEpoch}';
    await cloud.saveLocalPlaylist({
      'id': backupId,
      'title': 'iOS 备份样例',
      'entries': <Object>[],
    });
    final exported = BackupDocument.decode(
      (await backups.exportLocal()).encode(),
    );
    expect(exported.playlists.map((item) => item['id']), contains(backupId));
    await cloud.store.remove('local-playlists', backupId);
    final call = ServiceCall();
    try {
      await backups.restore(exported, call, replace: false);
      expect(
        (await cloud.localPlaylists()).map((item) => item['id']),
        contains(backupId),
      );
    } finally {
      call.finish();
    }
  }, skip: !Platform.isIOS);
}

Future<void> _until(
  WidgetTester tester,
  bool Function() ready,
  String phase,
) async {
  final clock = Stopwatch()..start();
  while (!ready() && clock.elapsed < const Duration(seconds: 25)) {
    await tester.pump(const Duration(milliseconds: 100));
    await Future<void>.delayed(const Duration(milliseconds: 40));
  }
  expect(
    ready(),
    isTrue,
    reason: 'The expected iOS state did not arrive: $phase',
  );
}
