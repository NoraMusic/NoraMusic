import 'dart:async';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/data/catalog/catalog_providers.dart';
import 'package:noramusic/data/cloud/cloud_store.dart';
import 'package:noramusic/theme/app_theme.dart';
import 'package:noramusic/theme/builtin/nora_light_theme.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/domain/repositories/music_catalog_repository.dart';
import 'package:noramusic/features/catalog/application/catalog_feed.dart';
import 'package:noramusic/features/library/application/collect_playlist.dart';
import 'package:noramusic/features/library/application/library_persistence.dart';
import 'package:noramusic/features/library/presentation/library_page.dart';
import 'package:noramusic/features/playlist/presentation/playlist_detail_page.dart';

import '../support/catalog_test_doubles.dart';

class Repository implements MusicCatalogRepository {
  final pages = <int>[];
  final scopes = <RequestScope>[];
  Future<CatalogPage<Track>> Function(int)? respond;
  @override
  CatalogCapabilities capabilities(SourceCode source) =>
      CatalogCapabilities(sourceCode: source);

  @override
  Future<Playlist> playlist(
    CatalogEntityKey key, {
    required RequestScope scope,
  }) async => fakePlaylist(id: key.remoteId);
  @override
  Future<CatalogPage<Track>> playlistTracks(
    CatalogEntityKey key,
    PageRequest request, {
    required RequestScope scope,
  }) async {
    pages.add(request.page);
    scopes.add(scope);
    return respond?.call(request.page) ?? page(request.page);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

CatalogPage<Track> page(int number, {bool repeat = false}) => CatalogPage(
  items: [fakeTrack(remoteSongId: repeat ? '1' : '$number')],
  pageInfo: PageInfo(
    page: number,
    pageSize: 1,
    total: 2,
    hasMore: number == 1,
    providerRawCount: 1,
    providerPageFingerprint: repeat ? '1' : '$number',
  ),
  fetchedAt: DateTime.now().toUtc(),
);

class FailingStore extends CloudStore {
  FailingStore() : super(NativeDatabase.memory());
  bool fail = true;
  @override
  Future<void> put(String bucket, String id, Map<String, dynamic> value) async {
    if (fail) throw StateError('disk full');
    await super.put(bucket, id, value);
  }
}

void main() {
  final playlist = fakePlaylist(id: '700');
  final id = collectedPlaylistId('kw', playlist.id);

  test('complete collection persists metadata and all pages across database reopen', () async {
    final dir = await Directory.systemTemp.createTemp('playlist-collection');
    final file = File('${dir.path}/library.sqlite');
    final persistence = LibraryPersistence(CloudStore(NativeDatabase(file)));
    await persistence.initialize();
    final repository = Repository();
    final container = ProviderContainer(
      overrides: [
        libraryPersistenceProvider.overrideWithValue(persistence),
        musicCatalogRepositoryProvider.overrideWithValue(repository),
      ],
    );
    final library = container.read(libraryProvider.notifier);
    final operation = library.collectPlaylist(playlist, 'kw');
    await library.collectPlaylist(playlist, 'kw');
    await operation;
    expect(repository.pages, [1, 2]);
    expect(library.byId(id)!.tracks, hasLength(2));
    expect(library.byId(id)!.title, playlist.title);
    await persistence.flush();
    container.dispose();
    await persistence.store!.close();
    persistence.dispose();
    final reopened = LibraryPersistence(CloudStore(NativeDatabase(file)));
    await reopened.initialize();
    expect(reopened.load().playlists.single.id, id);
    expect(reopened.load().playlists.single.tracks, hasLength(2));
    expect(reopened.load().playlists.single.coverUrl, playlist.coverUrl);
    await reopened.store!.close();
    reopened.dispose();
    await dir.delete(recursive: true);
  });

  test('failure publishes no partial playlist and retry can succeed', () async {
    final repository = Repository()
      ..respond = (number) async {
        if (number == 2) throw StateError('offline');
        return page(number);
      };
    final container = ProviderContainer(
      overrides: [musicCatalogRepositoryProvider.overrideWithValue(repository)],
    );
    addTearDown(container.dispose);
    final library = container.read(libraryProvider.notifier);
    await library.collectPlaylist(playlist, 'kw');
    expect(library.byId(id), isNull);
    expect(library.collectionError(id), isNotNull);
    repository.respond = null;
    await library.collectPlaylist(playlist, 'kw');
    expect(library.byId(id)!.tracks, hasLength(2));
    library.removePlaylist(id);
    expect(library.byId(id), isNull);
  });

  test(
    'cancellation drops late pages and repeated provider page fails',
    () async {
      final pending = Completer<CatalogPage<Track>>();
      final repository = Repository()..respond = (_) => pending.future;
      final container = ProviderContainer(
        overrides: [
          musicCatalogRepositoryProvider.overrideWithValue(repository),
        ],
      );
      addTearDown(container.dispose);
      final library = container.read(libraryProvider.notifier);
      final operation = library.collectPlaylist(playlist, 'kw');
      library.cancelCollection(id);
      pending.complete(page(1));
      await operation;
      expect(repository.scopes.first.cancellation.isCancelled, isTrue);
      expect(library.playlists, isEmpty);
      repository.respond = (number) async => page(number, repeat: true);
      await library.collectPlaylist(playlist, 'kw');
      expect(library.playlists, isEmpty);
      expect(library.collectionError(id), contains('完整'));
    },
  );

  test(
    'disk failure rolls back collection and explicit retry writes it',
    () async {
      final store = FailingStore();
      final persistence = LibraryPersistence(store);
      await persistence.initialize();
      final container = ProviderContainer(
        overrides: [
          libraryPersistenceProvider.overrideWithValue(persistence),
          musicCatalogRepositoryProvider.overrideWithValue(Repository()),
        ],
      );
      final library = container.read(libraryProvider.notifier);
      await library.collectPlaylist(playlist, 'kw');
      expect(library.playlists, isEmpty);
      expect(library.collectionError(id), isNotNull);
      await persistence.flush();
      store.fail = false;
      await library.collectPlaylist(playlist, 'kw');
      expect(library.byId(id), isNotNull);
      expect(persistence.load().playlists, hasLength(1));
      container.dispose();
      persistence.dispose();
    },
  );

  testWidgets('heart creates library playlist and second tap removes it', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(420, 1100));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final container = ProviderContainer(
      overrides: [
        musicCatalogRepositoryProvider.overrideWithValue(Repository()),
        catalogTrackCoverProvider.overrideWith((ref, track) async => null),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: buildThemeData(noraLightTokens),
          home: const PlaylistDetailPage(playlistId: 'kw:700'),
        ),
      ),
    );
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    await tester.ensureVisible(find.byTooltip('收藏'));
    await tester.tap(find.byTooltip('收藏'));
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(
      container.read(libraryProvider.notifier).byId(id)!.tracks,
      hasLength(2),
    );
    expect(find.byTooltip('取消收藏'), findsOneWidget);
    await tester.tap(find.byTooltip('取消收藏'));
    await tester.pump();
    expect(container.read(libraryProvider.notifier).byId(id), isNull);
    expect(find.byTooltip('收藏'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
