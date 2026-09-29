import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/data/catalog/catalog_providers.dart';
import 'package:noramusic/data/catalog/platform_registry_impl.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/repositories/music_catalog_repository.dart';
import 'package:noramusic/features/together/application/room_search.dart';

import '../../support/catalog_test_doubles.dart';

class SearchCatalog implements MusicCatalogRepository {
  final calls = <(SearchRequest, RequestScope, Completer<CatalogSearchPage>)>[];
  @override
  CatalogCapabilities capabilities(SourceCode source) => CatalogCapabilities(
    sourceCode: source,
    searchTypes: const {SearchType.track},
  );
  @override
  Future<CatalogSearchPage> search(
    SearchRequest request, {
    required RequestScope scope,
  }) {
    final completer = Completer<CatalogSearchPage>();
    calls.add((request, scope, completer));
    return completer.future;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets(
    '200ms debounce, cancellation and stale results preserve new query',
    (tester) async {
      final catalog = SearchCatalog();
      final container = ProviderContainer(
        overrides: [musicCatalogRepositoryProvider.overrideWithValue(catalog)],
      );
      final subscription = container.listen(roomSearchProvider, (_, _) {});
      final search = container.read(roomSearchProvider.notifier);
      search.search('first', 'kw');
      await tester.pump(const Duration(milliseconds: 199));
      expect(catalog.calls, isEmpty);
      await tester.pump(const Duration(milliseconds: 1));
      expect(catalog.calls.length, 1);
      search.search('second', 'kw');
      expect(catalog.calls.first.$2.cancellation.isCancelled, isTrue);
      await tester.pump(const Duration(milliseconds: 200));
      expect(catalog.calls.length, 2);
      CatalogSearchPage result(String name) => CatalogSearchPage(
        query: name,
        source: catalog.calls.last.$1.source,
        pageInfo: const PageInfo(page: 1, pageSize: 20, hasMore: false),
        tracks: [fakeTrack(remoteSongId: name)],
        fetchedAt: DateTime.now(),
      );
      catalog.calls.last.$3.complete(result('second'));
      await tester.pump();
      catalog.calls.first.$3.complete(result('first'));
      await tester.pump();
      expect(
        container.read(roomSearchProvider).tracks.single.key.remoteSongId,
        'second',
      );
      subscription.close();
      container.dispose();
      await tester.pump();
    },
  );

  testWidgets('aggregate room search accepts tracks from multiple sources', (
    tester,
  ) async {
    final catalog = SearchCatalog();
    final kg = SourceCode('kg');
    final container = ProviderContainer(
      overrides: [
        musicCatalogRepositoryProvider.overrideWithValue(catalog),
        musicPlatformRegistryProvider.overrideWithValue(
          PlatformRegistry([
            RecordingPlatformStrategy(platform: SourceCode.kw),
            RecordingPlatformStrategy(platform: kg),
          ]),
        ),
      ],
    );
    final subscription = container.listen(roomSearchProvider, (_, _) {});
    container.read(roomSearchProvider.notifier).search('song', 'all');
    await tester.pump(const Duration(milliseconds: 200));
    expect(catalog.calls.map((call) => call.$1.source), [SourceCode.kw, kg]);
    for (final call in catalog.calls) {
      call.$3.complete(
        CatalogSearchPage(
          query: 'song',
          source: call.$1.source,
          pageInfo: const PageInfo(page: 1, pageSize: 20, hasMore: false),
          tracks: [fakeTrack(source: call.$1.source, remoteSongId: 'same')],
          fetchedAt: DateTime.now(),
        ),
      );
    }
    await tester.pump();
    expect(container.read(roomSearchProvider).tracks, hasLength(2));
    subscription.close();
    container.dispose();
    await tester.pump();
  });
}
