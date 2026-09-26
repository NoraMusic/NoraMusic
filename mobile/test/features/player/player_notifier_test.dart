import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/core/logging/app_error_reporting.dart';
import 'package:noramusic/core/logging/app_logger_provider.dart';
import 'package:noramusic/designsystem/nora_theme.dart';
import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/features/library/presentation/library_page.dart';
import 'package:noramusic/features/player/application/audio_playback_service.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';

import '../../support/catalog_test_doubles.dart';

class _Playback implements PlaybackService {
  final events = StreamController<PlaybackState>.broadcast();
  final tracks = <Track>[];
  late Future<void> Function(Track) respond;
  int resumes = 0;
  bool failStop = false;

  @override
  PlaybackState currentPlaybackState = PlaybackState();
  @override
  Stream<PlaybackState> get playbackStates => events.stream;

  void emit(PlaybackState snapshot) {
    currentPlaybackState = snapshot;
    events.add(snapshot);
  }

  @override
  Future<void> play(Track track, {AudioQuality? preferred}) async {
    tracks.add(track);
    await respond(track);
  }

  @override
  Future<void> stop() async {
    emit(PlaybackState());
    if (failStop) throw StateError('stop failed');
  }

  @override
  Future<void> resume() async => resumes++;

  @override
  Future<void> pause() async {}
  @override
  Future<void> seek(Duration position) async {}
  @override
  Future<void> setSpeed(double speed) async {}
}

const _noSource = SourceException(
  AppError(
    code: ErrorCodes.noActiveSource,
    message: 'Do not log private script details',
    kind: AppErrorKind.unsupported,
    retryable: false,
  ),
);

Future<void> _flush() async {
  for (var i = 0; i < 3; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  late _Playback playback;
  late ProviderContainer container;
  late PlayerNotifier notifier;
  late AppLogger logger;
  late List<String> logs;
  final track = fakeTrack(remoteSongId: '123');

  setUp(() {
    logs = [];
    logger = AppLogger(write: logs.add);
    playback = _Playback();
    playback.respond = (_) async => playback.emit(
      PlaybackState(processingState: AudioProcessingState.ready, playing: true),
    );
    container = ProviderContainer(
      overrides: [
        audioPlaybackServiceProvider.overrideWithValue(playback),
        appLoggerProvider.overrideWithValue(logger),
      ],
    );
    container.listen(playerProvider, (_, _) {});
    notifier = container.read(playerProvider.notifier);
    addTearDown(() async {
      container.dispose();
      await playback.events.close();
    });
  });

  test('failure survives late idle, position and old playing events', () async {
    playback.respond = (_) async => throw _noSource;
    await notifier.playCatalogTrack(track);
    final failure = container.read(playerProvider).playbackError;
    expect(failure, contains('音源未激活'));

    playback.emit(PlaybackState());
    playback.emit(
      PlaybackState(
        processingState: AudioProcessingState.ready,
        playing: true,
        updatePosition: const Duration(seconds: 9),
      ),
    );
    await _flush();

    final state = container.read(playerProvider);
    expect(state.playbackError, failure);
    expect(state.isPlaying, isFalse);
    expect(state.isLoading, isFalse);
    expect(state.progress, 0);
    expect(logs.single, contains('playback.noActiveSource'));
    expect(logger.debugEntries.value.single, contains('SourceException'));
    expect(logs.join(), isNot(contains('private script details')));
  });

  testWidgets('catalog favorite appears in library and opens real playback', (
    tester,
  ) async {
    await notifier.playCatalogTrack(track);
    notifier.toggleFav(track.key.toString());
    await notifier.playCatalogTrack(fakeTrack(remoteSongId: '456'));
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(theme: NoraTheme.light, home: const FavoritesPage()),
      ),
    );
    expect(find.text('共收藏 1 首'), findsOneWidget);
    expect(find.byKey(ValueKey('favorite-${track.key}')), findsOneWidget);
    expect(find.text(track.title), findsOneWidget);

    await tester.tap(find.text(track.title));
    await tester.pump();
    expect(playback.tracks, hasLength(3));
    expect(playback.tracks.last.key, track.key);

    notifier.toggleFav(track.key.toString());
    await tester.pump();
    expect(find.text('共收藏 0 首'), findsOneWidget);
    expect(find.byKey(ValueKey('favorite-${track.key}')), findsNothing);
  });

  test('idle events do not hide loading or allow duplicate requests', () async {
    final pending = Completer<void>();
    playback.respond = (_) => pending.future;
    final operation = notifier.playCatalogTrack(track);
    playback.emit(PlaybackState());
    await _flush();
    expect(container.read(playerProvider).isLoading, isTrue);

    notifier.togglePlay();
    await notifier.playCatalogTrack(track);
    expect(playback.tracks, hasLength(1));
    expect(playback.resumes, 0);
    playback.emit(
      PlaybackState(processingState: AudioProcessingState.ready, playing: true),
    );
    pending.complete();
    await operation;
    expect(container.read(playerProvider).isLoading, isFalse);
    expect(container.read(playerProvider).isPlaying, isTrue);
  });

  test(
    'retry resolves again after source activation instead of resuming',
    () async {
      playback.respond = (_) async => throw _noSource;
      await notifier.playCatalogTrack(track);
      playback.emit(PlaybackState());
      await _flush();
      playback.respond = (_) async => playback.emit(
        PlaybackState(
          processingState: AudioProcessingState.ready,
          playing: true,
        ),
      );

      notifier.togglePlay();
      await _flush();
      expect(playback.tracks, hasLength(2));
      expect(playback.resumes, 0);
      expect(container.read(playerProvider).playbackError, isNull);
      expect(container.read(playerProvider).isPlaying, isTrue);
    },
  );

  test('resume after idle reloads the selected track', () async {
    await notifier.playCatalogTrack(track);
    playback.emit(PlaybackState());
    await _flush();
    notifier.resume();
    await _flush();
    expect(playback.tracks, hasLength(2));
    expect(playback.resumes, 0);
    expect(container.read(playerProvider).isPlaying, isTrue);
  });

  test('late old failure cannot replace or stop a newer selection', () async {
    final first = Completer<void>();
    final second = Completer<void>();
    playback.respond = (value) =>
        value.key == track.key ? first.future : second.future;
    final oldOperation = notifier.playCatalogTrack(track);
    final nextTrack = fakeTrack(remoteSongId: '456');
    final newOperation = notifier.playCatalogTrack(nextTrack);
    first.completeError(_noSource);
    await oldOperation;
    expect(container.read(playerProvider).catalogTrack, nextTrack);
    expect(container.read(playerProvider).isLoading, isTrue);
    expect(container.read(playerProvider).playbackError, isNull);
    expect(logs, isEmpty);

    playback.emit(
      PlaybackState(processingState: AudioProcessingState.ready, playing: true),
    );
    second.complete();
    await newOperation;
    expect(container.read(playerProvider).isPlaying, isTrue);
  });

  test('stop failure does not swallow the original playback error', () async {
    playback.failStop = true;
    playback.respond = (_) async => throw _noSource;
    await notifier.playCatalogTrack(track);
    expect(container.read(playerProvider).playbackError, contains('音源未激活'));
    expect(logs, hasLength(2));
    expect(logs.last, contains('playback.stop'));
  });

  test(
    'audio engine errors are sticky and recorded in the debug logger',
    () async {
      await notifier.playCatalogTrack(track);
      playback.emit(
        PlaybackState(
          processingState: AudioProcessingState.error,
          errorMessage: 'Audio load failed',
        ),
      );
      await _flush();
      playback.emit(PlaybackState());
      await _flush();
      expect(container.read(playerProvider).playbackError, 'Audio load failed');
      expect(logs.single, contains('playback.audio'));
      expect(container.read(playerProvider).isPlaying, isFalse);
    },
  );
}
