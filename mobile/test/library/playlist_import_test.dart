import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/data/catalog/catalog_providers.dart';
import 'package:noramusic/theme/app_theme.dart';
import 'package:noramusic/theme/builtin/nora_light_theme.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/domain/repositories/music_catalog_repository.dart';
import 'package:noramusic/features/library/application/library_persistence.dart';
import 'package:noramusic/features/library/application/playlist_import.dart';
import 'package:noramusic/features/library/presentation/library_page.dart';

import '../support/catalog_test_doubles.dart';
import 'library_persistence_test.dart' show FailingStore;

class Repository implements MusicCatalogRepository {
  final pages = <int>[];
  CatalogEntityKey? requestedKey;
  Future<CatalogPage<Track>> Function(int)? response;
  @override
  Future<Playlist> playlist(
    CatalogEntityKey key, {
    required RequestScope scope,
  }) async {
    requestedKey = key;
    return fakePlaylist(id: key.remoteId);
  }

  @override
  Future<CatalogPage<Track>> playlistTracks(
    CatalogEntityKey key,
    PageRequest page, {
    required RequestScope scope,
  }) async {
    pages.add(page.page);
    return response?.call(page.page) ?? data(page.page);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

CatalogPage<Track> data(int page, {bool more = false}) => CatalogPage(
  items: [fakeTrack(remoteSongId: '$page')],
  pageInfo: PageInfo(page: page, pageSize: 100, hasMore: more),
  fetchedAt: DateTime.now().toUtc(),
);

RequestScope scope([CancellationSignal? cancellation]) => RequestScope(
  requestId: 'test',
  generation: 0,
  deadline: DateTime.now().toUtc().add(const Duration(seconds: 5)),
  cancellation: cancellation ?? CancellationSignal(),
);

void main() {
  test('IDs and platform links, including fragment and share text', () {
    for (final source in ['kw', 'kg', 'tx', 'wy', 'mg']) {
      expect(parsePlaylistReference('123', source).remoteId, '123');
    }
    for (final entry in {
      'kw': 'https://www.kuwo.cn/playlist_detail/123',
      'kg': 'https://www.kugou.com/share?specialid=123',
      'tx': 'https://y.qq.com/n/ryqq/playlist/123',
      'wy': '分享歌单 https://music.163.com/#/playlist?id=123',
      'mg': 'https://music.migu.cn/v3/music/playlist/123',
    }.entries) {
      expect(parsePlaylistReference(entry.value, entry.key).remoteId, '123');
    }
    for (final input in [
      'https://music.163.com.evil.test/playlist?id=123',
      'https://www.kuwo.cn/playlist_detail/123',
      'https://music.163.com/song?id=abc',
    ]) {
      expect(() => parsePlaylistReference(input, 'wy'), throwsFormatException);
    }
    expect(() => parsePlaylistReference('123', 'qs'), throwsFormatException);
    expect(
      parsePlaylistReference(
        'https://www.kugou.com/songlist/gcid_ab123',
        'kg',
      ).remoteId,
      'gcid_ab123',
    );
    expect(
      () => parsePlaylistReference('https://music.163.com/#/song?id=123', 'wy'),
      throwsFormatException,
    );
  });

  test('preview reads all pages without writing', () async {
    final repository = Repository()
      ..response = (page) async => data(page, more: page < 3);
    final preview = await PlaylistImportService(repository)
        .preview('123', 'kw', scope());
    expect(repository.pages, [1, 2, 3]);
    expect(preview.tracks.length, 3);
  });

  test('cancellation rejects late response', () async {
    final pending = Completer<CatalogPage<Track>>();
    final repository = Repository()..response = (_) => pending.future;
    final cancel = CancellationSignal();
    final work = PlaylistImportService(repository)
        .preview('123', 'kw', scope(cancel));
    final assertion = expectLater(work, throwsException);
    await Future<void>.delayed(Duration.zero);
    cancel.cancel();
    await assertion;
    pending.complete(data(1));
  });

  test('expired deadline fails without returning a preview', () async {
    final expired = RequestScope(
      requestId: 'expired',
      generation: 0,
      deadline: DateTime.now().toUtc().subtract(const Duration(seconds: 1)),
      cancellation: CancellationSignal(),
    );
    await expectLater(
      PlaylistImportService(Repository()).preview('123', 'kw', expired),
      throwsException,
    );
  });

  test(
    'save failure retries same identity and restores stored tracks',
    () async {
      final store = FailingStore();
      final persistence = LibraryPersistence(store);
      final container = ProviderContainer(
        overrides: [libraryPersistenceProvider.overrideWithValue(persistence)],
      );
      final preview = await PlaylistImportService(Repository())
          .preview('123', 'kw', scope());
      final library = container.read(libraryProvider.notifier);
      await expectLater(library.importPlaylist(preview), throwsStateError);
      store.fail = false;
      await Future.wait([
        library.importPlaylist(preview),
        library.importPlaylist(preview),
      ]);
      expect(library.playlists.length, 1);
      final restored = LibraryPersistence(store);
      await restored.initialize();
      expect(
        restored.load().playlists.single.tracks.single.key,
        preview.tracks.single.key,
      );
      container.dispose();
      await store.close();
      persistence.dispose();
    },
  );

  testWidgets('preview requires explicit confirmation to save', (tester) async {
    final container = ProviderContainer(
      overrides: [
        musicCatalogRepositoryProvider.overrideWithValue(Repository()),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: buildThemeData(noraLightTokens),
          home: const PlaylistImportPage(),
        ),
      ),
    );
    await tester.enterText(find.byType(TextField), '123');
    await tester.ensureVisible(find.text('解析歌单'));
    await tester.tap(find.text('解析歌单'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(container.read(libraryProvider.notifier).playlists, isEmpty);
    await tester.ensureVisible(find.text('确认导入'));
    await tester.tap(find.text('确认导入'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('已保存到音乐库'), findsOneWidget);
    expect(
      container.read(libraryProvider.notifier).playlists.single.tracks.length,
      1,
    );
  });

  testWidgets('share link selects platform and editing cancels late preview', (
    tester,
  ) async {
    final pending = Completer<CatalogPage<Track>>();
    final repository = Repository()..response = (_) => pending.future;
    final container = ProviderContainer(
      overrides: [musicCatalogRepositoryProvider.overrideWithValue(repository)],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: buildThemeData(noraLightTokens),
          home: const PlaylistImportPage(),
        ),
      ),
    );
    await tester.enterText(
      find.byType(TextField),
      'https://music.163.com/playlist?id=123',
    );
    await tester.ensureVisible(find.text('解析歌单'));
    await tester.tap(find.text('解析歌单'));
    await tester.pump();
    expect(repository.requestedKey?.source.value, 'wy');
    await tester.ensureVisible(find.byType(TextField));
    await tester.enterText(find.byType(TextField), '456');
    pending.complete(data(1));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('确认导入'), findsNothing);
    expect(container.read(libraryProvider.notifier).playlists, isEmpty);
    repository.response = (_) async => data(1);
    await tester.ensureVisible(find.text('解析歌单'));
    await tester.tap(find.text('解析歌单'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(repository.requestedKey?.remoteId, '456');
    expect(find.text('确认导入'), findsOneWidget);
  });

  testWidgets(
    'preview error can retry and saving error does not report success',
    (tester) async {
      final repository = Repository()
        ..response = (_) async => throw StateError('network');
      final store = FailingStore();
      final persistence = LibraryPersistence(store);
      final container = ProviderContainer(
        overrides: [
          musicCatalogRepositoryProvider.overrideWithValue(repository),
          libraryPersistenceProvider.overrideWithValue(persistence),
        ],
      );
      addTearDown(() async {
        container.dispose();
        persistence.dispose();
        await store.close();
      });
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: buildThemeData(noraLightTokens),
            home: const PlaylistImportPage(),
          ),
        ),
      );
      await tester.enterText(find.byType(TextField), '123');
      await tester.ensureVisible(find.text('解析歌单'));
      await tester.tap(find.text('解析歌单'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('读取歌单失败，请重试'), findsOneWidget);
      expect(find.text('确认导入'), findsNothing);
      repository.response = (_) async => data(1);
      await tester.ensureVisible(find.text('解析歌单'));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.text('解析歌单'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.ensureVisible(find.text('确认导入'));
      await tester.tap(find.text('确认导入'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('本地保存失败，请重试保存'), findsOneWidget);
      expect(find.text('已保存到音乐库'), findsNothing);
      store.fail = false;
      await tester.ensureVisible(find.text('确认导入'));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.text('确认导入'));
      await tester.runAsync(() => persistence.flush());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('已保存到音乐库'), findsOneWidget);
      expect(container.read(libraryProvider.notifier).playlists.length, 1);
    },
  );
}
