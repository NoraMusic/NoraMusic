import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/domain/repositories/music_catalog_repository.dart';
import 'package:noramusic/domain/services/platform_request_scheduler.dart';
import 'package:noramusic/domain/services/playback_track_metadata.dart';

import '../../support/source_switch_test_support.dart';

class _Catalog implements MusicCatalogRepository {
  bool searchable = true;
  bool supportsDetails = true;
  List<Track> results = [];
  final searches = <SearchRequest>[];
  final details = <SongKey>[];
  Track? detail;
  Future<List<Track>> Function(RequestScope)? onSearch;

  @override
  CatalogCapabilities capabilities(SourceCode source) => CatalogCapabilities(
    sourceCode: source,
    searchTypes: searchable ? {SearchType.track} : {},
    trackDetails: supportsDetails,
  );

  @override
  Future<CatalogSearchPage> search(
    SearchRequest request, {
    required RequestScope scope,
  }) async {
    searches.add(request);
    return CatalogSearchPage(
      query: request.query,
      source: request.source,
      pageInfo: const PageInfo(page: 1, pageSize: 50, hasMore: false),
      tracks: await onSearch?.call(scope) ?? results,
      fetchedAt: DateTime.now().toUtc(),
    );
  }

  @override
  Future<Track> trackDetails(SongKey key, {required RequestScope scope}) async {
    details.add(key);
    if (!supportsDetails) throw requestFailure(ErrorCodes.catalogUnsupported);
    return detail ?? matchingTrack(key.sourceCode.value, id: key.remoteSongId);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

RequestScope scope({Duration budget = const Duration(seconds: 15)}) =>
    RequestScope(
      requestId: 'room-metadata-test',
      generation: 0,
      deadline: DateTime.now().toUtc().add(budget),
      cancellation: CancellationSignal(),
    );

Matcher catalogError(String code) =>
    isA<CatalogException>().having((error) => error.error.code, 'code', code);

void main() {
  for (final platform in ['kw', 'kg', 'tx', 'wy', 'mg']) {
    test('$platform recovers only the exact search result', () async {
      final snapshot = matchingTrack(platform, id: '42', payload: false);
      final exact = matchingTrack(platform, id: '42');
      final catalog = _Catalog()
        ..supportsDetails = platform != 'kg'
        ..results = [
          matchingTrack(platform, id: '41'),
          matchingTrack(platform == 'kw' ? 'tx' : 'kw', id: '42'),
          matchingTrack(platform, id: '42', payload: false),
          exact,
        ];
      final recovered = await playbackTrackMetadata(
        catalog,
        snapshot,
        scope: scope(),
      );
      expect(recovered, same(exact));
      expect(catalog.searches.single.source, snapshot.key.sourceCode);
      expect(catalog.searches.single.query, snapshot.title);
      expect(catalog.searches.single.pageSize, 50);
      expect(catalog.details, isEmpty);
    });
  }

  test('existing provider metadata needs no catalog requests', () async {
    final track = matchingTrack('kg');
    final catalog = _Catalog()..supportsDetails = false;
    expect(
      await playbackTrackMetadata(catalog, track, scope: scope()),
      same(track),
    );
    expect(catalog.searches, isEmpty);
    expect(catalog.details, isEmpty);
  });

  test('no exact hit falls back to supported details', () async {
    final snapshot = matchingTrack('wy', payload: false);
    final catalog = _Catalog()..results = [matchingTrack('wy', id: 'other')];
    final recovered = await playbackTrackMetadata(
      catalog,
      snapshot,
      scope: scope(),
    );
    expect(recovered.key, snapshot.key);
    expect(recovered.providerPayload, isNotNull);
    expect(catalog.searches, hasLength(1));
    expect(catalog.details, [snapshot.key]);
  });

  test('search failure still allows supported details', () async {
    final snapshot = matchingTrack('tx', payload: false);
    final catalog = _Catalog()
      ..onSearch = (_) async => throw requestFailure('CatalogUnavailable');
    final recovered = await playbackTrackMetadata(
      catalog,
      snapshot,
      scope: scope(),
    );
    expect(recovered.key, snapshot.key);
    expect(catalog.details, [snapshot.key]);
  });

  test('unsupported search is skipped', () async {
    final snapshot = matchingTrack('mg', payload: false);
    final catalog = _Catalog()..searchable = false;
    await playbackTrackMetadata(catalog, snapshot, scope: scope());
    expect(catalog.searches, isEmpty);
    expect(catalog.details, [snapshot.key]);
  });

  test('no exact hit never calls unsupported details', () async {
    final catalog = _Catalog()
      ..supportsDetails = false
      ..results = [matchingTrack('kg', id: 'other')];
    await expectLater(
      playbackTrackMetadata(
        catalog,
        matchingTrack('kg', payload: false),
        scope: scope(),
      ),
      throwsA(catalogError(ErrorCodes.metadataIncomplete)),
    );
    expect(catalog.details, isEmpty);
  });

  test('search failure is preserved when details are unsupported', () async {
    final failure = requestFailure('RateLimited');
    final catalog = _Catalog()
      ..supportsDetails = false
      ..onSearch = (_) async => throw failure;
    await expectLater(
      playbackTrackMetadata(
        catalog,
        matchingTrack('kg', payload: false),
        scope: scope(),
      ),
      throwsA(same(failure)),
    );
    expect(catalog.details, isEmpty);
  });

  for (final detail in [
    matchingTrack('wy', id: 'other'),
    matchingTrack('tx'),
    matchingTrack('wy', payload: false),
  ]) {
    test('rejects unusable details ${detail.key} '
        'payload=${detail.providerPayload != null}', () async {
      final catalog = _Catalog()..detail = detail;
      await expectLater(
        playbackTrackMetadata(
          catalog,
          matchingTrack('wy', payload: false),
          scope: scope(),
        ),
        throwsA(catalogError(ErrorCodes.metadataIncomplete)),
      );
    });
  }

  test('cancelled request starts no lookup', () async {
    final request = scope()..cancellation.cancel();
    final catalog = _Catalog();
    await expectLater(
      playbackTrackMetadata(
        catalog,
        matchingTrack('wy', payload: false),
        scope: request,
      ),
      throwsA(catalogError('Cancelled')),
    );
    expect(catalog.searches, isEmpty);
    expect(catalog.details, isEmpty);
  });

  test('expired request starts no lookup', () async {
    final catalog = _Catalog();
    await expectLater(
      playbackTrackMetadata(
        catalog,
        matchingTrack('wy', payload: false),
        scope: scope(budget: Duration.zero),
      ),
      throwsA(catalogError(ErrorCodes.sourceTimeout)),
    );
    expect(catalog.searches, isEmpty);
    expect(catalog.details, isEmpty);
  });

  test('cancelled search never falls back to details', () async {
    final catalog = _Catalog()
      ..onSearch = (_) async => throw requestFailure('Cancelled');
    await expectLater(
      playbackTrackMetadata(
        catalog,
        matchingTrack('wy', payload: false),
        scope: scope(),
      ),
      throwsA(catalogError('Cancelled')),
    );
    expect(catalog.details, isEmpty);
  });

  test('cancellation interrupts pending search without details', () async {
    final pending = Completer<List<Track>>();
    final started = Completer<void>();
    final request = scope();
    final catalog = _Catalog()
      ..onSearch = (_) {
        started.complete();
        return pending.future;
      };
    final assertion = expectLater(
      playbackTrackMetadata(
        catalog,
        matchingTrack('wy', payload: false),
        scope: request,
      ),
      throwsA(catalogError('Cancelled')),
    );
    await started.future;
    request.cancellation.cancel();
    pending.complete([matchingTrack('wy')]);
    await assertion;
    expect(catalog.details, isEmpty);
  });

  test('pending search obeys the shared deadline without details', () async {
    final pending = Completer<List<Track>>();
    final catalog = _Catalog()..onSearch = (_) => pending.future;
    try {
      await expectLater(
        playbackTrackMetadata(
          catalog,
          matchingTrack('wy', payload: false),
          scope: scope(budget: const Duration(milliseconds: 30)),
        ),
        throwsA(catalogError(ErrorCodes.sourceTimeout)),
      );
      expect(catalog.details, isEmpty);
    } finally {
      pending.complete([]);
    }
  });
}
