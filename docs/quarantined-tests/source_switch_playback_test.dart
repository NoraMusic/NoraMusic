import 'dart:async';
import 'dart:io';

import 'package:audio_service/audio_service.dart' as audio;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart';
import 'package:noramusic/domain/models/lyrics.dart';
import 'package:noramusic/domain/models/active_source_state.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/domain/services/track_resolver.dart';
import 'package:noramusic/features/library/application/library_persistence.dart';
import 'package:noramusic/features/player/application/audio_playback_service.dart';
import 'package:noramusic/features/player/data/audio_file_cache.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart'
    as app;
import 'package:noramusic/features/settings/presentation/settings_state.dart';

import '../../mobile/test/support/source_switch_test_support.dart';

class _LocalTestHttp extends HttpOverrides {}

class _AudioPlayer implements AudioPlayer {
  final states = StreamController<PlayerState>.broadcast();
  final positions = StreamController<Duration>.broadcast();
  final errors = StreamController<PlayerException>.broadcast();
  final loads = <Uri>[];
  final seeks = <Duration>[];
  Future<void> Function(Uri)? onLoad;
  @override
  Duration? duration = const Duration(seconds: 200);
  @override
  bool playing = false;
  @override
  ProcessingState processingState = ProcessingState.idle;
  @override
  Duration get bufferedPosition => Duration.zero;
  @override
  double get speed => 1;
  @override
  Stream<Duration> get positionStream => positions.stream;
  @override
  Stream<Duration?> get durationStream => const Stream.empty();
  @override
  Stream<PlayerState> get playerStateStream => states.stream;
  @override
  Stream<PlaybackEvent> get playbackEventStream => const Stream.empty();
  @override
  Stream<PlayerException> get errorStream => errors.stream;

  void emit() => states.add(PlayerState(playing, processingState));
  @override
  Future<Duration?> setAudioSource(
    AudioSource source, {
    bool preload = true,
    int? initialIndex,
    Duration? initialPosition,
  }) async {
    final uri = (source as UriAudioSource).uri;
    loads.add(uri);
    processingState = ProcessingState.loading;
    emit();
    await onLoad?.call(uri);
    processingState = ProcessingState.ready;
    emit();
    return duration;
  }

  @override
  Future<void> play() async {
    playing = true;
    emit();
  }

  @override
  Future<void> pause() async {
    playing = false;
    emit();
  }

  @override
  Future<void> stop() async {
    playing = false;
    processingState = ProcessingState.idle;
    emit();
  }

  @override
  Future<void> seek(Duration? position, {int? index}) async {
    seeks.add(position!);
    positions.add(position);
  }

  @override
  Future<void> dispose() async {
    await states.close();
    await positions.close();
    await errors.close();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> flush() async {
  for (var i = 0; i < 30; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late SourceSwitchFixture fixture;
  late _AudioPlayer engine;
  late NoraAudioHandler handler;
  late AudioPlaybackService service;
  late ProviderContainer container;
  late app.PlayerNotifier player;
  final lyricSources = <String>[];

  setUp(() {
    fixture = SourceSwitchFixture();
    engine = _AudioPlayer();
    handler = NoraAudioHandler(player: engine)..bindResolver(fixture.resolver);
    service = AudioPlaybackService(
      handler,
      fixture.catalog,
      coordinator: fixture.coordinator,
      allowSwitch: () =>
          container.read(settingsProvider).autoSourceSwitchEnabled,
    );
    lyricSources.clear();
    container = ProviderContainer(
      overrides: [
        libraryPersistenceProvider.overrideWithValue(fixture.persistence),
        audioPlaybackServiceProvider.overrideWithValue(service),
        app.playerLyricsLoaderProvider.overrideWith(
          (ref) => (track, _) async {
            lyricSources.add(track.key.sourceCode.value);
            return LyricsDocument(
              trackKey: track.key,
              lines: const [],
              sourceCode: track.key.sourceCode,
              fetchedAt: DateTime.now().toUtc(),
            );
          },
        ),
      ],
    );
    player = container.read(app.playerProvider.notifier);
  });
  tearDown(() async {
    container.dispose();
    service.dispose();
    await handler.dispose();
    fixture.dispose();
  });

  Future<void> cacheTrack(Track track) async {
    final root = await Directory.systemTemp.createTemp('nora-match-cache');
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() async {
      await server.close(force: true);
      await root.delete(recursive: true);
    });
    final bytes = [73, 68, 51, ...List.filled(100, 0)];
    server.listen((request) async {
      request.response.headers.contentType = ContentType('audio', 'mpeg');
      request.response.contentLength = bytes.length;
      request.response.add(bytes);
      await request.response.close();
    });
    final cache = AudioFileCache(
      directory: () async => root,
      validate: (_, _) async {},
    );
    final source = cache.source(
      track,
      ResolvedTrackUrl(
        key: track.key,
        url: 'http://127.0.0.1:${server.port}/audio',
        quality: '320k',
        platform: track.key.sourceCode,
        fromCache: false,
        runtimeGeneration: 1,
      ),
    );
    await HttpOverrides.runWithHttpOverrides(() async {
      await (await source.request()).stream.drain<void>();
      await source.completion;
    }, _LocalTestHttp());
    await source.close();
    handler.bindCache(cache, () => false);
  }

  for (final autoSwitch in [false, true]) {
    for (final skip in [false, true]) {
      test('switch=$autoSwitch skip=$skip obeys failure policy', () async {
        await container
            .read(settingsProvider.notifier)
            .setAutoSourceSwitchEnabled(autoSwitch);
        await container
            .read(settingsProvider.notifier)
            .setSkipOnPlaybackFailure(skip);
        fixture.runtime.onResolve = (platform, _) async {
          if (platform.value == 'tx') throw sourceFailure();
        };
        final broken = matchingTrack('tx', title: 'Removed Song');
        final good = matchingTrack('kw', id: 'good');
        await player.playCatalogQueue([broken, good]);
        await flush();
        final state = container.read(app.playerProvider);
        expect(state.catalogTrack!.key, skip ? good.key : broken.key);
        expect(state.isPlaying, skip);
        expect(fixture.catalog.searches.length, autoSwitch ? 4 : 0);
        expect(state.playbackError == null, skip);
      });
    }
  }

  test('Qishui plays while switch is off, keeping original identity and lyrics link', () async {
    final original = matchingTrack('qs');
    await player.playCatalogTrack(original);
    await flush();
    final state = container.read(app.playerProvider);
    expect(state.isPlaying, isTrue);
    expect(state.catalogTrack, same(original));
    expect(state.resourceTrack!.key.sourceCode.value, 'kw');
    expect(handler.mediaItem.value!.id, original.key.toString());
    expect(
      handler.mediaItem.value!.extras!['resourceKey'],
      matchingTrack('kw').key.toString(),
    );
    expect(state.lyrics!.trackKey, original.key);
    expect(lyricSources, ['kw']);
    player.toggleFav(original.key.toString());
    expect(
      container.read(app.playerProvider).favoriteCatalogTracks.keys,
      contains(original.key.toString()),
    );
    expect(state.recentTracks.single.key, original.key);
  });

  test(
    'original resource failure switches platform without advancing the queue',
    () async {
      await container
          .read(settingsProvider.notifier)
          .setAutoSourceSwitchEnabled(true);
      fixture.runtime.onResolve = (platform, _) async {
        if (platform.value == 'tx') throw sourceFailure();
      };
      final original = matchingTrack('tx');
      await player.playCatalogQueue([
        original,
        matchingTrack('wy', id: 'next'),
      ]);
      await flush();
      expect(
        container.read(app.playerProvider).catalogTrack!.key,
        original.key,
      );
      expect(
        container.read(app.playerProvider).resourceTrack!.key.sourceCode.value,
        'kw',
      );
      expect(fixture.runtime.calls, ['tx', 'kw']);
    },
  );

  test('first media load rejection tries another platform', () async {
    engine.onLoad = (uri) async {
      if (uri.path == '/kw.mp3') throw PlayerException(404, 'Missing', 0);
    };
    await player.playCatalogTrack(matchingTrack('qs'));
    await flush();
    expect(
      container.read(app.playerProvider).resourceTrack!.key.sourceCode.value,
      'kg',
    );
    expect(container.read(app.playerProvider).isPlaying, isTrue);
    expect(engine.loads.map((u) => u.path), ['/kw.mp3', '/kg.mp3']);
  });
  test(
    'media load rejection tries a lower quality on the same platform',
    () async {
      fixture.runtime
        ..setQualities({'320k', '128k'})
        ..qualityInUrl = true;
      engine.onLoad = (uri) async {
        if (uri.path == '/kw-320k.mp3') {
          throw PlayerException(404, 'Missing', 0);
        }
      };
      await player.playCatalogTrack(matchingTrack('kw'));
      await flush();
      expect(engine.loads.map((uri) => uri.path), [
        '/kw-320k.mp3',
        '/kw-128k.mp3',
      ]);
      expect(container.read(app.playerProvider).isPlaying, isTrue);
    },
  );

  test('midstream failure switches resources and restores position', () async {
    await player.playCatalogTrack(matchingTrack('qs'));
    await flush();
    engine.positions.add(const Duration(seconds: 37));
    await flush();
    engine.errors.add(PlayerException(410, 'Expired', 0));
    await flush();
    final state = container.read(app.playerProvider);
    expect(state.isPlaying, isTrue);
    expect(state.catalogTrack!.key.sourceCode.value, 'qs');
    expect(state.resourceTrack!.key.sourceCode.value, 'kg');
    expect(engine.seeks, contains(const Duration(seconds: 37)));
    expect(fixture.runtime.calls, ['kw', 'kg']);
  });

  test('midstream failure retries a lower quality before switching', () async {
    fixture.runtime
      ..setQualities({'320k', '128k'})
      ..qualityInUrl = true;
    await player.playCatalogTrack(matchingTrack('kw'));
    await flush();
    engine.positions.add(const Duration(seconds: 37));
    await flush();
    engine.errors.add(PlayerException(410, 'Expired', 0));
    await flush();
    expect(engine.loads.map((uri) => uri.path), [
      '/kw-320k.mp3',
      '/kw-128k.mp3',
    ]);
    expect(engine.seeks, contains(const Duration(seconds: 37)));
    expect(container.read(app.playerProvider).isPlaying, isTrue);
  });

  test('single loop skips failed song and stops at queue end', () async {
    await container
        .read(settingsProvider.notifier)
        .setSkipOnPlaybackFailure(true);
    player.cycleMode();
    player.cycleMode();
    player.cycleMode();
    expect(
      container.read(app.playerProvider).mode,
      app.PlaybackMode.singleLoop,
    );
    fixture.runtime.onResolve = (_, _) async => throw sourceFailure();
    await player.playCatalogQueue([
      matchingTrack('tx', id: '1'),
      matchingTrack('tx', id: '2'),
    ]);
    expect(fixture.runtime.calls, ['tx', 'tx']);
    expect(container.read(app.playerProvider).isPlaying, isFalse);
    expect(container.read(app.playerProvider).isLoading, isFalse);
  });

  test('list loop only tries each queued song once', () async {
    await container
        .read(settingsProvider.notifier)
        .setSkipOnPlaybackFailure(true);
    player.cycleMode();
    final tracks = [
      matchingTrack('tx', id: '1'),
      matchingTrack('tx', id: '2'),
      matchingTrack('tx', id: '3'),
    ];
    fixture.runtime.onResolve = (_, _) async => throw sourceFailure();
    await player.playCatalogQueue(tracks, startTrack: tracks[1]);
    expect(fixture.runtime.calls.length, 3);
    expect(container.read(app.playerProvider).catalogTrack!.key, tracks[0].key);
    expect(container.read(app.playerProvider).playbackError, '当前队列没有可继续播放的歌曲');
  });

  test(
    'list loop does not reset failures merely because media becomes ready',
    () async {
      await container
          .read(settingsProvider.notifier)
          .setSkipOnPlaybackFailure(true);
      player.cycleMode();
      await player.playCatalogQueue([
        matchingTrack('tx', id: '1'),
        matchingTrack('tx', id: '2'),
      ]);
      await flush();
      engine.errors.add(PlayerException(410, 'Broken first', 0));
      await flush();
      engine.errors.add(PlayerException(410, 'Broken second', 0));
      await flush();
      expect(engine.loads, hasLength(2));
      expect(container.read(app.playerProvider).isPlaying, isFalse);
      expect(
        container.read(app.playerProvider).playbackError,
        '当前队列没有可继续播放的歌曲',
      );
    },
  );

  test('real progress resets the failed round for list repeat', () async {
    await container
        .read(settingsProvider.notifier)
        .setSkipOnPlaybackFailure(true);
    player.cycleMode();
    final tracks = [matchingTrack('tx', id: '1'), matchingTrack('tx', id: '2')];
    await player.playCatalogQueue(tracks);
    await flush();
    engine.errors.add(PlayerException(410, 'First failed', 0));
    await flush();
    engine.positions.add(const Duration(seconds: 2));
    await flush();
    engine.errors.add(PlayerException(410, 'Second failed after progress', 0));
    await flush();
    expect(engine.loads, hasLength(3));
    expect(
      container.read(app.playerProvider).catalogTrack!.key,
      tracks.first.key,
    );
    expect(container.read(app.playerProvider).isPlaying, isTrue);
  });

  test('seeking alone cannot reset a failed round', () async {
    await container
        .read(settingsProvider.notifier)
        .setSkipOnPlaybackFailure(true);
    player.cycleMode();
    await player.playCatalogQueue([
      matchingTrack('tx', id: '1'),
      matchingTrack('tx', id: '2'),
    ]);
    await flush();
    engine.errors.add(PlayerException(410, 'First failed', 0));
    await flush();
    player.seekSeconds(60);
    await flush();
    engine.errors.add(
      PlayerException(410, 'Second failed without progress', 0),
    );
    await flush();
    expect(engine.loads, hasLength(2));
    expect(container.read(app.playerProvider).isPlaying, isFalse);
  });

  test('shuffle failure skipping still follows queue order', () async {
    await container
        .read(settingsProvider.notifier)
        .setSkipOnPlaybackFailure(true);
    player.cycleMode();
    player.cycleMode();
    final tracks = [
      matchingTrack('tx', id: '1'),
      matchingTrack('tx', id: '2'),
      matchingTrack('tx', id: '3'),
    ];
    await player.playCatalogQueue(tracks, startTrack: tracks[1]);
    await flush();
    engine.errors.add(PlayerException(410, 'Failed', 0));
    await flush();
    expect(container.read(app.playerProvider).catalogTrack!.key, tracks[2].key);
    engine.errors.add(PlayerException(410, 'Failed tail', 0));
    await flush();
    expect(engine.loads, hasLength(2));
    expect(container.read(app.playerProvider).isPlaying, isFalse);
  });

  test('a cached original can recover after a media failure', () async {
    await container
        .read(settingsProvider.notifier)
        .setAutoSourceSwitchEnabled(true);
    final track = matchingTrack('tx');
    await cacheTrack(track);
    await player.playCatalogTrack(track);
    await flush();
    expect(fixture.runtime.calls, isEmpty);
    expect(engine.loads.single.scheme, 'file');
    fixture.runtime.onResolve = (platform, _) async {
      if (platform.value == 'tx') throw sourceFailure();
    };
    engine.errors.add(PlayerException(410, 'Cached audio rejected', 0));
    await flush();
    expect(fixture.runtime.calls, ['tx', 'kw']);
    expect(container.read(app.playerProvider).isPlaying, isTrue);
    expect(
      container.read(app.playerProvider).resourceTrack!.key.sourceCode.value,
      'kw',
    );
  });

  test('initial cached media rejection still attempts online audio', () async {
    final track = matchingTrack('tx');
    await cacheTrack(track);
    engine.onLoad = (uri) async {
      if (uri.isScheme('file')) throw PlayerException(400, 'Decode failed', 0);
    };
    await player.playCatalogTrack(track);
    await flush();
    expect(fixture.runtime.calls, ['tx']);
    expect(engine.loads.map((uri) => uri.scheme), ['file', 'https']);
    expect(container.read(app.playerProvider).isPlaying, isTrue);
  });

  test(
    'a cached alternate never bypasses the original platform for normal songs',
    () async {
      final track = matchingTrack('tx');
      final alternate = matchingTrack('kw');
      await cacheTrack(alternate);
      fixture.matches.remember(track, alternate);
      await container
          .read(settingsProvider.notifier)
          .setAutoSourceSwitchEnabled(true);
      await player.playCatalogTrack(track);
      await flush();
      expect(fixture.runtime.calls, ['tx']);
      expect(engine.loads.single.path, '/tx.mp3');
      expect(container.read(app.playerProvider).resourceTrack!.key, track.key);
    },
  );

  test(
    'no active source still allows advancing to verified cached audio',
    () async {
      final cached = matchingTrack('tx');
      await cacheTrack(cached);
      fixture.runtime.active = const ActiveSourceState.idle();
      await container
          .read(settingsProvider.notifier)
          .setSkipOnPlaybackFailure(true);
      await player.playCatalogQueue([matchingTrack('qs'), cached]);
      await flush();
      expect(container.read(app.playerProvider).catalogTrack!.key, cached.key);
      expect(container.read(app.playerProvider).isPlaying, isTrue);
      expect(fixture.catalog.searches, isEmpty);
      expect(engine.loads.single.scheme, 'file');
    },
  );

  test(
    'pause cancels matching without source fallback or queue advancement',
    () async {
      await container
          .read(settingsProvider.notifier)
          .setSkipOnPlaybackFailure(true);
      final started = Completer<void>();
      final pending = Completer<void>();
      fixture.runtime.onResolve = (_, _) async {
        started.complete();
        await pending.future;
      };
      final original = matchingTrack('qs');
      final operation = player.playCatalogQueue([
        original,
        matchingTrack('kw'),
      ]);
      await started.future;
      player.pause();
      await operation;
      pending.complete();
      await flush();
      expect(
        container.read(app.playerProvider).catalogTrack!.key,
        original.key,
      );
      expect(container.read(app.playerProvider).isPlaying, isFalse);
      expect(container.read(app.playerProvider).isLoading, isFalse);
      expect(fixture.catalog.searches, ['kw']);
      expect(engine.loads, isEmpty);
    },
  );

  for (final action in ['pause', 'stop']) {
    test('notification $action cancels pending resolution', () async {
      await container
          .read(settingsProvider.notifier)
          .setSkipOnPlaybackFailure(true);
      final started = Completer<void>();
      final pending = Completer<void>();
      fixture.runtime.onResolve = (_, _) async {
        started.complete();
        await pending.future;
      };
      final original = matchingTrack('qs');
      final operation = player.playCatalogQueue([
        original,
        matchingTrack('kw'),
      ]);
      await started.future;
      if (action == 'pause') {
        await handler.pause();
      } else {
        await handler.stop();
      }
      await operation;
      pending.complete();
      await flush();
      final state = container.read(app.playerProvider);
      expect(state.catalogTrack!.key, original.key);
      expect(state.isPlaying, isFalse);
      expect(state.isLoading, isFalse);
      expect(fixture.runtime.calls, ['kw']);
      expect(engine.loads, isEmpty);
    });
  }

  test(
    'late resolution cannot stop or replace a manually selected song',
    () async {
      final started = Completer<void>();
      final pending = Completer<void>();
      fixture.runtime.onResolve = (source, _) async {
        if (source.value != 'kw') return;
        started.complete();
        await pending.future;
      };
      final old = player.playCatalogTrack(matchingTrack('qs'));
      await started.future;
      final selected = matchingTrack('tx', id: 'selected');
      await player.playCatalogTrack(selected);
      await old;
      pending.complete();
      await flush();
      expect(
        container.read(app.playerProvider).catalogTrack!.key,
        selected.key,
      );
      expect(container.read(app.playerProvider).isPlaying, isTrue);
      expect(engine.loads.map((uri) => uri.path), ['/tx.mp3']);
    },
  );

  test(
    'duplicate errors recover only once and restore within resource duration',
    () async {
      await player.playCatalogTrack(matchingTrack('qs'));
      await flush();
      engine.positions.add(const Duration(seconds: 190));
      await flush();
      engine.duration = const Duration(seconds: 185);
      engine.errors.add(PlayerException(410, 'Expired', 0));
      engine.errors.add(PlayerException(410, 'Duplicate', 0));
      await flush();
      expect(fixture.runtime.calls, ['kw', 'kg']);
      expect(engine.seeks, [const Duration(seconds: 185)]);
      expect(container.read(app.playerProvider).isPlaying, isTrue);
    },
  );

  test(
    'without an active source failure skipping still reaches a local file',
    () async {
      final root = await Directory.systemTemp.createTemp('nora-local-fallback');
      addTearDown(() => root.delete(recursive: true));
      final file = File('${root.path}/audio.mp3');
      await file.writeAsBytes([73, 68, 51]);
      service.dispose();
      service = AudioPlaybackService(
        handler,
        fixture.catalog,
        coordinator: fixture.coordinator,
        resolveLocal: (_) async => file.uri,
      );
      container.updateOverrides([
        libraryPersistenceProvider.overrideWithValue(fixture.persistence),
        audioPlaybackServiceProvider.overrideWithValue(service),
        app.playerLyricsLoaderProvider.overrideWith(
          (ref) =>
              (_, _) async => null,
        ),
      ]);
      fixture.runtime.active = const ActiveSourceState.idle();
      await container
          .read(settingsProvider.notifier)
          .setSkipOnPlaybackFailure(true);
      final local = matchingTrack('local');
      await player.playCatalogQueue([matchingTrack('qs'), local]);
      await flush();
      expect(container.read(app.playerProvider).catalogTrack!.key, local.key);
      expect(container.read(app.playerProvider).isPlaying, isTrue);
      expect(fixture.catalog.searches, isEmpty);
      expect(engine.loads.single.isScheme('file'), isTrue);
    },
  );

  test('empty queue and a failed one-song list loop do not spin', () async {
    await player.playCatalogQueue([]);
    expect(engine.loads, isEmpty);
    await container
        .read(settingsProvider.notifier)
        .setSkipOnPlaybackFailure(true);
    player.cycleMode();
    fixture.runtime.onResolve = (_, _) async => throw sourceFailure();
    await player.playCatalogQueue([matchingTrack('tx')]);
    await flush();
    expect(fixture.runtime.calls, ['tx']);
    expect(container.read(app.playerProvider).isLoading, isFalse);
  });

  test(
    'legacy matched Qishui identity is preserved while matching on demand',
    () async {
      final original = matchingTrack('tx').withImportSource(SourceCode('qs'));
      await player.playCatalogTrack(original);
      await flush();
      final state = container.read(app.playerProvider);
      expect(state.catalogTrack!.key, original.key);
      expect(state.resourceTrack!.key.sourceCode.value, 'kw');
      expect(fixture.runtime.calls, ['kw']);
    },
  );

  test('room playback neither matches nor skips on failure', () async {
    await container
        .read(settingsProvider.notifier)
        .setAutoSourceSwitchEnabled(true);
    await container
        .read(settingsProvider.notifier)
        .setSkipOnPlaybackFailure(true);
    fixture.runtime.onResolve = (_, _) async => throw sourceFailure();
    player.attachRoom('room');
    await player.playRoomTrack('room', matchingTrack('tx'));
    expect(fixture.catalog.searches, isEmpty);
    expect(fixture.runtime.calls, ['tx']);
    expect(container.read(app.playerProvider).isPlaying, isFalse);
  });

  test('failure during a user pause never restarts playback', () async {
    await player.playCatalogTrack(matchingTrack('qs'));
    await flush();
    player.pause();
    engine.errors.add(PlayerException(410, 'Expired', 0));
    await flush();
    expect(fixture.runtime.calls, ['kw']);
    expect(container.read(app.playerProvider).isPlaying, isFalse);
    expect(
      service.currentPlaybackState.processingState,
      audio.AudioProcessingState.error,
    );
  });
}
