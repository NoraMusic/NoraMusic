import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/data/catalog/catalog_providers.dart';
import 'package:noramusic/designsystem/glass/glass_bottom_bar.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/domain/repositories/music_catalog_repository.dart';
import 'package:noramusic/features/discover/presentation/discover_feed_sections.dart';
import 'package:noramusic/features/discover/presentation/discover_subpages.dart';
import 'package:noramusic/theme/builtin/nora_dark_theme.dart';

void main() {
  testWidgets('fills a short charts grid, prefetches at 240 dp, and retries', (
    tester,
  ) async {
    const portrait = Size(375, 812);
    const landscape = Size(812, 375);
    const dockHeight = 136.0;
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = portrait;
    addTearDown(tester.view.reset);

    final repository = _PagedCharts();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          musicCatalogRepositoryProvider.overrideWithValue(repository),
        ],
        child: MaterialApp(
          theme: ThemeData(
            brightness: Brightness.dark,
            extensions: [noraDarkTokens],
          ),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(2)),
            child: child!,
          ),
          home: const NoraFloatingDockClearance(
            height: dockHeight,
            child: DiscoverChartsPage(),
          ),
        ),
      ),
    );
    await tester.pump();

    final scroll = tester
        .state<ScrollableState>(find.byType(Scrollable))
        .position;
    final loading = find.text('正在加载...');
    final retry = find.text('加载失败，轻触重试');
    expect(repository.requestedPages, [1]);
    expect(repository.requests.single.pageSize, 12);
    expect(loading, findsNothing);

    repository.completePage(1, count: 3);
    await tester.pump();
    await tester.pump();
    await tester.pump();
    expect(scroll.maxScrollExtent, 0);
    expect(repository.requestedPages, [1, 2]);
    expect(loading, findsOneWidget);

    repository.completePage(2, count: 1);
    await tester.pump();
    await tester.pump();
    expect(repository.requestedPages, [1, 2, 3]);
    expect(scroll.pixels, 0);

    repository.completePage(3, count: 6);
    await tester.pumpAndSettle();
    expect(repository.requestedPages, [1, 2, 3]);
    expect(loading, findsNothing);
    expect(retry, findsNothing);
    expect(find.text('加载更多'), findsNothing);

    final end = scroll.maxScrollExtent;
    scroll.jumpTo(end - 241);
    await tester.pumpAndSettle();
    expect(repository.requestedPages, [1, 2, 3]);

    scroll.jumpTo(end - 240);
    await tester.pump();
    expect(repository.requestedPages, [1, 2, 3, 4]);
    scroll.jumpTo(scroll.maxScrollExtent);
    await tester.pump();
    expect(loading, findsOneWidget);
    expect(repository.requestedPages, [1, 2, 3, 4]);

    repository.failPage(4);
    await tester.pumpAndSettle();
    scroll.jumpTo(scroll.maxScrollExtent);
    await tester.pumpAndSettle();
    expect(repository.requestedPages, [1, 2, 3, 4]);
    expect(loading, findsNothing);
    expect(find.text('榜单 3-6'), findsOneWidget);
    expect(retry.hitTestable(), findsOneWidget);

    await tester.tap(retry);
    await tester.pump();
    expect(repository.requestedPages, [1, 2, 3, 4, 4]);
    expect(retry, findsNothing);
    expect(loading, findsOneWidget);
    repository.completePage(4, count: 2, hasMore: false);
    await tester.pumpAndSettle();

    for (final size in [portrait, landscape]) {
      tester.view.physicalSize = size;
      await tester.pumpAndSettle();
      scroll.jumpTo(scroll.maxScrollExtent);
      await tester.pumpAndSettle();
      final lastCard = find.widgetWithText(DiscoverChartPosterCard, '榜单 4-2');
      expect(
        tester.getRect(lastCard).bottom,
        lessThan(size.height - dockHeight),
      );
      expect(loading, findsNothing);
      expect(retry, findsNothing);
      expect(find.text('加载更多'), findsNothing);
    }
    expect(repository.requestedPages, [1, 2, 3, 4, 4]);
    expect(tester.takeException(), isNull);
  });
}

final class _PagedCharts implements MusicCatalogRepository {
  final requests = <PageRequest>[];
  final _pending = <int, Completer<CatalogPage<Playlist>>>{};
  final _now = DateTime.utc(2026);

  List<int> get requestedPages => [
    for (final request in requests) request.page,
  ];

  @override
  Future<CatalogPage<Playlist>> charts(
    CatalogListRequest request, {
    required RequestScope scope,
  }) {
    requests.add(request.page);
    final pending = Completer<CatalogPage<Playlist>>();
    _pending[request.page.page] = pending;
    return pending.future;
  }

  void completePage(int page, {required int count, bool hasMore = true}) {
    _pending
        .remove(page)!
        .complete(
          CatalogPage(
            items: [
              for (var index = 1; index <= count; index++)
                Playlist(
                  id: 'chart-$page-$index',
                  kind: PlaylistKind.publicRecommendation,
                  title: '榜单 $page-$index',
                  createdAt: _now,
                  updatedAt: _now,
                ),
            ],
            pageInfo: PageInfo(page: page, pageSize: 12, hasMore: hasMore),
            fetchedAt: _now,
          ),
        );
  }

  void failPage(int page) {
    _pending.remove(page)!.completeError(StateError('Network unavailable'));
  }

  @override
  Future<CatalogPage<Track>> playlistTracks(
    CatalogEntityKey key,
    PageRequest page, {
    required RequestScope scope,
  }) async => CatalogPage(
    items: const [],
    pageInfo: PageInfo(
      page: page.page,
      pageSize: page.pageSize,
      hasMore: false,
    ),
    fetchedAt: _now,
  );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
