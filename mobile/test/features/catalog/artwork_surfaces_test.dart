import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/designsystem/cover_image.dart';
import 'package:noramusic/theme/app_theme.dart';
import 'package:noramusic/theme/builtin/nora_light_theme.dart';
import 'package:noramusic/designsystem/track_row.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/features/catalog/application/catalog_artwork.dart';
import 'package:noramusic/features/catalog/presentation/catalog_widgets.dart';
import 'package:noramusic/features/library/application/listening_history.dart';
import 'package:noramusic/features/library/presentation/library_page.dart';
import 'package:noramusic/features/player/presentation/global_player_bar.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';
import 'package:noramusic/features/player/presentation/player_page.dart';
import 'package:noramusic/features/shared/presentation/page_state.dart';
import 'package:noramusic/infrastructure/network/catalog_network_image.dart';
import 'package:noramusic/infrastructure/network/catalog_network_providers.dart';

import '../../support/artwork_cache.dart';
import '../../support/catalog_test_doubles.dart';

class _Player extends PlayerNotifier {
  _Player(this.tracks);
  final List<Track> tracks;
  @override
  PlayerState build() => PlayerState(
    catalogTrack: tracks.first,
    recentTracks: tracks,
    favorites: {for (final track in tracks) track.key.toString()},
    favoriteCatalogTracks: {
      for (final track in tracks) track.key.toString(): track,
    },
  );
}

class _History extends ListeningHistoryNotifier {
  @override
  List<ListeningEntry> build() => [];
}

class _Library extends LibraryNotifier {
  _Library(this.tracks);
  final List<Track> tracks;
  @override
  PageState<void> build() => const PageContent(null);
  @override
  LibraryPlaylist? byId(String id) => LibraryPlaylist(
    id: id,
    title: 'Imported fixture',
    platform: 'wy',
    tracks: tracks,
    coverUrl: Uri.parse('http://p1.music.126.net/playlist.jpg'),
  );
}

void main() {
  final tracks = [
    for (final source in ['wy', 'kw', 'kg', 'tx', 'mg'])
      fakeTrack(source: SourceCode(source)),
  ];
  Uri cover(Track track) => Uri.parse(
    'https://img.test/${track.key.sourceCode.value}/${track.key.remoteSongId}.jpg',
  );

  for (final surface in ['catalog', 'favorites', 'recent', 'imported']) {
    testWidgets('$surface uses shared resolved artwork for all five sources', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(430, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final requested = <SongKey>{};
      final container = ProviderContainer(
        overrides: [
          platformCacheRepositoryProvider.overrideWithValue(TestArtworkCache()),
          catalogArtworkProvider.overrideWith((ref, request) {
            requested.add(request.track.key);
            return cover(request.track);
          }),
          playerProvider.overrideWith(() => _Player(tracks)),
          libraryProvider.overrideWith(() => _Library(tracks)),
          listeningHistoryProvider.overrideWith(_History.new),
        ],
      );
      addTearDown(container.dispose);
      final page = switch (surface) {
        'catalog' => Scaffold(
          body: Column(
            children: [
              for (final track in tracks) CatalogTrackRow(track: track),
            ],
          ),
        ),
        'favorites' => const FavoritesPage(),
        'recent' => const RecentPage(),
        _ => const LibraryPlaylistDetailPage(playlistId: 'fixture'),
      };
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(theme: buildThemeData(noraLightTokens), home: page),
        ),
      );
      await tester.pump();
      final rows = tester.widgetList<TrackRow>(find.byType(TrackRow)).toList();
      expect(rows, hasLength(5));
      expect(requested, tracks.map((track) => track.key).toSet());
      for (var i = 0; i < tracks.length; i++) {
        final image = rows[i].cover! as CatalogNetworkImage;
        expect(image.uri, cover(tracks[i]));
        expect(image.platform, tracks[i].key.sourceCode.value);
      }
      if (surface == 'imported') {
        final header = tester
            .widgetList<CoverImage>(find.byType(CoverImage))
            .firstWhere((widget) => widget.size == 92);
        expect(
          (header.image as CatalogNetworkImage).uri.toString(),
          'https://p1.music.126.net/playlist.jpg',
        );
      }
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });
  }

  for (final track in tracks) {
    for (final mini in [false, true]) {
      testWidgets(
        '${track.key.sourceCode} missing cover resolves in player mini=$mini',
        (tester) async {
          await tester.binding.setSurfaceSize(const Size(400, 900));
          addTearDown(() => tester.binding.setSurfaceSize(null));
          final container = ProviderContainer(
            overrides: [
              platformCacheRepositoryProvider.overrideWithValue(
                TestArtworkCache(),
              ),
              catalogArtworkProvider.overrideWith(
                (ref, request) => cover(request.track),
              ),
              playerProvider.overrideWith(() => _Player([track])),
            ],
          );
          addTearDown(container.dispose);
          await tester.pumpWidget(
            UncontrolledProviderScope(
              container: container,
              child: MaterialApp(
                theme: buildThemeData(noraLightTokens),
                home: mini
                    ? const Scaffold(body: GlobalPlayerBar())
                    : const PlayerPage(),
              ),
            ),
          );
          await tester.pump();
          final artwork = tester
              .widget<CoverImage>(find.byType(CoverImage))
              .image!;
          expect(artwork, isA<CatalogNetworkImage>());
          expect((artwork as CatalogNetworkImage).uri, cover(track));
          expect(artwork.platform, track.key.sourceCode.value);
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pump();
        },
      );
    }
  }
}
