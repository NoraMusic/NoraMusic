import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/data/catalog/catalog_providers.dart';
import 'package:noramusic/designsystem/skeleton/nora_skeleton.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/playlist_category.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/repositories/music_catalog_repository.dart';
import 'package:noramusic/features/discover/presentation/discover_feed_sections.dart';
import 'package:noramusic/features/discover/presentation/discover_page.dart';
import 'package:noramusic/features/discover/presentation/discover_subpages.dart';
import 'package:noramusic/theme/builtin/nora_dark_theme.dart';
import 'package:noramusic/theme/builtin/nora_light_theme.dart';

void main() {
  final rail = find.byType(DiscoverPlaylistRail);
  final tailSkeleton = find.byWidgetPredicate(
    (widget) => widget is NoraSkeletonGroup && widget.label == '正在预加载推荐歌单',
  );

  testWidgets('prefetches near the end and caps only the home rail', (
    tester,
  ) async {
    final repository = _PagedRecommendations();
    await _pumpDiscover(tester, repository);
    await tester.pumpAndSettle();

    final list = find.descendant(of: rail, matching: find.byType(ListView));
    final scroll = tester.widget<ListView>(list).controller!;
    expect(repository.requestedPages, [1]);
    expect(find.text('加载更多'), findsNothing);
    expect(tailSkeleton, findsNothing);

    final firstPageEnd = scroll.position.maxScrollExtent;
    scroll.jumpTo(firstPageEnd - 200);
    await tester.pump();
    expect(repository.requestedPages, [1]);

    await tester.drag(list, const Offset(-60, 0));
    await tester.pump();
    expect(firstPageEnd - scroll.offset, inExclusiveRange(0, 180));
    expect(repository.requestedPages, [1, 2]);
    await tester.pump();

    scroll.jumpTo(scroll.position.maxScrollExtent);
    await tester.pump(const Duration(milliseconds: 250));
    expect(repository.requestedPages, [1, 2]);
    expect(tailSkeleton, findsOneWidget);
    expect(
      find.descendant(of: tailSkeleton, matching: find.byType(NoraSkeletonBox)),
      findsNWidgets(2),
    );
    expect(
      find.descendant(of: tailSkeleton, matching: find.byType(ShaderMask)),
      findsOneWidget,
    );
    expect(
      tester.getSize(tailSkeleton),
      tester.getSize(find.widgetWithText(DiscoverPlaylistCoverTile, '歌单 1-8')),
    );
    final tailOffset = tester.getTopLeft(tailSkeleton);
    final scrollOffset = scroll.offset;

    repository.completePage(2);
    await tester.pumpAndSettle();
    expect(tailSkeleton, findsNothing);
    expect(scroll.offset, scrollOffset);
    expect(
      tester.getTopLeft(
        find.widgetWithText(DiscoverPlaylistCoverTile, '歌单 2-1'),
      ),
      tailOffset,
    );

    scroll.jumpTo(scroll.position.maxScrollExtent - 120);
    await tester.pump();
    expect(repository.requestedPages, [1, 2, 3]);
    repository.completePage(3);
    await tester.pumpAndSettle();
    scroll.jumpTo(scroll.position.maxScrollExtent);
    await tester.pump();
    expect(repository.requestedPages, [1, 2, 3]);
    expect(tailSkeleton, findsNothing);
    expect(find.text('歌单 3-8'), findsOneWidget);
    expect(find.text('加载更多'), findsNothing);

    await tester.binding.setSurfaceSize(const Size(375, 650));
    await tester.pumpAndSettle();
    await tester.tap(find.text('推荐歌单'));
    await tester.pumpAndSettle();
    expect(find.byType(DiscoverPlaylistsPage), findsOneWidget);
    expect(repository.requestedPages, [1, 2, 3, 1]);
    final fullPageScroll = tester
        .state<ScrollableState>(_verticalScroll)
        .position;
    for (final page in [2, 3, 4]) {
      fullPageScroll.jumpTo(fullPageScroll.maxScrollExtent - 120);
      await tester.pump();
      expect(repository.requestedPages.last, page);
      expect(find.text('加载更多'), findsNothing);
      repository.completePage(page);
      await tester.pumpAndSettle();
    }
    expect(repository.requestedPages, [1, 2, 3, 1, 2, 3, 4]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('refills a short rail after refresh with reduced motion', (
    tester,
  ) async {
    final repository = _PagedRecommendations(firstPageCount: 2);
    await _pumpDiscover(tester, repository, landscape: true);
    await tester.pumpAndSettle();

    expect(repository.requestedPages, [1, 2]);
    await tester.scrollUntilVisible(rail, 120, scrollable: _verticalScroll);
    await tester.pumpAndSettle();
    expect(tester.widget<DiscoverPlaylistRail>(rail).state.loadingMore, isTrue);
    expect(tailSkeleton, findsOneWidget);
    expect(
      find.descendant(of: tailSkeleton, matching: find.byType(ShaderMask)),
      findsNothing,
    );
    final firstTile = find.descendant(of: rail, matching: find.text('歌单 1-1'));
    final firstTileOffset = tester.getTopLeft(firstTile);
    final nextTileOffset = tester.getTopLeft(tailSkeleton);

    repository.failPage(2);
    await tester.pumpAndSettle();
    expect(tailSkeleton, findsNothing);
    expect(repository.requestedPages, [1, 2]);
    expect(tester.getTopLeft(firstTile), firstTileOffset);

    await tester
        .widget<RefreshIndicator>(find.byType(RefreshIndicator))
        .onRefresh();
    await tester.pumpAndSettle();
    expect(repository.requestedPages, [1, 2, 1, 2]);
    expect(tailSkeleton, findsOneWidget);

    repository.completePage(2, hasMore: false);
    await tester.pumpAndSettle();
    expect(tailSkeleton, findsNothing);
    expect(repository.requestedPages, [1, 2, 1, 2]);
    expect(tester.getTopLeft(firstTile), firstTileOffset);
    expect(
      tester.getTopLeft(
        find.widgetWithText(DiscoverPlaylistCoverTile, '歌单 2-1'),
      ),
      nextTileOffset,
    );
    expect(tester.takeException(), isNull);
  });
}

Finder get _verticalScroll => find.byWidgetPredicate(
  (widget) =>
      widget is Scrollable && widget.axisDirection == AxisDirection.down,
);

Future<void> _pumpDiscover(
  WidgetTester tester,
  _PagedRecommendations repository, {
  bool landscape = false,
}) async {
  await tester.binding.setSurfaceSize(
    landscape ? const Size(812, 375) : const Size(375, 812),
  );
  addTearDown(() => tester.binding.setSurfaceSize(null));
  final router = GoRouter(
    initialLocation: '/discover',
    routes: [
      GoRoute(
        path: '/discover',
        builder: (_, _) => const DiscoverPage(),
        routes: [
          GoRoute(
            path: 'playlists',
            builder: (_, _) => const DiscoverPlaylistsPage(),
          ),
        ],
      ),
    ],
  );
  addTearDown(router.dispose);
  final tokens = landscape ? noraDarkTokens : noraLightTokens;
  await tester.pumpWidget(
    ProviderScope(
      overrides: [musicCatalogRepositoryProvider.overrideWithValue(repository)],
      child: MaterialApp.router(
        routerConfig: router,
        theme: ThemeData(brightness: tokens.brightness, extensions: [tokens]),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            disableAnimations: landscape,
            textScaler: TextScaler.linear(landscape ? 2.0 : 1.2),
          ),
          child: child!,
        ),
      ),
    ),
  );
}

final class _PagedRecommendations implements MusicCatalogRepository {
  _PagedRecommendations({this.firstPageCount = 8});

  final int firstPageCount;
  final requestedPages = <int>[];
  final _pending = <int, Completer<CatalogPage<Playlist>>>{};
  final _now = DateTime.utc(2026);

  @override
  Future<CatalogPage<Playlist>> recommendedPlaylists(
    CatalogListRequest request, {
    required RequestScope scope,
  }) async {
    final page = request.page.page;
    requestedPages.add(page);
    if (page == 1) return _page(page, firstPageCount, hasMore: true);
    final pending = Completer<CatalogPage<Playlist>>();
    _pending[page] = pending;
    return pending.future;
  }

  void completePage(int page, {bool hasMore = true}) {
    _pending.remove(page)!.complete(_page(page, 8, hasMore: hasMore));
  }

  void failPage(int page) {
    _pending.remove(page)!.completeError(StateError('Network unavailable'));
  }

  CatalogPage<Playlist> _page(int page, int count, {required bool hasMore}) =>
      CatalogPage(
        items: [
          for (var i = 1; i <= count; i++)
            Playlist(
              id: '$page-$i',
              kind: PlaylistKind.publicRecommendation,
              title: '歌单 $page-$i',
              createdAt: _now,
              updatedAt: _now,
            ),
        ],
        pageInfo: PageInfo(page: page, pageSize: 8, hasMore: hasMore),
        fetchedAt: _now,
      );

  @override
  Future<CatalogPage<Playlist>> charts(
    CatalogListRequest request, {
    required RequestScope scope,
  }) async => _page(1, 0, hasMore: false);

  @override
  Future<List<PlaylistCategory>> playlistCategories(
    SourceCode source, {
    required RequestScope scope,
  }) async => const [];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
