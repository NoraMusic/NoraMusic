import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/data/catalog/catalog_providers.dart';
import 'package:noramusic/theme/app_theme.dart';
import 'package:noramusic/theme/builtin/nora_light_theme.dart';
import 'package:noramusic/features/library/application/library_persistence.dart';
import 'package:noramusic/features/library/application/playlist_import.dart';
import 'package:noramusic/features/library/presentation/library_page.dart';

import '../support/catalog_test_doubles.dart';
import 'playlist_import_test.dart' show Repository, scope;

void main() {
  test('create, collect and import preserve origins after hydration', () async {
    final persistence = LibraryPersistence();
    final repository = Repository();
    var container = ProviderContainer(
      overrides: [
        libraryPersistenceProvider.overrideWithValue(persistence),
        musicCatalogRepositoryProvider.overrideWithValue(repository),
      ],
    );
    final library = container.read(libraryProvider.notifier);
    library.createPlaylist('Local');
    await library.collectPlaylist(fakePlaylist(id: '456'), 'kw');
    final preview = await PlaylistImportService(repository)
        .preview('123', 'kw', scope());
    await library.importPlaylist(preview);
    expect(library.playlists.map((p) => p.origins.single), [
      PlaylistOrigin.local,
      PlaylistOrigin.collected,
      PlaylistOrigin.imported,
    ]);
    await persistence.flush();
    container.dispose();
    container = ProviderContainer(
      overrides: [libraryPersistenceProvider.overrideWithValue(persistence)],
    );
    final restored = container.read(libraryProvider.notifier).playlists;
    expect(restored.map((p) => p.originLabel), [
      '本地创建',
      '酷我 · 发现收藏',
      '酷我 · 平台导入',
    ]);
    container.dispose();
    persistence.dispose();
  });

  test(
    'old shared identity is not guessed and reimport does not duplicate',
    () async {
      final legacy = StoredPlaylist.fromJson({
        'id': 'catalog-playlist:kw:123',
        'title': 'Old',
        'tracks': [],
      });
      expect(legacy.origins, {PlaylistOrigin.legacyPlatform});
      expect(legacy.platform, 'kw');
      final persistence = LibraryPersistence();
      await persistence.write(
        LibraryPersistence.id,
        LibraryDocument(
          playlists: [
            StoredPlaylist(
              id: legacy.id,
              title: legacy.title,
              tracks: [],
              platform: 'kw',
              origins: const {PlaylistOrigin.collected},
            ),
          ],
        ).toJson(),
      );
      final container = ProviderContainer(
        overrides: [libraryPersistenceProvider.overrideWithValue(persistence)],
      );
      final preview = await PlaylistImportService(Repository())
          .preview('123', 'kw', scope());
      final library = container.read(libraryProvider.notifier);
      await library.importPlaylist(preview);
      expect(library.playlists, hasLength(1));
      expect(library.playlists.single.origins, {
        PlaylistOrigin.collected,
        PlaylistOrigin.imported,
      });
      container.dispose();
      persistence.dispose();
    },
  );

  for (final theme in [buildThemeData(noraLightTokens)]) {
    testWidgets(
      'all origins are visible in playlist management ${theme.brightness}',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(360, 900));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final persistence = LibraryPersistence();
        await persistence.write(
          LibraryPersistence.id,
          LibraryDocument(
            playlists: [
              for (final origin in [
                PlaylistOrigin.local,
                PlaylistOrigin.collected,
                PlaylistOrigin.imported,
              ])
                StoredPlaylist(
                  id: origin.name,
                  title: '歌单 ${origin.name}',
                  tracks: [],
                  origins: {origin},
                  platform: origin == PlaylistOrigin.local ? null : 'kw',
                ),
            ],
          ).toJson(),
        );
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              libraryPersistenceProvider.overrideWithValue(persistence),
            ],
            child: MaterialApp(theme: theme, home: const UserPlaylistsPage()),
          ),
        );
        expect(find.text('我的歌单'), findsOneWidget);
        for (final label in ['本地创建', '酷我 · 发现收藏', '酷我 · 平台导入']) {
          expect(find.text(label), findsOneWidget);
        }
        await tester.tap(find.byTooltip('新建歌单'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        await tester.enterText(find.byType(TextField), '新的本地歌单');
        await tester.tap(find.text('创建'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        await tester.pump(const Duration(milliseconds: 350));
        expect(find.text('新的本地歌单'), findsOneWidget);
        expect(find.text('本地创建'), findsNWidgets(2));
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        persistence.dispose();
      },
    );
  }
}
