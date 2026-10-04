import 'dart:async';
import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart';
import 'package:xml/xml.dart';
import 'package:noramusic/features/player/application/audio_playback_service.dart';
import 'package:noramusic/features/player/data/audio_file_cache.dart';
import 'package:noramusic/domain/services/track_resolver.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';

import '../../support/catalog_test_doubles.dart';

class _Player implements AudioPlayer {
  final durations = StreamController<Duration?>.broadcast();
  final loadEvents = StreamController<int>.broadcast();
  final loads = <Completer<Duration?>>[];
  final preloads = <bool>[];
  final playerStates = StreamController<PlayerState>.broadcast();
  Completer<void>? _playCompletion;
  int playCalls = 0;
  @override
  Duration? duration;
  @override
  bool playing = false;
  @override
  ProcessingState processingState = ProcessingState.idle;
  @override
  Duration get bufferedPosition => Duration.zero;
  @override
  double get speed => 1;
  @override
  Stream<Duration> get positionStream => const Stream.empty();
  @override
  Stream<Duration?> get durationStream => durations.stream;
  @override
  Stream<PlayerState> get playerStateStream => playerStates.stream;
  @override
  Stream<PlaybackEvent> get playbackEventStream => const Stream.empty();
  @override
  Stream<PlayerException> get errorStream => const Stream.empty();

  void emitDuration(Duration? value) {
    duration = value;
    durations.add(value);
  }

  @override
  Future<Duration?> setAudioSource(
    AudioSource source, {
    bool preload = true,
    int? initialIndex,
    Duration? initialPosition,
  }) {
    processingState = ProcessingState.loading;
    preloads.add(preload);
    final reply = Completer<Duration?>();
    loads.add(reply);
    loadEvents.add(loads.length);
    return reply.future;
  }

  Future<void> waitForLoadCount(int count) async {
    if (loads.length >= count) return;
    await loadEvents.stream.firstWhere((actual) => actual >= count);
  }

  @override
  Future<void> play() {
    if (playing) return Future.value();
    playCalls++;
    playing = true;
    playerStates.add(PlayerState(playing, processingState));
    // just_audio's play future lasts until playback ends, pauses or stops.
    return (_playCompletion = Completer<void>()).future;
  }
  @override
  Future<void> pause() async {
    playing = false;
    playerStates.add(PlayerState(playing, processingState));
    _playCompletion?.complete();
    _playCompletion = null;
  }
  @override
  Future<void> stop() => pause();
  @override
  Future<void> dispose() async {
    await pause();
    await durations.close();
    await loadEvents.close();
    await playerStates.close();
  }
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _flush() async {
  for (var i = 0; i < 10; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _Player player;
  late NoraAudioHandler handler;
  late Directory directory;
  late File file;
  final track = fakeTrack(remoteSongId: 'duration');

  setUp(() async {
    player = _Player();
    handler = NoraAudioHandler(player: player);
    directory = await Directory.systemTemp.createTemp('nora-duration-');
    file = await File('${directory.path}/synthetic.mp3').create();
  });
  tearDown(() async {
    await handler.dispose();
    await directory.delete(recursive: true);
  });

  test(
    'notification keeps original song identity and uses the resource artwork',
    () async {
      final resource = Track(
        key: fakeTrack(remoteSongId: 'resource').key,
        title: 'Resource',
        artists: track.artists,
        sourceLabel: track.sourceLabel,
        coverUrl: Uri.parse('https://images.example.org/resource.jpg'),
        createdAt: testNow,
        updatedAt: testNow,
      );
      final play = handler.playTrack(
        resource,
        originalTrack: track,
        localUri: file.uri,
      );
      await player.waitForLoadCount(1);
      player.loads.single.complete(const Duration(seconds: 210));
      await play;
      expect(handler.mediaItem.value!.id, track.key.toString());
      expect(handler.mediaItem.value!.title, track.title);
      expect(handler.mediaItem.value!.artUri, resource.coverUrl);
    },
  );

  test('online cache playback defers media probing until play', () async {
    final cache = AudioFileCache(
      directory: () async => directory,
      validate: (_, _) async {},
    );
    handler.bindCache(cache, () => true);
    final play = handler.playTrack(
      track,
      resolvedResource: ResolvedTrackUrl(
        key: track.key,
        url: 'https://cdn.example.com/song.mp3',
        quality: '128k',
        platform: SourceCode.kw,
        fromCache: false,
        runtimeGeneration: 1,
      ),
    );
    await player.waitForLoadCount(1);
    expect(player.preloads, [false]);
    player.loads.single.complete(null);
    await play;
  });

  test(
    'load result updates system media duration, late valid events refine it',
    () async {
      final play = handler.playTrack(track, localUri: file.uri);
      await player.waitForLoadCount(1);
      expect(player.loads, hasLength(1));
      player.emitDuration(const Duration(seconds: 999));
      await _flush();
      expect(handler.mediaItem.value!.duration, isNull);
      player.loads.single.complete(const Duration(seconds: 210));
      await play;
      expect(handler.mediaItem.value!.duration, const Duration(seconds: 210));
      player.emitDuration(const Duration(seconds: 212));
      await _flush();
      expect(handler.mediaItem.value!.duration, const Duration(seconds: 212));
      player.emitDuration(null);
      player.emitDuration(Duration.zero);
      await _flush();
      expect(handler.mediaItem.value!.duration, const Duration(seconds: 212));
    },
  );

  test('unknown load duration can become available after ready', () async {
    final play = handler.playTrack(track, localUri: file.uri);
    await player.waitForLoadCount(1);
    player.loads.single.complete(null);
    await play;
    expect(handler.mediaItem.value!.duration, isNull);
    player.emitDuration(const Duration(seconds: 90));
    await _flush();
    expect(handler.mediaItem.value!.duration, const Duration(seconds: 90));
  });

  test(
    'old load completion cannot overwrite the next track duration',
    () async {
      final first = handler.playTrack(track, localUri: file.uri);
      await player.waitForLoadCount(1);
      final next = fakeTrack(remoteSongId: 'next');
      final second = handler.playTrack(next, localUri: file.uri);
      await player.waitForLoadCount(2);
      expect(player.loads, hasLength(2));
      player.loads.last.complete(const Duration(seconds: 90));
      await second;
      player.loads.first.complete(const Duration(seconds: 300));
      await first;
      expect(handler.mediaItem.value!.id, next.key.toString());
      expect(handler.mediaItem.value!.duration, const Duration(seconds: 90));
      player.duration = const Duration(seconds: 90);
      player.durations.add(const Duration(seconds: 300));
      await _flush();
      expect(handler.mediaItem.value!.duration, const Duration(seconds: 90));
    },
  );

  test('stopped load and duration callbacks cannot resurrect media', () async {
    final play = handler.playTrack(track, localUri: file.uri);
    await player.waitForLoadCount(1);
    await handler.stop();
    player.loads.single.complete(const Duration(seconds: 300));
    await play;
    player.emitDuration(const Duration(seconds: 999));
    await _flush();
    expect(handler.mediaItem.value!.duration, isNull);
    expect(player.playing, isFalse);
  });

  test('system media controls dispatch queue and favorite actions', () async {
    final actions = <String>[];
    handler.localControl = (action, _) async {
      actions.add(action);
    };
    handler.setFavorite(true);

    await handler.skipToPrevious();
    await handler.skipToNext();
    await handler.customAction('favorite');

    expect(actions, ['previous', 'next', 'favorite']);
    final controls = handler.playbackState.value.controls;
    expect(
      controls.map((control) => control.action),
      containsAll(<MediaAction>[
        MediaAction.skipToPrevious,
        MediaAction.skipToNext,
        MediaAction.custom,
      ]),
    );
  });

  test('system media control icons survive Android release shrinking', () {
    handler.setFavorite(true);
    final keep = XmlDocument.parse(
      File('android/app/src/main/res/raw/audio_service_keep.xml')
          .readAsStringSync(),
    ).rootElement.getAttribute(
      'keep',
      namespace: 'http://schemas.android.com/tools',
    )!.split(',').map((entry) => entry.trim()).toSet();
    for (final control in handler.playbackState.value.controls) {
      expect(keep, contains('@${control.androidIcon}'),
          reason: '${control.label} is resolved by resource name at runtime');
      if (control.customAction != null) {
        final icon = File('android/app/src/main/res/${control.androidIcon}.xml');
        expect(icon.existsSync(), isTrue);
        expect(XmlDocument.parse(icon.readAsStringSync()).rootElement.name.local,
            'vector');
      }
    }
  });
  test(
    'system controls pause once and resume across repeated cycles',
    () async {
      final load = handler.playTrack(track, localUri: file.uri);
      await player.waitForLoadCount(1);
      player.processingState = ProcessingState.ready;
      player.loads.single.complete(const Duration(seconds: 210));
      await load;
      await handler.localPause();

      handler.localControl = (action, _) async {
        if (action == 'play') await handler.localPlay();
        if (action == 'pause') await handler.localPause();
      };
      for (var cycle = 0; cycle < 3; cycle++) {
        final play = handler.click();
        await _flush();
        expect(player.playing, isTrue);
        expect(handler.playbackState.value.playing, isTrue);
        expect(
          handler.playbackState.value.controls[1],
          MediaControl.pause.copyWith(action: MediaAction.playPause),
        );
        final playCalls = player.playCalls;

        await handler.click();
        await _flush();

        expect(player.playing, isFalse);
        expect(player.playCalls, playCalls);
        expect(handler.playbackState.value.playing, isFalse);
        expect(
          handler.playbackState.value.controls[1],
          MediaControl.play.copyWith(action: MediaAction.playPause),
        );
        await play;
      }
    },
  );

  test(
    'system play resumes a loaded track if the app control is stale',
    () async {
      final load = handler.playTrack(track, localUri: file.uri);
      await player.waitForLoadCount(1);
      player.loads.single.complete(const Duration(seconds: 210));
      await load;
      await handler.localPause();
      expect(player.playing, isFalse);

      // Simulate a recreated/stale Flutter controller that accepts the command
      // but does not reach the audio engine.
      handler.localControl = (action, _) async {};
      await handler.play();

      expect(player.playing, isTrue);
    },
  );
}
