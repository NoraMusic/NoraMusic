import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/data/catalog/catalog_providers.dart';
import 'package:noramusic/designsystem/nora_theme.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/cover_resource.dart';
import 'package:noramusic/domain/models/playlist_category.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/domain/repositories/music_catalog_repository.dart';
import 'package:noramusic/features/catalog/application/catalog_feed.dart';
import 'package:noramusic/features/discover/presentation/discover_page.dart';
import 'package:noramusic/features/search/presentation/search_page.dart';

import '../../mobile/test/support/catalog_test_doubles.dart';

class _Repository implements MusicCatalogRepository {
  final searches = <(SearchRequest, RequestScope)>[];
  final previews = <String>[];
  final previewScopes = <RequestScope>[];
  final covers = <RequestScope>[];
  Future<CatalogSearchPage> Function(SearchRequest, RequestScope)? searchResult;

  @override
  CatalogCapabilities capabilities(SourceCode source) => CatalogCapabilities(
    sourceCode: source,
    searchTypes: const {SearchType.track},
    cover: true,
  );

  @override
  Future<CatalogSearchPage> search(
    SearchRequest request, {
    required RequestScope scope,
  }) {
    searches.add((request, scope));
    return searchResult?.call(request, scope) ??
        Future.value(_searchPage(request.query));
  }

  @override
  Future<List<PlaylistCategory>> playlistCategories(
    SourceCode source, {
    required RequestScope scope,
  }) async => [];

  @override
  Future<CatalogPage<Playlist>> recommendedPlaylists(
    CatalogListRequest request, {
    required RequestScope scope,
  }) async => CatalogPage(
    items: [for (var i = 0; i < 4; i++) fakePlaylist(id: 'p$i')],
    pageInfo: PageInfo(page: 1, pageSize: 8, hasMore: false),
    fetchedAt: DateTime.now().toUtc(),
  );

  @override
  Future<CatalogPage<Playlist>> charts(
    CatalogListRequest request, {
    required RequestScope scope,
  }) async => CatalogPage(
    items: [for (var i = 0; i < 3; i++) fakePlaylist(id: 'chart$i')],
    pageInfo: PageInfo(page: 1, pageSize: 3, hasMore: false),
    fetchedAt: DateTime.now().toUtc(),
  );

  @override
  Future<CatalogPage<Track>> playlistTracks(
    CatalogEntityKey key,
    PageRequest page, {
    required RequestScope scope,
  }) async {
    previews.add(key.remoteId);
    previewScopes.add(scope);
    return CatalogPage(
      items: [
        for (var i = 0; i < 3; i++)
          fakeTrack(remoteSongId: '${key.remoteId}-$i'),
      ],
      pageInfo: PageInfo(page: 1, pageSize: 3, hasMore: false),
      fetchedAt: DateTime.now().toUtc(),
    );
  }

  @override
  Future<CoverResource?> cover(
    Track track, {
    required RequestScope scope,
  }) async {
    covers.add(scope);
    return null;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

CatalogSearchPage _searchPage(String query) => CatalogSearchPage(
  query: query,
  source: SourceCode.kw,
  pageInfo: PageInfo(page: 1, pageSize: 20, hasMore: false),
  fetchedAt: DateTime.now().toUtc(),
);

Future<void> _settle(WidgetTester tester) async {
  // The page backdrop animates continuously.
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

void main() {
  late _Repository repository;
  late ProviderContainer container;
  setUp(() {
    repository = _Repository();
    container = ProviderContainer(
      overrides: [musicCatalogRepositoryProvider.overrideWithValue(repository)],
    );
  });
  tearDown(() => container.dispose());

  Future<void> show(WidgetTester tester, Widget child) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(theme: NoraTheme.light, home: child),
      ),
    );
    await _settle(tester);
  }

  testWidgets('typing waits 200ms, cancels old search and drops late results', (
    tester,
  ) async {
    final old = Completer<CatalogSearchPage>();
    repository.searchResult = (request, _) => request.query == 'first'
        ? old.future
        : Future.value(_searchPage(request.query));
    await show(tester, const SearchPage(initialSource: 'kw'));
    await tester.enterText(find.byType(TextField), 'f');
    await tester.pump(const Duration(milliseconds: 150));
    await tester.enterText(find.byType(TextField), 'first');
    await tester.pump(const Duration(milliseconds: 199));
    expect(repository.searches, isEmpty);
    await tester.pump(const Duration(milliseconds: 1));
    await tester.pump();
    expect(repository.searches.single.$1.query, 'first');
    final firstScope = repository.searches.single.$2;
    await tester.enterText(find.byType(TextField), 'second');
    await tester.pump();
    await tester.pump();
    expect(firstScope.isCancelled, isTrue);
    await tester.pump(const Duration(milliseconds: 200));
    await _settle(tester);
    old.complete(_searchPage('first'));
    await _settle(tester);
    expect(repository.searches.map((e) => e.$1.query), ['first', 'second']);
    expect(
      container
          .read(
            catalogFeedProvider(searchQuery('kw', 'second', SearchType.track)),
          )
          .error,
      isNull,
    );
  });

  testWidgets('submit is immediate; clearing or leaving cancels debounce', (
    tester,
  ) async {
    await show(tester, const SearchPage(initialSource: 'kw'));
    await tester.enterText(find.byType(TextField), 'submit');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await _settle(tester);
    expect(repository.searches.map((e) => e.$1.query), ['submit']);
    await tester.enterText(find.byType(TextField), 'discard');
    await tester.pump(const Duration(milliseconds: 100));
    await tester.enterText(find.byType(TextField), '');
    await tester.pump(const Duration(milliseconds: 300));
    expect(repository.searches, hasLength(1));
    await tester.enterText(find.byType(TextField), 'leave');
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 300));
    expect(repository.searches, hasLength(1));
  });

  testWidgets('IME composition does not issue intermediate searches', (
    tester,
  ) async {
    await show(tester, const SearchPage(initialSource: 'kw'));
    await tester.showKeyboard(find.byType(TextField));
    tester.testTextInput.updateEditingValue(
      const TextEditingValue(
        text: 'pin',
        selection: TextSelection.collapsed(offset: 3),
        composing: TextRange(start: 0, end: 3),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(repository.searches, isEmpty);
    tester.testTextInput.updateEditingValue(
      const TextEditingValue(
        text: 'pin',
        selection: TextSelection.collapsed(offset: 3),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));
    await _settle(tester);
    expect(repository.searches.single.$1.query, 'pin');
  });

  testWidgets(
    'offscreen previews do not fetch; visible covers use metadata priority',
    (tester) async {
      await show(tester, const DiscoverPage());
      expect(repository.previews, isEmpty);
      expect(repository.covers, isEmpty);
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -300));
      await _settle(tester);
      expect(repository.previews, contains('chart0'));
      expect(repository.previews.length, lessThan(3));
      final loaded = repository.previews.toSet();
      expect(
        repository.previewScopes.every((scope) => !scope.forceRefresh),
        isTrue,
      );
      container.invalidate(chartPreviewProvider);
      await _settle(tester);
      expect(repository.previews.toSet(), loaded);
      expect(repository.previewScopes.last.forceRefresh, isTrue);
      expect(repository.covers, isNotEmpty);
      expect(
        repository.covers.every(
          (scope) => scope.priority == RequestPriority.metadata,
        ),
        isTrue,
      );
      expect(tester.takeException(), isNull);
    },
  );
}
