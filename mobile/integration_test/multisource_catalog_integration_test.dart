import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:noramusic/data/catalog/catalog_providers.dart';
import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/song_key.dart';

RequestScope _scope(String action) => RequestScope(
  requestId: 'live-$action',
  generation: 1,
  cancellation: CancellationSignal(),
  deadline: DateTime.now().toUtc().add(const Duration(seconds: 15)),
  forceRefresh: true,
);

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  for (final platform in ['kg', 'tx', 'wy', 'mg']) {
    testWidgets('$platform live search, paging, recommendations and details', (
      tester,
    ) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final repository = container.read(musicCatalogRepositoryProvider);
      final source = SourceCode(platform);
      final first = await repository.search(
        SearchRequest(query: 'Adele', source: source),
        scope: _scope('$platform-search-1'),
      );
      expect(first.tracks, isNotEmpty);
      expect(first.tracks.every((t) => t.key.sourceCode == source), isTrue);
      final second = await repository.search(
        SearchRequest(query: 'Adele', source: source, page: 2),
        scope: _scope('$platform-search-2'),
      );
      expect(second.tracks, isNotEmpty);
      expect(
        second.tracks.map((t) => t.key).toList(),
        isNot(first.tracks.map((t) => t.key).toList()),
      );
      if (repository.capabilities(source).trackDetails) {
        final detail = await repository.trackDetails(
          first.tracks.first.key,
          scope: _scope('$platform-detail'),
        );
        expect(detail.key, first.tracks.first.key);
      }
      final recommendations = await repository.recommendedPlaylists(
        CatalogListRequest(source: source, page: PageRequest()),
        scope: _scope('$platform-recommendations'),
      );
      expect(recommendations.items, isNotEmpty);
      final key = CatalogEntityKey(
        source: source,
        remoteId: recommendations.items.first.id,
        kind: CatalogEntityKind.playlist,
      );
      try {
        final playlist = await repository.playlist(
          key,
          scope: _scope('$platform-playlist'),
        );
        expect(playlist.id, key.remoteId);
        final tracks = await repository.playlistTracks(
          key,
          PageRequest(),
          scope: _scope('$platform-tracks'),
        );
        expect(tracks.items, isNotEmpty);
        if (tracks.pageInfo.hasMore) {
          final more = await repository.playlistTracks(
            key,
            PageRequest(page: 2),
            scope: _scope('$platform-tracks-2'),
          );
          expect(more.items, isNotEmpty);
          expect(
            more.items.map((t) => t.key).toList(),
            isNot(tracks.items.map((t) => t.key).toList()),
          );
        }
      } on CatalogException catch (error) {
        // QQ currently rejects anonymous playlist detail access; never fake it.
        if (platform != 'tx' ||
            error.error.code != ErrorCodes.accessRestricted) {
          rethrow;
        }
      }
    });
  }
}
