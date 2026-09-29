import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/designsystem/nora_theme.dart';
import 'package:noramusic/designsystem/track_row.dart';
import 'package:noramusic/domain/models/cover_resource.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/features/catalog/application/catalog_feed.dart';
import 'package:noramusic/features/library/presentation/library_page.dart';
import 'package:noramusic/infrastructure/network/catalog_network_image.dart';
import 'package:noramusic/infrastructure/persistence/app_database.dart';
import 'package:noramusic/infrastructure/persistence/persistence_providers.dart';

import '../../mobile/test/support/catalog_test_doubles.dart';

void main() {
  Future<void> mount(
    WidgetTester tester,
    ProviderContainer container,
    List<Track> tracks,
  ) async {
    final library = container.read(libraryProvider.notifier);
    library.createPlaylist('Imported');
    final id = library.playlists.single.id;
    for (final track in tracks) {
      library.addTrack(id, track);
    }
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: NoraTheme.light,
          home: LibraryPlaylistDetailPage(playlistId: id),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  testWidgets(
    'imported songs fill missing artwork only as rows become visible',
    (tester) async {
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);
      final requested = <Track>[];
      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          catalogTrackCoverProvider.overrideWith((ref, track) async {
            requested.add(track);
            return CoverResource(
              sourceCode: track.key.sourceCode,
              remoteId: track.key.remoteSongId,
              uri: Uri.parse(
                'https://images.example.org/${track.key.remoteSongId}.jpg',
              ),
              fetchedAt: testNow,
              expiresAt: testNow.add(const Duration(hours: 1)),
              cacheKey: 'test-${track.key}',
            );
          }),
        ],
      );
      addTearDown(container.dispose);
      final tracks = List.generate(
        80,
        (i) => fakeTrack(remoteSongId: '$i', title: 'Song $i'),
      );
      await mount(tester, container, tracks);
      expect(requested, isNotEmpty);
      expect(requested.length, lessThan(tracks.length));
      expect(requested, isNot(contains(tracks.last)));
      final first = tester.widget<TrackRow>(
        find.widgetWithText(TrackRow, 'Song 0'),
      );
      expect((first.cover as CatalogNetworkImage).uri.path, '/0.jpg');
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    },
  );

  testWidgets('existing song artwork does not start a supplemental lookup', (
    tester,
  ) async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    final requested = <Track>[];
    final container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        catalogTrackCoverProvider.overrideWith((ref, track) async {
          requested.add(track);
          return null;
        }),
      ],
    );
    addTearDown(container.dispose);
    final original = fakeTrack();
    final track = Track(
      key: original.key,
      title: original.title,
      artists: original.artists,
      sourceLabel: original.sourceLabel,
      coverUrl: Uri.parse('https://images.example.org/album.jpg'),
      createdAt: testNow,
      updatedAt: testNow,
    );
    await mount(tester, container, [track]);
    expect(requested, isEmpty);
    final row = tester.widget<TrackRow>(find.byType(TrackRow));
    expect((row.cover as CatalogNetworkImage).uri, track.coverUrl);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
}
