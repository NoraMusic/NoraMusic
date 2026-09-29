import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/core/logging/app_error_reporting.dart';
import 'package:noramusic/core/logging/app_logger_provider.dart';
import 'package:noramusic/designsystem/nora_theme.dart';
import 'package:noramusic/designsystem/cover_image.dart';
import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/models/comments.dart';
import 'package:noramusic/domain/models/lyrics.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/features/library/presentation/library_page.dart';
import 'package:noramusic/features/library/application/listening_history.dart';
import 'package:noramusic/features/catalog/application/catalog_feed.dart';
import 'package:noramusic/features/player/application/audio_playback_service.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';
import 'package:noramusic/features/player/presentation/player_page.dart';
import 'package:noramusic/features/player/presentation/player_lyrics_page.dart';
import 'package:noramusic/features/player/presentation/player_sheets.dart';

import '../../mobile/test/support/catalog_test_doubles.dart';

class _Playback implements PlaybackService {
  final events = StreamController<PlaybackState>.broadcast();
  final media = StreamController<MediaItem?>.broadcast();
  final tracks = <Track>[];
  final seeks = <Duration>[];
  late Future<void> Function(Track) respond;
  int resumes = 0;
  bool failStop = false;

  @override
  PlaybackState currentPlaybackState = PlaybackState();
  @override
  Stream<PlaybackState> get playbackStates => events.stream;
  @override
  MediaItem? currentMediaItem;
  @override
  Stream<MediaItem?> get mediaItems => media.stream;

  void emitMedia(Track track, Duration? duration) {
    currentMediaItem = MediaItem(
      id: track.key.toString(),
      title: track.title,
      duration: duration,
    );
    media.add(currentMediaItem);
  }

  void emit(PlaybackState snapshot) {
    currentPlaybackState = snapshot;
    events.add(snapshot);
  }

  @override
  Future<void> play(Track track, {AudioQuality? preferred}) async {
    tracks.add(track);
    emitMedia(track, track.duration);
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
  Future<void> seek(Duration position) async => seeks.add(position);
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

Track _timedTrack(String id, Duration? duration) {
  final track = fakeTrack(remoteSongId: id);
  return Track(
    key: track.key,
    title: track.title,
    artists: track.artists,
    sourceLabel: track.sourceLabel,
    duration: duration,
    createdAt: track.createdAt,
    updatedAt: track.updatedAt,
  );
}

void main() {
  late _Playback playback;
  late ProviderContainer container;
  late PlayerNotifier notifier;
  late AppLogger logger;
  late List<String> logs;
  late PlayerLyricsLoader lyricsLoader;
  late PlayerCommentsLoader commentsLoader;
  var listeningElapsed = Duration.zero;
  final track = fakeTrack(remoteSongId: '123');

  setUp(() {
    listeningElapsed = Duration.zero;
    lyricsLoader = (_, _) async => null;
    commentsLoader = (_, _, _) async => null;
    logs = [];
    logger = AppLogger(write: logs.add);
    playback = _Playback();
    playback.respond = (_) async => playback.emit(
      PlaybackState(processingState: AudioProcessingState.ready, playing: true),
    );
    container = ProviderContainer(
      overrides: [
        catalogTrackCoverProvider.overrideWith((ref, track) async => null),
        listeningElapsedProvider.overrideWithValue(() => listeningElapsed),
        audioPlaybackServiceProvider.overrideWithValue(playback),
        appLoggerProvider.overrideWithValue(logger),
        playerLyricsLoaderProvider.overrideWith(
          (ref) =>
              (track, scope) => lyricsLoader(track, scope),
        ),
        playerCommentsLoaderProvider.overrideWith(
          (ref) =>
              (track, scope, sort) => commentsLoader(track, scope, sort),
        ),
      ],
    );
    container.listen(playerProvider, (_, _) {});
    notifier = container.read(playerProvider.notifier);
    addTearDown(() async {
      container.dispose();
      await playback.events.close();
      await playback.media.close();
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
    expect(container.read(playerProvider).recentTracks, isEmpty);
    expect(container.read(listeningHistoryProvider), isEmpty);
  });

  for (final seconds in [90, 300]) {
    test(
      'loaded $seconds second resource owns display and seek, not catalog',
      () async {
        final catalog = _timedTrack('duration', const Duration(minutes: 4));
        playback.respond = (track) async {
          playback.emitMedia(track, Duration(seconds: seconds));
          playback.emit(
            PlaybackState(processingState: AudioProcessingState.ready),
          );
        };
        await notifier.playCatalogTrack(catalog);
        final state = container.read(playerProvider);
        expect(state.duration, Duration(seconds: seconds));
        expect(state.catalogTrack!.duration, const Duration(minutes: 4));
        expect(
          state.catalogTracks[catalog.key.toString()]!.duration,
          const Duration(minutes: 4),
        );
        notifier.seekTo(0.5);
        notifier.seekSeconds(999);
        notifier.seekSeconds(-10);
        notifier.seekTo(2);
        notifier.seekTo(double.nan);
        expect(playback.seeks, [
          Duration(seconds: seconds ~/ 2),
          Duration(seconds: seconds),
          Duration.zero,
          Duration(seconds: seconds),
        ]);
      },
    );
  }

  test(
    'missing duration stays unknown, then updates after playback starts',
    () async {
      await notifier.playCatalogTrack(track);
      expect(container.read(playerProvider).duration, isNull);
      expect(
        container.read(playerProvider).currentTrack!.duration,
        Duration.zero,
      );
      notifier.seekTo(0.5);
      expect(playback.seeks, isEmpty);

      playback.emitMedia(track, const Duration(milliseconds: 185500));
      await _flush();
      expect(
        container.read(playerProvider).duration,
        const Duration(milliseconds: 185500),
      );
      notifier.seekTo(0.5);
      expect(playback.seeks.single, const Duration(milliseconds: 92750));

      for (final invalid in [
        null,
        Duration.zero,
        const Duration(seconds: -1),
      ]) {
        playback.emitMedia(track, invalid);
      }
      await _flush();
      expect(
        container.read(playerProvider).duration,
        const Duration(milliseconds: 185500),
      );
    },
  );

  test(
    'switch clears actual duration and ignores old media during and after load',
    () async {
      await notifier.playCatalogTrack(track);
      playback.emitMedia(track, const Duration(minutes: 5));
      await _flush();
      final next = _timedTrack('next', const Duration(minutes: 2));
      final pending = Completer<void>();
      playback.respond = (_) => pending.future;
      final play = notifier.playCatalogTrack(next);
      expect(
        container.read(playerProvider).duration,
        const Duration(minutes: 2),
      );
      expect(container.read(playerProvider).playbackDuration, isNull);
      playback.emitMedia(track, const Duration(minutes: 6));
      await _flush();
      notifier.seekTo(0.5);
      expect(playback.seeks, isEmpty);
      pending.complete();
      await play;
      playback.emitMedia(next, const Duration(seconds: 125));
      await _flush();
      playback.emitMedia(track, const Duration(minutes: 6));
      await _flush();
      expect(
        container.read(playerProvider).duration,
        const Duration(seconds: 125),
      );
    },
  );

  test('failed playback rejects late duration for the same track', () async {
    playback.respond = (_) async => throw _noSource;
    await notifier.playCatalogTrack(track);
    playback.emitMedia(track, const Duration(minutes: 5));
    await _flush();
    expect(container.read(playerProvider).playbackDuration, isNull);
    expect(container.read(playerProvider).playbackError, isNotNull);
  });

  testWidgets(
    'player displays loaded duration and seeks on the same timeline',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(400, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final catalog = _timedTrack('duration-ui', const Duration(minutes: 4));
      await notifier.playCatalogTrack(catalog);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(theme: NoraTheme.dark, home: const PlayerPage()),
        ),
      );
      expect(find.text('4:00'), findsOneWidget);
      playback.emitMedia(catalog, const Duration(seconds: 90));
      await tester.pump();
      expect(find.text('1:30'), findsOneWidget);
      expect(find.text('4:00'), findsNothing);
      expect(find.byKey(const ValueKey('progress-thumb')), findsOneWidget);
      final progress = find.byKey(ValueKey(catalog.key.toString()));
      final gesture = find.descendant(
        of: progress,
        matching: find.byType(GestureDetector),
      );
      await tester.tapAt(tester.getCenter(gesture));
      await tester.pump();
      expect(playback.seeks.single, const Duration(seconds: 45));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'unknown player duration displays a placeholder instead of three minutes',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(400, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await notifier.playCatalogTrack(track);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(theme: NoraTheme.dark, home: const PlayerPage()),
        ),
      );
      expect(find.text('--:--'), findsOneWidget);
      expect(find.text('3:00'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('playback mode button shows the selected mode', (tester) async {
    await tester.binding.setSurfaceSize(const Size(400, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(theme: NoraTheme.dark, home: const PlayerPage()),
      ),
    );

    await tester.tap(find.byIcon(Icons.repeat_one).first);
    await tester.pump();

    expect(find.text('列表循环'), findsOneWidget);
    expect(container.read(playerProvider).mode, PlaybackMode.listLoop);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('audio-ready time counts but seek, buffering and pause do not', (
    tester,
  ) async {
    await notifier.playCatalogTrack(track);
    await tester.pump(const Duration(seconds: 5));
    listeningElapsed = const Duration(seconds: 5);
    playback.emit(
      PlaybackState(
        processingState: AudioProcessingState.buffering,
        playing: true,
        updatePosition: const Duration(minutes: 4),
      ),
    );
    await tester.pump();
    final before = container.read(listeningHistoryProvider);
    final milliseconds = before.fold<int>(
      0,
      (sum, entry) => sum + entry.milliseconds,
    );
    await tester.pump(const Duration(minutes: 5));
    expect(
      container
          .read(listeningHistoryProvider)
          .fold<int>(0, (sum, entry) => sum + entry.milliseconds),
      milliseconds,
    );
    expect(milliseconds, 5000);
    expect(container.read(playerProvider).recentTracks.single.key, track.key);
    playback.emit(
      PlaybackState(
        processingState: AudioProcessingState.ready,
        playing: false,
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(minutes: 5));
    expect(
      container
          .read(listeningHistoryProvider)
          .fold<int>(0, (sum, entry) => sum + entry.milliseconds),
      milliseconds,
    );
  });

  test(
    'catalog enqueue and play-next share the displayed ordered queue',
    () async {
      final second = fakeTrack(remoteSongId: '2');
      final third = fakeTrack(remoteSongId: '3');
      await notifier.playCatalogTrack(track);
      notifier.enqueueCatalogTrack(second);
      notifier.enqueueCatalogTrack(third);
      notifier.enqueueCatalogTrack(second);
      notifier.playCatalogNext(third);
      expect(container.read(playerProvider).queue.map((item) => item.id), [
        '${track.key}',
        '${third.key}',
        '${second.key}',
      ]);
      notifier.next();
      await _flush();
      expect(playback.tracks.last.key, third.key);
      expect(container.read(playerProvider).queue, hasLength(3));
      notifier.prev();
      await _flush();
      expect(playback.tracks.last.key, track.key);
    },
  );

  test(
    'play-all replaces the whole queue and starts from the first track',
    () async {
      final second = fakeTrack(remoteSongId: '2');
      final third = fakeTrack(remoteSongId: '3');
      await notifier.playCatalogTrack(track);
      notifier.enqueueCatalogTrack(second);
      expect(container.read(playerProvider).queue, hasLength(2));

      await notifier.playCatalogQueue([third, second]);
      final state = container.read(playerProvider);
      expect(state.queue.map((item) => item.id), [
        '${third.key}',
        '${second.key}',
      ]);
      expect(state.catalogTrack!.key, third.key);
      expect(state.catalogTracks.keys, ['${third.key}', '${second.key}']);
      expect(playback.tracks.last.key, third.key);
      expect(state.isPlaying, isTrue);
    },
  );

  test('completion advances once and preserves all later tracks', () async {
    final second = fakeTrack(remoteSongId: '2');
    final third = fakeTrack(remoteSongId: '3');
    await notifier.playCatalogTrack(track);
    notifier.enqueueCatalogTrack(second);
    notifier.enqueueCatalogTrack(third);
    final pending = Completer<void>();
    playback.respond = (_) => pending.future;
    playback.emit(
      PlaybackState(processingState: AudioProcessingState.completed),
    );
    playback.emit(
      PlaybackState(processingState: AudioProcessingState.completed),
    );
    await _flush();
    expect(playback.tracks.map((item) => item.key), [track.key, second.key]);
    expect(container.read(playerProvider).queue, hasLength(3));
    playback.emit(
      PlaybackState(processingState: AudioProcessingState.ready, playing: true),
    );
    pending.complete();
    await _flush();
    playback.respond = (_) async => playback.emit(
      PlaybackState(processingState: AudioProcessingState.ready, playing: true),
    );
    playback.emit(
      PlaybackState(processingState: AudioProcessingState.completed),
    );
    await _flush();
    expect(playback.tracks.last.key, third.key);
  });

  test(
    'retry, remove, and clear do not silently lose pending catalog tracks',
    () async {
      final second = fakeTrack(remoteSongId: '2');
      final third = fakeTrack(remoteSongId: '3');
      playback.respond = (_) async => throw _noSource;
      await notifier.playCatalogTrack(track);
      notifier.enqueueCatalogTrack(second);
      notifier.enqueueCatalogTrack(third);
      notifier.resume();
      await _flush();
      expect(container.read(playerProvider).queue, hasLength(3));
      notifier.removeFromQueue('${third.key}');
      expect(
        container
            .read(playerProvider)
            .catalogTracks
            .containsKey('${third.key}'),
        isFalse,
      );
      notifier.clearQueueKeepingCurrent();
      expect(container.read(playerProvider).queue.single.id, '${track.key}');
      notifier.removeFromQueue('${track.key}');
      await _flush();
      expect(container.read(playerProvider).currentTrack, isNull);
      expect(container.read(playerProvider).catalogTrack, isNull);
      expect(container.read(playerProvider).queue, isEmpty);
    },
  );

  testWidgets(
    'actual queue panel renders catalog additions and plays selection',
    (tester) async {
      final second = fakeTrack(remoteSongId: '2', title: 'Queue second');
      final third = fakeTrack(remoteSongId: '3', title: 'Queue next');
      await notifier.playCatalogTrack(track);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: NoraTheme.dark,
            home: const Scaffold(body: QueuePanel()),
          ),
        ),
      );
      notifier.enqueueCatalogTrack(second);
      notifier.playCatalogNext(third);
      await tester.pump();
      expect(find.text('Queue second'), findsOneWidget);
      expect(find.text('Queue next'), findsOneWidget);
      expect(find.text('(3)'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('Queue next')).dy,
        lessThan(tester.getTopLeft(find.text('Queue second')).dy),
      );
      await tester.tap(find.text('Queue second'));
      await tester.pump();
      expect(playback.tracks.last.key, second.key);
      expect(container.read(playerProvider).queue, hasLength(3));
      await tester.pumpWidget(const SizedBox());
    },
  );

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

  LyricsDocument lyricsFor(Track value) => LyricsDocument(
    trackKey: value.key,
    lines: [
      LyricLine(
        start: Duration.zero,
        text: 'Real line ${value.key.remoteSongId}',
      ),
      LyricLine(start: const Duration(seconds: 2), text: 'Second real line'),
    ],
    fetchedAt: testNow,
  );

  CommentsDocument commentsFor(Track value, CommentSort sort) =>
      CommentsDocument(
        trackKey: value.key,
        items: [
          CommentItem(
            id: '${sort.name}-comment',
            userName: 'Synthetic user',
            text: '${sort.name} real comment',
            time: '',
          ),
        ],
        total: 52,
        sort: sort,
        fetchedAt: testNow,
      );

  test(
    'changing tracks cancels both metadata requests and drops old results',
    () async {
      final oldLyrics = Completer<LyricsDocument?>();
      final oldComments = Completer<CommentsDocument?>();
      late RequestScope lyricScope;
      late RequestScope commentScope;
      lyricsLoader = (_, scope) {
        lyricScope = scope;
        return oldLyrics.future;
      };
      commentsLoader = (_, scope, _) {
        commentScope = scope;
        return oldComments.future;
      };
      await notifier.playCatalogTrack(track);
      expect(container.read(playerProvider).lyricsLoading, isTrue);
      expect(container.read(playerProvider).commentsLoading, isTrue);

      final next = fakeTrack(remoteSongId: '456');
      lyricsLoader = (value, _) async => lyricsFor(value);
      commentsLoader = (value, _, sort) async => commentsFor(value, sort);
      await notifier.playCatalogTrack(next);
      await _flush();
      expect(lyricScope.cancellation.isCancelled, isTrue);
      expect(commentScope.cancellation.isCancelled, isTrue);

      oldLyrics.complete(lyricsFor(track));
      oldComments.complete(commentsFor(track, CommentSort.hot));
      await _flush();
      expect(container.read(playerProvider).lyrics!.trackKey, next.key);
      expect(container.read(playerProvider).comments!.trackKey, next.key);
    },
  );

  test('metadata retry bypasses cache without restarting playback', () async {
    lyricsLoader = (_, _) async => throw StateError('unavailable');
    commentsLoader = (_, _, _) async => throw StateError('unavailable');
    await notifier.playCatalogTrack(track);
    await _flush();
    expect(container.read(playerProvider).lyricsError, isNotNull);
    expect(container.read(playerProvider).commentsError, isNotNull);

    final pending = Completer<LyricsDocument?>();
    var calls = 0;
    lyricsLoader = (_, scope) {
      calls++;
      expect(scope.forceRefresh, isTrue);
      return pending.future;
    };
    commentsLoader = (value, scope, sort) async {
      expect(scope.forceRefresh, isTrue);
      return commentsFor(value, sort);
    };
    final retry = notifier.retryLyrics();
    await notifier.retryLyrics();
    expect(calls, 1);
    expect(container.read(playerProvider).lyricsError, isNull);
    pending.complete(lyricsFor(track));
    await retry;
    await notifier.loadComments(forceRefresh: true);
    expect(container.read(playerProvider).lyrics!.lines, hasLength(2));
    expect(container.read(playerProvider).comments!.items, hasLength(1));
    expect(container.read(playerProvider).lyricsError, isNull);
    expect(container.read(playerProvider).commentsError, isNull);
    expect(playback.tracks, hasLength(1));
  });

  test(
    'changing comment sort cancels hot request and ignores its late data',
    () async {
      final hot = Completer<CommentsDocument?>();
      late RequestScope oldScope;
      commentsLoader = (value, scope, sort) {
        if (sort == CommentSort.hot) {
          oldScope = scope;
          return hot.future;
        }
        return Future.value(commentsFor(value, sort));
      };
      await notifier.playCatalogTrack(track);
      await notifier.loadComments(sort: CommentSort.newest);
      hot.complete(commentsFor(track, CommentSort.hot));
      await _flush();
      final state = container.read(playerProvider);
      expect(oldScope.cancellation.isCancelled, isTrue);
      expect(state.commentsSort, CommentSort.newest);
      expect(state.comments!.items.single.text, 'newest real comment');
      expect(state.commentsLoading, isFalse);
    },
  );

  testWidgets(
    'both lyric pages show loaded real lines instead of empty state',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(400, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      lyricsLoader = (value, _) async => lyricsFor(value);
      await notifier.playCatalogTrack(track);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(theme: NoraTheme.dark, home: const PlayerPage()),
        ),
      );
      await tester.tap(find.byType(CoverImage));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Real line 123'), findsOneWidget);
      expect(find.text('Second real line'), findsOneWidget);
      expect(find.text('暂无歌词'), findsNothing);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: NoraTheme.dark,
            home: const PlayerLyricsPage(),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('Real line 123'), findsOneWidget);
      expect(find.text('暂无歌词'), findsNothing);
    },
  );

  testWidgets('open comment sheet reacts to completion and newest selection', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(400, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final pending = Completer<CommentsDocument?>();
    commentsLoader = (_, _, _) => pending.future;
    await notifier.playCatalogTrack(track);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(theme: NoraTheme.dark, home: const PlayerPage()),
      ),
    );
    await tester.tap(find.text('评论'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    pending.complete(commentsFor(track, CommentSort.hot));
    await tester.pump();
    expect(find.text('hot real comment'), findsOneWidget);
    expect(find.text('暂无评论'), findsNothing);
    expect(find.text('共 52 条'), findsOneWidget);

    commentsLoader = (value, _, sort) async => commentsFor(value, sort);
    await tester.tap(find.text('最新'));
    await tester.pump();
    expect(find.text('newest real comment'), findsOneWidget);
    expect(find.text('hot real comment'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
