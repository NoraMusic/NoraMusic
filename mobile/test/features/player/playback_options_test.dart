import 'dart:async';
import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/core/services/service_support.dart';
import 'package:noramusic/data/services/cast_repository.dart';
import 'package:noramusic/designsystem/nora_sheet.dart';
import 'package:noramusic/theme/app_theme.dart';
import 'package:noramusic/theme/builtin/nora_light_theme.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/features/catalog/application/catalog_artwork.dart';
import 'package:noramusic/features/library/presentation/library_page.dart';
import 'package:noramusic/features/player/application/audio_playback_service.dart';
import 'package:noramusic/features/player/application/audio_cache_providers.dart';
import 'package:noramusic/features/player/data/audio_file_cache.dart';
import 'package:noramusic/features/player/application/playback_options.dart';
import 'package:noramusic/features/player/application/player_cast.dart';
import 'package:noramusic/features/player/domain/playback_queue_item.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';
import 'package:noramusic/features/player/presentation/song_metadata.dart';
import 'package:noramusic/features/player/presentation/player_page.dart';
import 'package:noramusic/features/settings/presentation/remaining_pages.dart';

import '../../support/catalog_test_doubles.dart';

class _Audio implements PlaybackService {
  int pauses = 0;
  int stops = 0;
  double rate = 1;
  bool failSpeed = false;
  Completer<void>? loading;
  final played = <Track>[];
  @override
  PlaybackState currentPlaybackState = PlaybackState(
    playing: true,
    processingState: AudioProcessingState.ready,
  );
  @override
  Stream<PlaybackState> get playbackStates => const Stream.empty();
  @override
  MediaItem? get currentMediaItem => null;
  @override
  Stream<MediaItem?> get mediaItems => const Stream.empty();
  @override
  Future<void> play(Track track, {AudioQuality? preferred}) async {
    played.add(track);
    await loading?.future;
  }

  @override
  Future<void> pause() async => pauses++;
  @override
  Future<void> stop() async => stops++;
  @override
  Future<void> resume() async {}
  @override
  Future<void> seek(Duration position) async {}
  @override
  Future<void> setSpeed(double speed) async {
    if (failSpeed) throw StateError('unsupported speed');
    rate = speed;
  }
}

class _Cast extends CastRepository {
  static final device = CastDevice(
    'test',
    'Test speaker',
    Uri.parse('http://192.168.1.2/control'),
  );
  int plays = 0;
  int remotePauses = 0;
  int remoteResumes = 0;
  Completer<List<CastDevice>>? discovery;
  @override
  Future<List<CastDevice>> discover(ServiceCall call) async =>
      discovery == null ? [device] : discovery!.future;
  @override
  Future<void> play(
    CastDevice device,
    Uri media,
    ServiceCall call, {
    String? key,
  }) async {
    call.check();
    plays++;
    connected = device;
    trackKey = key;
    state = 'playing';
  }

  @override
  Future<void> pause(ServiceCall call) async {
    call.check();
    remotePauses++;
    state = 'paused';
  }

  @override
  Future<void> resume(ServiceCall call) async {
    call.check();
    remoteResumes++;
    state = 'playing';
  }

  @override
  Future<void> stop(ServiceCall call) async {
    call.check();
    connected = null;
    trackKey = null;
    state = 'stopped';
  }
}

void main() {
  final track = fakeTrack();
  late ProviderContainer container;
  late _Audio audio;
  late _Cast cast;
  late DateTime now;

  Future<void> setup() async {
    audio = _Audio();
    cast = _Cast();
    now = DateTime(2026, 9, 27, 12);
    container = ProviderContainer(
      overrides: [
        catalogArtworkProvider.overrideWith((ref, request) => null),
        songMetadataProvider(track.key.toString()).overrideWith(
          (ref) async => SongMetadata(
            track: PlaybackQueueItem(track: track, catalogTrack: track),
            catalog: track,
          ),
        ),
        audioFileCacheProvider.overrideWithValue(
          AudioFileCache(
            directory: () async => Directory(
              '${Directory.systemTemp.path}/noramusic-test-audio-cache',
            ),
          ),
        ),
        audioPlaybackServiceProvider.overrideWithValue(audio),
        playbackOptionsClockProvider.overrideWithValue(() => now),
        castRepositoryProvider.overrideWithValue(cast),
        castTrackResolverProvider.overrideWithValue(
          (track, call, {device}) async =>
              Uri.parse('https://example.com/song.mp3'),
        ),
        playerLyricsLoaderProvider.overrideWith(
          (ref) =>
              (_, _) async => null,
        ),
        playerCommentsLoaderProvider.overrideWith(
          (ref) =>
              (_, _, _) async => null,
        ),
      ],
    );
    await container.read(playerProvider.notifier).playCatalogTrack(track);
  }

  Future<void> finish(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    container.dispose();
    cast.dispose();
    await tester.pump();
  }

  testWidgets('sleep preset expires once, resets and cancels', (tester) async {
    await setup();
    final options = container.read(playbackOptionsProvider.notifier);
    options.setSleep(15);
    now = now.add(const Duration(minutes: 14));
    await tester.pump(const Duration(seconds: 1));
    expect(audio.pauses, 0);
    options.setSleep(30);
    now = now.add(const Duration(minutes: 29));
    await tester.pump(const Duration(seconds: 1));
    expect(audio.pauses, 0);
    options.setSleep(null);
    now = now.add(const Duration(hours: 2));
    await tester.pump(const Duration(seconds: 2));
    expect(audio.pauses, 0);
    options.setSleep(1);
    now = now.add(const Duration(minutes: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(audio.pauses, 1);
    expect(container.read(playerProvider).isPlaying, isFalse);
    await tester.pump(const Duration(seconds: 3));
    expect(audio.pauses, 1);
    await finish(tester);
  });

  testWidgets('deadline invalidates a pending resolve and late success', (
    tester,
  ) async {
    await setup();
    audio.loading = Completer<void>();
    final pending = container
        .read(playerProvider.notifier)
        .playCatalogTrack(fakeTrack(remoteSongId: '2'));
    container.read(playbackOptionsProvider.notifier).setSleep(1);
    now = now.add(const Duration(minutes: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(audio.stops, 1);
    audio.loading!.complete();
    await pending;
    expect(container.read(playerProvider).isPlaying, isFalse);
    await finish(tester);
  });

  testWidgets('speed failure preserves confirmed rate and retries', (
    tester,
  ) async {
    await setup();
    final options = container.read(playbackOptionsProvider.notifier);
    await options.setSpeed(1.5);
    expect(audio.rate, 1.5);
    expect(container.read(playerProvider).rate, 1.5);
    audio.failSpeed = true;
    await options.setSpeed(2);
    expect(container.read(playerProvider).rate, 1.5);
    expect(container.read(playbackOptionsProvider).error, contains('倍速设置失败'));
    audio.failSpeed = false;
    await options.setSpeed(2);
    expect(container.read(playbackOptionsProvider).error, isNull);
    expect(audio.rate, 2);
    await finish(tester);
  });

  testWidgets('cast scans, sends current track and sleep pauses renderer', (
    tester,
  ) async {
    await setup();
    final subscription = container.listen(playerCastProvider, (_, _) {});
    final controller = container.read(playerCastProvider.notifier);
    await controller.scan();
    expect(
      container.read(playerCastProvider).devices.single.name,
      'Test speaker',
    );
    await controller.play(_Cast.device, track);
    expect(cast.plays, 1);
    expect(cast.trackKey, track.key.toString());
    expect(audio.pauses, 1);
    container.read(playbackOptionsProvider.notifier).setSleep(1);
    now = now.add(const Duration(minutes: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(cast.state, 'paused');
    subscription.close();
    await finish(tester);
  });

  testWidgets('cancelled cast scan discards late devices', (tester) async {
    await setup();
    final subscription = container.listen(playerCastProvider, (_, _) {});
    final controller = container.read(playerCastProvider.notifier);
    cast.discovery = Completer<List<CastDevice>>();
    final pending = controller.scan();
    controller.cancel();
    cast.discovery!.complete([_Cast.device]);
    await pending;
    expect(container.read(playerCastProvider).devices, isEmpty);
    expect(container.read(playerCastProvider).busy, isFalse);
    subscription.close();
    await finish(tester);
  });

  testWidgets('cast keeps the phone silent and follows phone track changes', (
    tester,
  ) async {
    await setup();
    final subscription = container.listen(playerCastProvider, (_, _) {});
    final controller = container.read(playerCastProvider.notifier);
    await controller.play(_Cast.device, track);
    final next = fakeTrack(remoteSongId: 'next');

    await container.read(playerProvider.notifier).playCatalogTrack(next);
    await tester.pump();
    await tester.pump();

    expect(cast.plays, 2);
    expect(cast.trackKey, next.key.toString());
    // The phone is paused once when casting starts; subsequent track changes
    // stay on the renderer and must not restart local audio.
    expect(audio.pauses, 1);
    expect(audio.played, hasLength(1));

    await container.read(playerProvider.notifier).pause();
    await container.read(playerProvider.notifier).resume();
    expect(cast.remotePauses, 1);
    expect(cast.remoteResumes, 1);
    subscription.close();
    await finish(tester);
  });

  testWidgets('exiting cast returns playback to the phone', (tester) async {
    await setup();
    final subscription = container.listen(playerCastProvider, (_, _) {});
    final controller = container.read(playerCastProvider.notifier);
    await controller.play(_Cast.device, track);
    await controller.stop();

    final next = fakeTrack(remoteSongId: 'after-cast');
    await container.read(playerProvider.notifier).playCatalogTrack(next);

    expect(cast.state, 'stopped');
    expect(audio.played.last.key, next.key);
    subscription.close();
    await finish(tester);
  });

  for (final theme in [buildThemeData(noraLightTokens)]) {
    testWidgets(
      'options match reference and custom validation ${theme.brightness}',
      (tester) async {
        await setup();
        await tester.binding.setSurfaceSize(const Size(360, 800));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: theme,
              home: Scaffold(
                body: Builder(
                  builder: (context) => IconButton(
                    icon: const Icon(Icons.more_horiz),
                    onPressed: () =>
                        showNoraSheet(context, child: const PlayerMoreSheet()),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.byIcon(Icons.more_horiz));
        await tester.pumpAndSettle();
        for (final label in ['睡眠定时', '倍速播放', '驾驶模式', '投屏播放', '加入歌单', '歌曲信息']) {
          expect(find.text(label), findsOneWidget);
        }
        await tester.tap(find.text('15 分钟'));
        await tester.pump();
        expect(container.read(playbackOptionsProvider).minutes, 15);
        await tester.tap(find.text('自定义'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), '0');
        await tester.tap(find.text('确定'));
        await tester.pump();
        expect(find.text('请输入 1 到 1440 的整数'), findsOneWidget);
        await tester.enterText(find.byType(TextField), '90');
        await tester.tap(find.text('确定'));
        await tester.pumpAndSettle();
        expect(container.read(playbackOptionsProvider).minutes, 90);
        await tester.tap(find.text('1.25x'));
        await tester.pump();
        expect(audio.rate, 1.25);
        expect(tester.takeException(), isNull);
        await finish(tester);
      },
    );
  }

  testWidgets(
    'join playlist inserts real song and song info plays real pipeline',
    (tester) async {
      await setup();
      final library = container.read(libraryProvider.notifier);
      library.createPlaylist('Test playlist');
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: buildThemeData(noraLightTokens),
            home: Scaffold(
              body: Builder(
                builder: (context) => IconButton(
                  icon: const Icon(Icons.more_horiz),
                  onPressed: () =>
                      showNoraSheet(context, child: const PlayerMoreSheet()),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.byIcon(Icons.more_horiz));
      await tester.pumpAndSettle();
      await tester.tap(find.text('加入歌单'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Test playlist'));
      await tester.pumpAndSettle();
      expect(library.playlists.single.tracks.single.key, track.key);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: buildThemeData(noraLightTokens),
            home: SongInfoPage(trackKey: track.key.toString()),
          ),
        ),
      );
      final playButton = find.text('播放');
      for (var i = 0; i < 20 && playButton.evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(playButton, findsOneWidget);
      await tester.scrollUntilVisible(
        playButton,
        300,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.pump();
      await tester.tap(playButton);
      await tester.pump();
      expect(audio.played, hasLength(2));
      expect(container.read(playerProvider).catalogTrack?.key, track.key);
      await finish(tester);
    },
  );
}
