import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/data/catalog/catalog_providers.dart';
import 'package:noramusic/designsystem/nora_theme.dart';
import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/domain/repositories/music_catalog_repository.dart';
import 'package:noramusic/features/catalog/application/catalog_feed.dart';
import 'package:noramusic/features/playlist/presentation/playlist_detail_page.dart';

import '../../support/catalog_test_doubles.dart';

class _Repository implements MusicCatalogRepository {
  final calls = <PageRequest>[];
  final scopes = <RequestScope>[];
  Future<CatalogPage<Track>> Function(PageRequest)? respond;

  @override
  Future<Playlist> playlist(
    CatalogEntityKey key, {
    required RequestScope scope,
  }) async => fakePlaylist(id: key.remoteId);

  @override
  Future<CatalogPage<Track>> playlistTracks(
    CatalogEntityKey key,
    PageRequest page, {
    required RequestScope scope,
  }) async {
    calls.add(page);
    scopes.add(scope);
    return respond?.call(page) ?? _page(page.page);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

CatalogPage<Track> _page(int page, {int total = 42, bool empty = false}) {
  final start = (page - 1) * 20;
  final count = (total - start).clamp(0, 20);
  return CatalogPage(
    items: empty
        ? []
        : List.generate(
            count,
            (i) => fakeTrack(
              remoteSongId: '${start + i}',
              title: 'Track ${start + i}',
            ),
          ),
    pageInfo: PageInfo(
      page: page,
      pageSize: 20,
      total: total,
      hasMore: page * 20 < total,
      providerRawCount: empty ? 0 : count,
      providerPageFingerprint: 'page-$page',
    ),
    fetchedAt: DateTime.now().toUtc(),
  );
}

void main() {
  Future<void> pump(WidgetTester tester) async {
    // AmbientBlobs repeats forever; advance frames without waiting for idle.
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
  }

  Future<ProviderContainer> mount(
    WidgetTester tester,
    _Repository repository, {
    String id = 'kw:700',
  }) async {
    final container = ProviderContainer(
      overrides: [
        musicCatalogRepositoryProvider.overrideWithValue(repository),
        catalogTrackCoverProvider.overrideWith((ref, track) async => null),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: NoraTheme.dark,
          home: PlaylistDetailPage(playlistId: id),
        ),
      ),
    );
    await pump(tester);
    return container;
  }

  Future<void> bottom(WidgetTester tester) async {
    final scrollable = tester.state<ScrollableState>(
      find.byType(Scrollable).first,
    );
    scrollable.position.jumpTo(scrollable.position.maxScrollExtent);
    await pump(tester);
  }

  testWidgets('scroll loads successive pages and displays the provider total', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final repository = _Repository();
    final container = await mount(tester, repository);
    final provider = catalogFeedProvider(playlistQuery('kw:700'));
    expect(repository.calls.map((p) => p.page), [1]);
    expect(find.text('已加载 20 首，共 42 首'), findsOneWidget);
    await bottom(tester);
    expect(repository.calls.map((p) => p.page), [1, 2]);
    expect(container.read(provider).tracks, hasLength(40));
    await bottom(tester);
    expect(repository.calls.map((p) => p.page), [1, 2, 3]);
    expect(container.read(provider).tracks, hasLength(42));
    expect(container.read(provider).pageInfo!.hasMore, isFalse);
    await bottom(tester);
    expect(repository.calls, hasLength(3));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    container.dispose();
  });

  testWidgets(
    'failed append keeps tracks and only explicit retry reloads its page',
    (tester) async {
      final repository = _Repository();
      var failed = false;
      repository.respond = (page) async {
        if (page.page == 2 && !failed) {
          failed = true;
          throw const CatalogException(
            AppError(
              code: ErrorCodes.catalogUnavailable,
              message: 'offline',
              kind: AppErrorKind.network,
              retryable: true,
            ),
          );
        }
        return _page(page.page);
      };
      final container = await mount(tester, repository);
      final provider = catalogFeedProvider(playlistQuery('kw:700'));
      await bottom(tester);
      expect(container.read(provider).tracks, hasLength(20));
      expect(find.text('offline'), findsOneWidget);
      await bottom(tester);
      expect(repository.calls.map((p) => p.page), [1, 2]);
      await tester.ensureVisible(find.text('重试'));
      await tester.tap(find.text('重试'));
      await pump(tester);
      expect(repository.calls.map((p) => p.page), [1, 2, 2]);
      expect(container.read(provider).tracks, hasLength(40));
      expect(container.read(provider).error, isNull);
      await tester.pumpWidget(const SizedBox());
      container.dispose();
    },
  );

  testWidgets(
    'a tall viewport fills itself without requiring a scroll gesture',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1000, 3000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final repository = _Repository();
      repository.respond = (page) async => _page(page.page, total: 21);
      final container = await mount(tester, repository);
      expect(repository.calls.map((p) => p.page), [1, 2]);
      expect(find.text('已加载 21 首，共 21 首'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      container.dispose();
    },
  );

  testWidgets(
    'disposing the detail cancels append and ignores its late reply',
    (tester) async {
      final repository = _Repository();
      final pending = Completer<CatalogPage<Track>>();
      repository.respond = (page) async =>
          page.page == 1 ? _page(1) : pending.future;
      final container = await mount(tester, repository);
      final scrollable = tester.state<ScrollableState>(
        find.byType(Scrollable).first,
      );
      scrollable.position.jumpTo(scrollable.position.maxScrollExtent);
      await tester.pump();
      await tester.pump();
      expect(repository.calls, hasLength(2));
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const SizedBox(),
        ),
      );
      await pump(tester);
      expect(repository.scopes.last.cancellation.isCancelled, isTrue);
      pending.complete(_page(2));
      await pump(tester);
      expect(tester.takeException(), isNull);
      container.dispose();
    },
  );

  testWidgets(
    'unexpected empty page stops auto loading instead of skipping songs',
    (tester) async {
      final repository = _Repository();
      repository.respond = (page) async =>
          _page(page.page, empty: page.page == 2);
      final container = await mount(tester, repository);
      final provider = catalogFeedProvider(playlistQuery('kw:700'));
      await bottom(tester);
      expect(
        container.read(provider).error!.code,
        ErrorCodes.paginationStalled,
      );
      expect(container.read(provider).pageInfo!.page, 1);
      expect(container.read(provider).tracks, hasLength(20));
      await bottom(tester);
      expect(repository.calls.map((p) => p.page), [1, 2]);
      await tester.pumpWidget(const SizedBox());
      container.dispose();
    },
  );
}
