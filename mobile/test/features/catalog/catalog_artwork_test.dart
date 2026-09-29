import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/data/catalog/catalog_providers.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/cover_resource.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/domain/repositories/music_catalog_repository.dart';
import 'package:noramusic/features/catalog/application/catalog_artwork.dart';
import 'package:noramusic/features/catalog/application/catalog_feed.dart';
import 'package:noramusic/features/library/application/library_persistence.dart';

import '../../support/catalog_test_doubles.dart';

class _Catalog implements MusicCatalogRepository {
  final requests = <(SongKey, RequestScope)>[];
  bool hasCover = false;
  late Future<Track> Function(SongKey) details;

  @override
  CatalogCapabilities capabilities(SourceCode source) => CatalogCapabilities(
    sourceCode: source,
    cover: hasCover,
    trackDetails: {'wy', 'tx', 'mg', 'kw'}.contains(source.value),
  );

  @override
  Future<Track> trackDetails(SongKey key, {required RequestScope scope}) {
    requests.add((key, scope));
    return details(key);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Track _track(SourceCode source, {String id = '1', Uri? cover}) => Track(
  key: SongKey(sourceCode: source, remoteSongId: id),
  title: 'Fixture',
  artists: const [ArtistRef(name: 'Artist')],
  sourceLabel: source.value,
  coverUrl: cover,
  createdAt: testNow,
  updatedAt: testNow,
);

void main() {
  late _Catalog catalog;
  late ProviderContainer container;
  final uri = Uri.parse('https://img.test/album.jpg');

  setUp(() {
    catalog = _Catalog();
    catalog.details = (key) async =>
        _track(key.sourceCode, id: key.remoteSongId, cover: uri);
    container = ProviderContainer(
      overrides: [musicCatalogRepositoryProvider.overrideWithValue(catalog)],
    );
    addTearDown(container.dispose);
  });

  Future<void> settle() async {
    for (var i = 0; i < 5; i++) {
      await Future<void>.delayed(Duration.zero);
    }
  }

  for (final source in ['wy', 'tx', 'mg', 'kw']) {
    test(
      '$source missing saved artwork resolves through track details',
      () async {
        final saved = restoreLibraryTrack(
          storeLibraryTrack(_track(SourceCode(source))),
        );
        final provider = catalogArtworkProvider((
          track: saved,
          preferResolved: false,
        ));
        container.listen(provider, (_, _) {});
        expect(container.read(provider), isNull);
        await settle();
        expect(container.read(provider), uri);
        expect(catalog.requests.single.$1, saved.key);
        expect(saved.coverUrl, isNull);
      },
    );
  }

  test(
    'list and player share detail lookup even for separate saved objects',
    () async {
      final track = _track(SourceCode('wy'));
      final saved = restoreLibraryTrack(storeLibraryTrack(track));
      final list = catalogArtworkProvider((
        track: saved,
        preferResolved: false,
      ));
      final player = catalogArtworkProvider((
        track: track,
        preferResolved: true,
      ));
      container.listen(list, (_, _) {});
      container.listen(player, (_, _) {});
      await settle();
      expect(container.read(list), uri);
      expect(container.read(player), uri);
      expect(catalog.requests, hasLength(1));
    },
  );

  test('inline covers never trigger unnecessary track details', () async {
    for (final source in ['wy', 'kg', 'tx', 'mg', 'kw']) {
      final track = _track(SourceCode(source), cover: uri);
      final provider = catalogArtworkProvider((
        track: track,
        preferResolved: false,
      ));
      container.listen(provider, (_, _) {});
      expect(container.read(provider), uri);
    }
    await settle();
    expect(catalog.requests, isEmpty);
  });

  test(
    'unregistered, local and unsupported sources do not request details',
    () async {
      for (final source in ['local', 'qs', 'import_unavailable', 'kg']) {
        final provider = catalogArtworkProvider((
          track: _track(SourceCode(source)),
          preferResolved: true,
        ));
        container.listen(provider, (_, _) {});
        expect(container.read(provider), isNull);
      }
      await settle();
      expect(catalog.requests, isEmpty);
    },
  );

  test(
    'detail errors leave an empty cover without breaking the consumer',
    () async {
      catalog.details = (_) async => throw StateError('offline');
      final provider = catalogArtworkProvider((
        track: _track(SourceCode('wy')),
        preferResolved: false,
      ));
      container.listen(provider, (_, _) {});
      await settle();
      expect(container.read(provider), isNull);
      expect(catalog.requests, hasLength(1));
    },
  );

  test('wrong-song details cannot supply artwork', () async {
    catalog.details = (_) async =>
        _track(SourceCode('wy'), id: 'other', cover: uri);
    final provider = catalogArtworkProvider((
      track: _track(SourceCode('wy')),
      preferResolved: false,
    ));
    container.listen(provider, (_, _) {});
    await settle();
    expect(container.read(provider), isNull);
  });

  test('disposing artwork cancels outstanding details', () async {
    catalog.details = (_) => Completer<Track>().future;
    final provider = catalogArtworkProvider((
      track: _track(SourceCode('wy')),
      preferResolved: false,
    ));
    final subscription = container.listen(provider, (_, _) {});
    await settle();
    final scope = catalog.requests.single.$2;
    subscription.close();
    await settle();
    expect(scope.isCancelled, isTrue);
  });

  test(
    'Kuwo falls back to details when supplemental artwork is absent',
    () async {
      catalog.hasCover = true;
      container.dispose();
      container = ProviderContainer(
        overrides: [
          musicCatalogRepositoryProvider.overrideWithValue(catalog),
          catalogTrackCoverProvider.overrideWith((ref, track) async => null),
        ],
      );
      addTearDown(container.dispose);
      final provider = catalogArtworkProvider((
        track: _track(SourceCode.kw),
        preferResolved: false,
      ));
      container.listen(provider, (_, _) {});
      await settle();
      expect(container.read(provider), uri);
      expect(catalog.requests, hasLength(1));
    },
  );

  test(
    'resolved cover failure keeps inline artwork without extra requests',
    () async {
      catalog.hasCover = true;
      container.dispose();
      container = ProviderContainer(
        overrides: [
          musicCatalogRepositoryProvider.overrideWithValue(catalog),
          catalogTrackCoverProvider.overrideWith(
            (ref, track) => Future<CoverResource?>.error(StateError('offline')),
          ),
        ],
      );
      addTearDown(container.dispose);
      final provider = catalogArtworkProvider((
        track: _track(SourceCode.kw, cover: uri),
        preferResolved: true,
      ));
      container.listen(provider, (_, _) {});
      await settle();
      expect(container.read(provider), uri);
      expect(catalog.requests, isEmpty);
    },
  );
}
