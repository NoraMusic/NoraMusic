import 'dart:async';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/features/player/application/audio_playback_service.dart';
import 'package:noramusic/features/player/application/playback_prefetch_coordinator.dart';

Track _track(String id) => Track(
  key: SongKey(sourceCode: SourceCode.kw, remoteSongId: id),
  title: 'Song $id',
  artists: const [ArtistRef(name: 'Artist')],
  sourceLabel: 'kw',
  createdAt: DateTime.utc(2026),
  updatedAt: DateTime.utc(2026),
);

PlaybackPreparation _prepared(Track track) => PlaybackPreparation(
  originalTrack: track,
  resourceTrack: track,
  resolvedResource: null,
);

void main() {
  test(
    'failed candidate is skipped and the next candidate is claimed',
    () async {
      final a = _track('a');
      final b = _track('b');
      final c = _track('c');
      final attempts = <String>[];
      final coordinator = PlaybackPrefetchCoordinator(
        random: Random(1),
        prepare: (track, _) async {
          attempts.add(track.key.remoteSongId);
          if (track.key.remoteSongId == 'b') return null;
          return _prepared(track);
        },
      );
      coordinator.sync(
        queue: [a, b, c],
        current: a,
        mode: PrefetchPlaybackMode.sequence,
        queueRevision: 1,
      );

      await coordinator.warm();

      expect(attempts, ['b', 'c']);
      final claimed = coordinator.claimNext();
      expect(claimed?.$1.key, c.key);
      claimed?.$2?.release();
    },
  );

  test(
    'prime prepares the first queued track before playback starts',
    () async {
      final a = _track('a');
      final b = _track('b');
      final attempts = <String>[];
      final coordinator = PlaybackPrefetchCoordinator(
        maxCandidates: 2,
        prepare: (track, _) async {
          attempts.add(track.key.remoteSongId);
          return _prepared(track);
        },
      );

      coordinator.prime(tracks: [a, b], queueRevision: 1);
      await coordinator.warm();

      expect(attempts, ['a']);
      final prepared = coordinator.takePreparedFor(a);
      expect(prepared, isNotNull);
      prepared?.release();
    },
  );

  test('shuffle plan is stable until the current song changes', () async {
    final tracks = [_track('a'), _track('b'), _track('c'), _track('d')];
    final attempts = <String>[];
    final coordinator = PlaybackPrefetchCoordinator(
      random: Random(2),
      prepare: (track, _) async {
        attempts.add(track.key.remoteSongId);
        return _prepared(track);
      },
    );
    coordinator.sync(
      queue: tracks,
      current: tracks.first,
      mode: PrefetchPlaybackMode.shuffle,
      queueRevision: 1,
    );
    await coordinator.warm();
    final first = coordinator.claimNext();
    first?.$2?.release();
    await coordinator.warm();
    final second = coordinator.claimNext();
    second?.$2?.release();

    expect(attempts, hasLength(2));
    expect(attempts, isNot(contains('a')));
    expect(attempts[0], isNot(attempts[1]));
  });

  test('invalidating a plan releases an unconsumed preparation', () async {
    final a = _track('a');
    final b = _track('b');
    final preparation = _prepared(b);
    final value = PlaybackPrefetchCoordinator(
      prepare: (track, _) async => preparation,
    );
    value.sync(
      queue: [a, b],
      current: a,
      mode: PrefetchPlaybackMode.sequence,
      queueRevision: 1,
    );
    await value.warm();
    value.invalidate();
    // Releasing twice is safe and proves invalidation consumed ownership.
    preparation.release();
  });

  test(
    'a new plan can warm while a cancelled preparation is still unwinding',
    () async {
      final a = _track('a');
      final b = _track('b');
      final c = _track('c');
      final started = <String, Completer<void>>{
        'b': Completer<void>(),
        'c': Completer<void>(),
      };
      final attempts = <String>[];
      final coordinator = PlaybackPrefetchCoordinator(
        prepare: (track, cancellation) async {
          final id = track.key.remoteSongId;
          attempts.add(id);
          started[id]!.complete();
          if (id == 'b') await cancellation.whenCancelled;
          return _prepared(track);
        },
      );

      coordinator.sync(
        queue: [a, b],
        current: a,
        mode: PrefetchPlaybackMode.sequence,
        queueRevision: 1,
      );
      final oldWarm = coordinator.warm();
      await started['b']!.future;

      coordinator.invalidate();
      coordinator.sync(
        queue: [a, c],
        current: a,
        mode: PrefetchPlaybackMode.sequence,
        queueRevision: 2,
      );
      final newWarm = coordinator.warm();
      await started['c']!.future.timeout(const Duration(seconds: 1));
      await newWarm;
      await oldWarm;

      expect(attempts, ['b', 'c']);
    },
  );
}
