import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/data/catalog/catalog_providers.dart';
import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/playlist_category.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/repositories/music_catalog_repository.dart';
import 'package:noramusic/domain/repositories/platform_cache_repository.dart';
import 'package:noramusic/domain/services/music_platform_registry.dart';
import 'package:noramusic/domain/services/platform_request_scheduler.dart';
import 'package:noramusic/features/catalog/application/catalog_feed.dart';
import 'package:noramusic/features/catalog/application/catalog_playlist_categories.dart';
import 'package:noramusic/features/discover/presentation/discover_notifier.dart';
import 'package:noramusic/features/discover/presentation/discover_subpages.dart';
import 'package:noramusic/features/settings/application/cache_storage.dart';
import 'package:noramusic/infrastructure/network/catalog_network_providers.dart';
import 'package:noramusic/theme/builtin/nora_dark_theme.dart';

final _kugou = SourceCode('kg');
final _netease = SourceCode('wy');

void main() {
  test(
    'a failed platform can rejoin without skipping or repeating pages',
    () async {
      var qishuiAttempts = 0;
      final repository = _Catalog(
        recommendations: (request) {
          final position = request.page;
          switch (request.source) {
            case SourceCode.kw:
              return position.page == 1
                  ? _page(request, ['same'], nextCursor: 'kw-next')
                  : _page(request, ['kw-2']);
            case SourceCode.qs:
              if (qishuiAttempts++ == 0) {
                throw requestFailure(ErrorCodes.catalogUnavailable);
              }
              return _page(request, ['qs-1']);
            default:
              return _page(request, [
                'same',
                for (var i = 2; i <= 12; i++) 'kg-$i',
              ]);
          }
        },
      );
      final container = _container(repository, [
        SourceCode.kw,
        _kugou,
        SourceCode.qs,
        SourceCode.demo,
      ]);
      final provider = catalogFeedProvider(
        recommendationsQuery('all', CatalogSort.hot),
      );
      final feed = container.listen(provider, (_, _) {});
      final controller = container.read(provider.notifier);
      await controller.refresh();

      expect(feed.read().playlists.length, 8);
      expect(feed.read().playlists.take(2).map((item) => item.id), [
        'same',
        'same',
      ]);
      expect(feed.read().playlists.take(2).map((item) => item.sourceCode), [
        SourceCode.kw,
        _kugou,
      ]);
      expect(feed.read().error, isNull);
      expect(feed.read().warnings, isNotEmpty);

      await controller.loadMore();

      expect(
        feed.read().playlists.map((item) => item.id),
        containsAll(['kw-2', 'kg-12', 'qs-1']),
      );
      expect(feed.read().playlists.length, 15);
      expect(feed.read().pageInfo?.hasMore, isFalse);
      expect(
        repository.requests.map(
          (request) => (request.source, request.page.page, request.page.cursor),
        ),
        [
          (SourceCode.kw, 1, null),
          (_kugou, 1, null),
          (SourceCode.qs, 1, null),
          (SourceCode.kw, 2, 'kw-next'),
          (SourceCode.qs, 1, null),
        ],
      );
    },
  );

  testWidgets(
    'an aggregate category uses its own ID on each supporting platform',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(330, 720);
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final repository = _Catalog(
        categories: {
          SourceCode.kw: const [PlaylistCategory(id: 'kw/7', name: '流行')],
          SourceCode.qs: const [
            PlaylistCategory(id: '14', name: ' 流行 ', hot: true),
          ],
          _netease: const [PlaylistCategory(id: '流行', name: '流行')],
        },
      );
      final container = _container(repository, [
        SourceCode.kw,
        _netease,
        _kugou, // This platform fails to load categories.
        SourceCode.qs,
      ]);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: const NoraDarkTheme().build(),
            home: const DiscoverPlaylistsPage(
              initialCategory: '流行',
              initialCategorySource: 'all',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final categories = container
          .read(playlistCategoriesProvider('all'))
          .requireValue;
      expect(categories.single.id, '流行');
      expect(categories.single.hot, isTrue);
      expect(find.text('流行'), findsOneWidget);
      for (final platform in ['酷我', '网易', '汽水']) {
        expect(find.text(platform), findsOneWidget);
      }
      expect(
        {
          for (final request in repository.requests)
            request.source: request.category,
        },
        {SourceCode.kw: 'kw/7', _netease: '流行', SourceCode.qs: '14'},
      );

      repository.requests.clear();
      await tester.tap(find.text('最新'));
      await tester.pumpAndSettle();
      expect(find.text('汽水'), findsNothing);
      expect(find.text('酷我'), findsOneWidget);
      expect(find.text('网易'), findsOneWidget);
      expect(repository.requests.map((request) => request.sort).toSet(), {
        CatalogSort.newItems,
      });
    },
  );

  testWidgets('a previously viewed category reuses its fallback cover', (
    tester,
  ) async {
    final coverUrl = Uri.https('covers.example.com', '/pop.jpg');
    var attempts = 0;
    final repository = _Catalog(
      recommendations: (request) => attempts++ == 0
          ? _page(request, [])
          : _page(request, ['pop'], coverUrl: coverUrl),
    );
    final container = _container(repository, [SourceCode.kw, SourceCode.qs]);

    CategoryCoverQuery query() => CategoryCoverQuery(
      PlaylistCategory(
        id: 'pop',
        name: '流行',
        sourceIds: {SourceCode.kw: 'kw/7', SourceCode.qs: '14'},
      ),
    );

    try {
      final first = container.listen(categoryCoverProvider(query()), (_, _) {});
      await tester.pump();
      expect(first.read().value?.url, coverUrl);
      expect(repository.requests, hasLength(2));

      first.close();
      await tester.pump(const Duration(seconds: 1));

      final reopened = container.listen(
        categoryCoverProvider(query()),
        (_, _) {},
      );
      expect(reopened.read().value?.url, coverUrl);
      await tester.pump();
      expect(repository.requests, hasLength(2));

      reopened.close();
      await tester.pump(const Duration(minutes: 15));
      await tester.pump();

      final expired = container.listen(
        categoryCoverProvider(query()),
        (_, _) {},
      );
      expect(expired.read().isLoading, isTrue);
      await tester.pump();
      expect(expired.read().value?.url, coverUrl);
      expect(repository.requests, hasLength(3));
    } finally {
      container.dispose();
    }
  });

  testWidgets('clearing the directory cache drops the selected cover', (
    tester,
  ) async {
    final original = Uri.https('covers.example.com', '/original.jpg');
    final replacement = Uri.https('covers.example.com', '/new.jpg');
    Uri? availableCover = original;
    final repository = _Catalog(
      recommendations: (request) =>
          _page(request, ['pop'], coverUrl: availableCover),
    );
    final container = ProviderContainer(
      overrides: [
        musicCatalogRepositoryProvider.overrideWithValue(repository),
        platformCacheRepositoryProvider.overrideWithValue(_ClearableCache()),
      ],
    );
    final cover = categoryCoverProvider(
      CategoryCoverQuery(
        PlaylistCategory(
          id: '14',
          name: '流行',
          sourceIds: {SourceCode.qs: '14'},
        ),
      ),
    );

    try {
      final first = container.listen(cover, (_, _) {});
      await tester.pump();
      expect(first.read().requireValue?.url, original);
      first.close();
      await tester.pump();

      availableCover = null;
      final maintenance = container.listen(cacheMaintenanceProvider, (_, _) {});
      await container.read(cacheMaintenanceProvider.notifier).clear();
      expect(maintenance.read().hasError, isFalse);
      final missing = container.listen(cover, (_, _) {});
      await tester.pump();
      expect(missing.read().requireValue, isNull);
      missing.close();
      await tester.pump(Duration.zero);

      availableCover = replacement;
      final recovered = container.listen(cover, (_, _) {});
      await tester.pump();
      expect(recovered.read().requireValue?.url, replacement);
    } finally {
      container.dispose();
    }
  });

  test(
    'aggregate chart preview fetches only chart providers and keeps their IDs',
    () async {
      final repository = _Catalog(noCharts: {_netease});
      final container = _container(repository, [
        SourceCode.kw,
        _netease,
        SourceCode.qs,
        SourceCode.demo,
      ]);
      final provider = catalogFeedProvider(chartsQuery('all'));
      final feed = container.listen(provider, (_, _) {});
      await container.read(provider.notifier).refresh();
      expect(repository.requests, isEmpty);
      expect(feed.read().playlists.map((item) => (item.sourceCode, item.id)), [
        (SourceCode.kw, 'chart-1'),
        (SourceCode.qs, 'chart-1'),
      ]);
    },
  );
}

ProviderContainer _container(_Catalog repository, List<SourceCode> sources) {
  final container = ProviderContainer(
    overrides: [
      musicCatalogRepositoryProvider.overrideWithValue(repository),
      musicPlatformRegistryProvider.overrideWithValue(_Registry(sources)),
      discoverSourceProvider.overrideWith(_AggregateSource.new),
    ],
  );
  addTearDown(container.dispose);
  return container;
}

CatalogPage<Playlist> _page(
  CatalogListRequest request,
  List<String> ids, {
  String? nextCursor,
  Uri? coverUrl,
}) {
  final time = DateTime.utc(2020);
  return CatalogPage(
    items: [
      for (final id in ids)
        Playlist(
          id: id,
          kind: PlaylistKind.publicRecommendation,
          title: id,
          coverUrl: coverUrl,
          createdAt: time,
          updatedAt: time,
        ),
    ],
    pageInfo: PageInfo(
      page: request.page.page,
      pageSize: request.page.pageSize,
      hasMore: nextCursor != null,
      nextCursor: nextCursor,
    ),
    fetchedAt: time,
  );
}

class _Catalog implements MusicCatalogRepository {
  _Catalog({
    this.recommendations,
    this.categories = const {},
    this.noCharts = const {},
  });

  final CatalogPage<Playlist> Function(CatalogListRequest)? recommendations;
  final Map<SourceCode, List<PlaylistCategory>> categories;
  final Set<SourceCode> noCharts;
  final requests = <CatalogListRequest>[];

  @override
  CatalogCapabilities capabilities(SourceCode source) => CatalogCapabilities(
    sourceCode: source,
    recommendedPlaylists: true,
    charts: !noCharts.contains(source),
  );

  @override
  Future<CatalogPage<Playlist>> recommendedPlaylists(
    CatalogListRequest request, {
    required RequestScope scope,
  }) async {
    requests.add(request);
    return recommendations?.call(request) ?? _page(request, ['1']);
  }

  @override
  Future<List<PlaylistCategory>> playlistCategories(
    SourceCode source, {
    required RequestScope scope,
  }) async =>
      categories[source] ??
      (throw requestFailure(ErrorCodes.catalogUnavailable));

  @override
  Future<CatalogPage<Playlist>> charts(
    CatalogListRequest request, {
    required RequestScope scope,
  }) async => _page(request, ['chart-1']);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _AggregateSource extends DiscoverSourceNotifier {
  @override
  String build() => 'all';
}

class _ClearableCache implements PlatformCacheRepository {
  @override
  Future<void> clear(RequestScope scope) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Registry implements MusicPlatformRegistry {
  _Registry(this.registeredSources);

  @override
  final List<SourceCode> registeredSources;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
