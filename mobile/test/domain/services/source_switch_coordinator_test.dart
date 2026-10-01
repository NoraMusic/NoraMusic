import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/data/together/room_protocol.dart';
import 'package:noramusic/domain/models/active_source_state.dart';
import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/services/source_switch_coordinator.dart';
import 'package:noramusic/domain/services/track_resolver.dart';
import 'package:noramusic/features/sources/application/source_switch_providers.dart';

import '../../support/source_switch_test_support.dart';

Future<ResolvedTrackResource> resolve(SourceSwitchSession session) =>
    session.run((resource, _) async => resource);

void main() {
  late SourceSwitchFixture fixture;
  setUp(() => fixture = SourceSwitchFixture());
  tearDown(() => fixture.dispose());

  test('original platform succeeds without searching', () async {
    final original = matchingTrack('tx');
    final result = await resolve(fixture.session(original));
    expect(result.originalTrack, same(original));
    expect(result.resourceTrack.key, original.key);
    expect(fixture.catalog.searches, isEmpty);
    expect(fixture.runtime.calls, ['tx']);
  });

  test('disabled switch never searches after a failure', () async {
    fixture.runtime.onResolve = (_, _) async => throw sourceFailure();
    await expectLater(
      resolve(fixture.session(matchingTrack('tx'), enabled: false)),
      throwsA(isA<SourceException>()),
    );
    expect(fixture.catalog.searches, isEmpty);
    expect(fixture.runtime.calls, ['tx']);
  });

  test('Qishui forces matching without a global switch', () async {
    final original = matchingTrack('qs');
    final resource = await resolve(fixture.session(original, enabled: false));
    expect(resource.originalTrack.key, original.key);
    expect(resource.resourceTrack.key.sourceCode.value, 'kw');
    expect(fixture.catalog.details, isEmpty);
    expect(fixture.catalog.searches, ['kw']);
  });

  test(
    'missing original metadata falls back without replacing its identity',
    () async {
      fixture.catalog.onSearch = (source, _) async =>
          source.value == 'tx' ? [] : [matchingTrack(source.value)];
      fixture.catalog.onDetails = (_, _) async => throw const CatalogException(
        AppError(
          code: ErrorCodes.trackNotFound,
          message: 'Removed',
          kind: AppErrorKind.notFound,
          retryable: false,
        ),
      );
      final original = matchingTrack('tx', payload: false);
      final result = await resolve(fixture.session(original));
      expect(result.originalTrack.key.sourceCode.value, 'tx');
      expect(result.originalTrack.providerPayload, isNull);
      expect(result.resourceTrack.key.sourceCode.value, 'kw');
    },
  );

  for (final platform in SourceSwitchCoordinator.platformOrder) {
    test(
      '$platform room snapshot resolves the same song as discovery',
      () async {
        final discoveryTrack = matchingTrack(platform);
        final discovery = await resolve(fixture.session(discoveryTrack));
        fixture.resolver.cache.invalidate(discoveryTrack.key);
        final roomTrack = RoomTrack.fromJson(
          RoomTrack.fromTrack(discoveryTrack).toJson(),
        ).toTrack();
        expect(roomTrack.providerPayload, isNull);

        final room = await resolve(
          fixture.coordinator.session(
            roomTrack,
            allowSwitch: true,
            forceOriginal: true,
            cancellation: fixture.session(roomTrack).cancellation,
          ),
        );
        expect(room.originalTrack, same(roomTrack));
        expect(room.resourceTrack.key, discovery.resourceTrack.key);
        expect(
          room.resourceTrack.providerPayload!.musicInfo,
          discoveryTrack.providerPayload!.musicInfo,
        );
        expect(room.resolvedUrl.url, discovery.resolvedUrl.url);
        expect(fixture.runtime.calls, [platform, platform]);
        expect(fixture.catalog.searches, [platform]);
        expect(fixture.catalog.details, isEmpty);
      },
    );
  }

  test('room never substitutes a same-title song or another source', () async {
    fixture.catalog.onSearch = (source, _) async => [
      matchingTrack(source.value, id: 'other'),
      matchingTrack('kw'),
    ];
    final snapshot = RoomTrack.fromTrack(matchingTrack('kg')).toTrack();
    await expectLater(
      resolve(
        fixture.coordinator.session(
          snapshot,
          allowSwitch: true,
          forceOriginal: true,
          cancellation: fixture.session(snapshot).cancellation,
        ),
      ),
      throwsA(isA<CatalogException>()),
    );
    expect(fixture.catalog.searches, ['kg']);
    expect(fixture.catalog.details, isEmpty);
    expect(fixture.runtime.calls, isEmpty);
  });

  for (final code in [
    ErrorCodes.sourceTimeout,
    ErrorCodes.rateLimited,
    ErrorCodes.resourceUnavailable,
    ErrorCodes.metadataIncomplete,
  ]) {
    test('$code tries another platform', () async {
      fixture.runtime.onResolve = (source, _) async {
        if (source.value == 'tx') throw sourceFailure(code);
      };
      final result = await resolve(fixture.session(matchingTrack('tx')));
      expect(result.resourceTrack.key.sourceCode.value, 'kw');
      expect(fixture.runtime.calls, ['tx', 'kw']);
    });
  }

  test('all platforms are attempted once in stable order', () async {
    fixture.runtime.onResolve = (_, _) async => throw sourceFailure();
    final session = fixture.session(matchingTrack('tx'));
    await expectLater(resolve(session), throwsA(isA<SourceException>()));
    expect(fixture.runtime.calls, ['tx', 'kw', 'kg', 'wy', 'mg']);
    expect(fixture.catalog.searches, ['kw', 'kg', 'wy', 'mg']);
    await expectLater(resolve(session), throwsA(isA<SourceException>()));
    expect(fixture.runtime.calls.length, 5);
  });

  test('skips platforms without runtime or catalog capabilities', () async {
    final other = SourceSwitchFixture(platforms: ['kg', 'wy']);
    addTearDown(other.dispose);
    other.catalog.searchable = {'wy'};
    final result = await resolve(other.session(matchingTrack('qs')));
    expect(result.resourceTrack.key.sourceCode.value, 'wy');
    expect(other.catalog.searches, ['wy']);
  });

  test('wrong versions and ambiguous matches are not played', () async {
    fixture.catalog.onSearch = (source, _) async => switch (source.value) {
      'kw' => [matchingTrack('kw', title: 'Song Remix')],
      'kg' => [matchingTrack('kg', artist: 'Other')],
      'tx' => [matchingTrack('tx', durationMs: 260000)],
      'wy' => [matchingTrack('wy'), matchingTrack('wy', id: '2')],
      _ => [matchingTrack('mg')],
    };
    final result = await resolve(fixture.session(matchingTrack('qs')));
    expect(result.resourceTrack.key.sourceCode.value, 'mg');
    expect(fixture.runtime.calls, ['mg']);
  });

  test('load failure invalidates URL and continues the same session', () async {
    final result = await fixture.session(matchingTrack('qs')).run((
      resource,
      _,
    ) async {
      if (resource.resourceTrack.key.sourceCode.value == 'kw') {
        throw StateError('Media rejected');
      }
      return resource;
    });
    expect(result.resourceTrack.key.sourceCode.value, 'kg');
    expect(fixture.resolver.cache.get(matchingTrack('kw').key, '320k'), isNull);
  });

  test(
    'later media failure never retries an already attempted platform',
    () async {
      final session = fixture.session(matchingTrack('qs'));
      await resolve(session);
      session.rejectCurrent(StateError('Media interrupted'));
      final next = await resolve(session);
      expect(next.resourceTrack.key.sourceCode.value, 'kg');
      expect(fixture.catalog.searches, ['kw', 'kg']);
    },
  );

  test(
    'platform timeout cancels work before trying the next platform',
    () async {
      final other = SourceSwitchFixture(
        budget: const Duration(milliseconds: 100),
      );
      addTearDown(other.dispose);
      final pending = Completer<void>();
      other.runtime.onResolve = (source, _) async {
        if (source.value == 'kw') await pending.future;
      };
      final result = await resolve(other.session(matchingTrack('qs')));
      expect(result.resourceTrack.key.sourceCode.value, 'kg');
      expect(other.runtime.cancellations.first.isCancelled, isTrue);
      pending.complete();
    },
  );

  test('user cancellation does not trigger fallback', () async {
    final started = Completer<void>();
    final pending = Completer<void>();
    fixture.runtime.onResolve = (_, _) async {
      started.complete();
      await pending.future;
    };
    final session = fixture.session(matchingTrack('qs'));
    final assertion = expectLater(
      resolve(session),
      throwsA(predicate(isResolutionCancelled)),
    );
    await started.future;
    session.cancellation.cancel();
    await assertion;
    pending.complete();
    expect(fixture.catalog.searches, ['kw']);
  });

  test('successful mapping persists without a playable URL', () async {
    final original = matchingTrack('qs');
    await resolve(fixture.session(original));
    final restored = PersistentTrackMatchCache(fixture.persistence);
    expect(restored.get(original)?.key.sourceCode.value, 'kw');
    final stored = fixture.persistence.read(
      PersistentTrackMatchCache.documentKey,
    )!;
    expect(stored.toString(), isNot(contains('audio.example.org')));
    fixture.catalog.searches.clear();
    await resolve(fixture.session(original));
    expect(fixture.catalog.searches, isEmpty);
    expect(restored.get(matchingTrack('qs', title: 'Different')), isNull);
  });

  test(
    'expired mapping is forgotten and remaining platforms are searched once',
    () async {
      final original = matchingTrack('qs');
      fixture.matches.remember(original, matchingTrack('kw'));
      fixture.runtime.onResolve = (source, _) async {
        if (source.value == 'kw') throw sourceFailure();
      };
      final result = await resolve(fixture.session(original));
      expect(result.resourceTrack.key.sourceCode.value, 'kg');
      expect(fixture.catalog.searches, ['kg']);
      expect(fixture.runtime.calls, ['kw', 'kg']);
      expect(fixture.matches.get(original)!.key.sourceCode.value, 'kg');
    },
  );

  test('startup expiration is a failure, not a user cancellation', () async {
    final pending = Completer<void>();
    final coordinator = SourceSwitchCoordinator(
      catalog: fixture.catalog,
      matches: fixture.matches,
      resolver: TrackResolver(
        runtime: fixture.runtime,
        ensureStarted: () => pending.future,
      ),
      attemptBudget: const Duration(milliseconds: 20),
    );
    final signal = fixture.session(matchingTrack('qs')).cancellation;
    await expectLater(
      resolve(
        coordinator.session(
          matchingTrack('qs'),
          allowSwitch: false,
          cancellation: signal,
        ),
      ),
      throwsA(predicate((Object error) => !isResolutionCancelled(error))),
    );
    expect(fixture.runtime.calls, isEmpty);
    pending.complete();
  });

  test('original failure preserves a cached alternate for fallback', () async {
    final original = matchingTrack('tx');
    fixture.matches.remember(original, matchingTrack('wy'));
    fixture.runtime.onResolve = (source, _) async {
      if (source.value == 'tx') throw sourceFailure();
    };
    final result = await resolve(fixture.session(original));
    expect(result.resourceTrack.key.sourceCode.value, 'wy');
    expect(fixture.catalog.searches, isEmpty);
  });

  test(
    'legacy Qishui matches persist even when the preserved key is unchanged',
    () async {
      final original = matchingTrack('tx').withImportSource(SourceCode('qs'));
      fixture.catalog.searchable = {'tx'};
      final result = await resolve(fixture.session(original, enabled: false));
      expect(result.resourceTrack.key, original.key);
      expect(fixture.matches.get(original)!.key, original.key);
      fixture.catalog.searches.clear();
      await resolve(fixture.session(original, enabled: false));
      expect(fixture.catalog.searches, isEmpty);
    },
  );

  test('missing active source does not fan out searches', () async {
    fixture.runtime.active = const ActiveSourceState.idle();
    await expectLater(
      resolve(fixture.session(matchingTrack('qs'))),
      throwsA(isA<SourceException>()),
    );
    expect(fixture.catalog.searches, isEmpty);
  });

  test('maximum quality permits a lower available source quality', () async {
    final session = fixture.coordinator.session(
      matchingTrack('qs'),
      allowSwitch: true,
      cancellation: fixture.session(matchingTrack('qs')).cancellation,
      preferred: AudioQuality.lossless,
    );
    final resource = await resolve(session);
    expect(resource.resolvedUrl.quality, '320k');
    expect(fixture.runtime.calls, isNotEmpty);
  });
}
