import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/theme/app_theme.dart';
import 'package:noramusic/theme/builtin/nora_light_theme.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/features/library/application/library_persistence.dart';
import 'package:noramusic/features/library/application/playlist_import.dart';
import 'package:noramusic/features/library/presentation/library_page.dart';

import '../support/catalog_test_doubles.dart';

ImportedPlaylist preview(String id) => ImportedPlaylist(
  CatalogEntityKey(
    source: SourceCode('wy'),
    remoteId: id,
    kind: CatalogEntityKind.playlist,
  ),
  fakePlaylist(id: id)
      .copyWith(title: 'Imported $id', sourceCode: SourceCode('wy')),
  [fakeTrack(source: SourceCode('wy'), remoteSongId: id)],
);

void main() {
  test('every new import notifies existing library subscribers', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final observed = <List<String>>[];
    container.listen(libraryProvider, (_, _) {
      observed.add(
        container
            .read(libraryProvider.notifier)
            .playlists
            .map((playlist) => playlist.id)
            .toList(),
      );
    });
    final library = container.read(libraryProvider.notifier);
    final first = preview('123');
    final second = preview('456');

    await library.importPlaylist(first);
    expect(
      container.read(libraryPersistenceProvider).load().playlists.single.id,
      first.localId,
    );
    expect(observed, [
      [first.localId],
    ]);

    await library.importPlaylist(second);
    expect(observed, [
      [first.localId],
      [first.localId, second.localId],
    ]);
    await library.importPlaylist(first);
    expect(library.playlists, hasLength(2));
    expect(observed.last, [first.localId, second.localId]);
  });

  for (final home in [true, false]) {
    for (final restored in [false, true]) {
      testWidgets(
        'mounted ${home ? 'library' : 'playlist management'} refreshes after imports restored=$restored',
        (tester) async {
          await tester.binding.setSurfaceSize(const Size(430, 1200));
          addTearDown(() => tester.binding.setSurfaceSize(null));
          final persistence = LibraryPersistence();
          addTearDown(persistence.dispose);
          if (restored) {
            await persistence.write(
              LibraryPersistence.id,
              const LibraryDocument(
                playlists: [
                  StoredPlaylist(id: 'existing', title: 'Existing', tracks: []),
                ],
              ).toJson(),
            );
          }
          final container = ProviderContainer(
            overrides: [
              libraryPersistenceProvider.overrideWithValue(persistence),
            ],
          );
          addTearDown(container.dispose);
          await tester.pumpWidget(
            UncontrolledProviderScope(
              container: container,
              child: MaterialApp(
                theme: buildThemeData(noraLightTokens),
                home: home ? const LibraryPage() : const UserPlaylistsPage(),
              ),
            ),
          );
          await tester.pump(const Duration(seconds: 1));
          expect(find.text('还没有歌单'), restored ? findsNothing : findsOneWidget);

          final library = container.read(libraryProvider.notifier);
          for (final id in ['123', '456']) {
            final imported = preview(id);
            await library.importPlaylist(imported);
            // Keep the original page mounted, as it is underneath the import route.
            await tester.pump();
            await tester.pump(const Duration(seconds: 1));
            expect(
              find.byKey(ValueKey('playlist-${imported.localId}')),
              findsOneWidget,
            );
            expect(find.text(imported.playlist.title), findsOneWidget);
            expect(find.text('还没有歌单'), findsNothing);
          }
          expect(find.text('Imported 123'), findsOneWidget);
          if (restored) expect(find.text('Existing'), findsOneWidget);
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox.shrink());
          container.dispose();
          await tester.pump();
        },
      );
    }
  }
}
