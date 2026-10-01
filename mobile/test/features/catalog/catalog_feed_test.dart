import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/data/catalog/catalog_providers.dart';
import 'package:noramusic/data/catalog/platform_registry_impl.dart';
import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/repositories/music_catalog_repository.dart';
import 'package:noramusic/features/catalog/application/catalog_feed.dart';

import '../../support/catalog_test_doubles.dart';

import 'package:noramusic/domain/models/track.dart';

class _Repository implements MusicCatalogRepository {
  final calls = <(SearchRequest, RequestScope)>[];
  bool playlistSupported = false;
  late Future<CatalogSearchPage> Function(SearchRequest, RequestScope) respond;
  @override
  CatalogCapabilities capabilities(SourceCode source) => CatalogCapabilities(
    sourceCode: source,
    searchTypes: playlistSupported
        ? const {SearchType.track, SearchType.playlist}
        : const {SearchType.track},
  );
  @override
  Future<CatalogSearchPage> search(
    SearchRequest request, {
    required RequestScope scope,
  }) {
    calls.add((request, scope));
    return respond(request, scope);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

CatalogSearchPage page(int number, {bool more = false, String id = '123'}) =>
    CatalogSearchPage(
      query: 'test',
      source: SourceCode.kw,
      pageInfo: PageInfo(page: number, pageSize: 20, hasMore: more),
      tracks: [fakeTrack(remoteSongId: id)],
      fetchedAt: DateTime.now().toUtc(),
    );

void main() {
  final query = searchQuery('kw', 'test', SearchType.track);
  final provider = catalogFeedProvider(query);
  late _Repository repository;
  late ProviderContainer container;
  var started = false;
  setUp(() {
    repository = _Repository();
    container = ProviderContainer(
      overrides: [musicCatalogRepositoryProvider.overrideWithValue(repository)],
    );
    started = false;
    addTearDown(container.dispose);
  });

  Future<void> settle() async {
    if (!started) {
      started = true;
      container.listen(provider, (_, _) {});
    }
    for (var i = 0; i < 10; i++) {
      await Future<void>.delayed(Duration.zero);
    }
  }

  test(
    'pagination deduplicates identities without losing page advancement',
    () async {
      repository.respond = (request, _) async => page(request.page, more: true);
      await settle();
      await container.read(provider.notifier).loadMore();
      expect(container.read(provider).tracks, hasLength(1));
      expect(container.read(provider).pageInfo!.page, 2);
      expect(repository.calls.map((c) => c.$1.page), [1, 2]);
    },
  );

  test('failed refresh retries page one with forceRefresh', () async {
    repository.respond = (request, _) async => page(request.page, more: true);
    await settle();
    repository.respond = (_, _) async => throw const CatalogException(
      AppError(
        code: ErrorCodes.catalogUnavailable,
        message: 'offline',
        kind: AppErrorKind.network,
        retryable: true,
      ),
    );
    await container.read(provider.notifier).refresh();
    expect(container.read(provider).stale, isTrue);
    expect(container.read(provider).tracks, hasLength(1));
    repository.respond = (request, _) async => page(request.page);
    await container.read(provider.notifier).retry();
    expect(repository.calls.map((c) => c.$1.page), [1, 1, 1]);
    expect(repository.calls.last.$2.forceRefresh, isTrue);
    expect(container.read(provider).error, isNull);
  });

  test(
    'failed next page retries same page and repeated clicks coalesce',
    () async {
      repository.respond = (request, _) async => page(request.page, more: true);
      await settle();
      final next = Completer<CatalogSearchPage>();
      repository.respond = (_, _) => next.future;
      final loading = container.read(provider.notifier).loadMore();
      await container.read(provider.notifier).loadMore();
      expect(repository.calls, hasLength(2));
      next.completeError(
        const CatalogException(
          AppError(
            code: ErrorCodes.catalogUnavailable,
            message: 'offline',
            kind: AppErrorKind.network,
            retryable: true,
          ),
        ),
      );
      await loading;
      repository.respond = (request, _) async => page(request.page, id: '456');
      await container.read(provider.notifier).retry();
      expect(repository.calls.map((c) => c.$1.page), [1, 2, 2]);
      expect(container.read(provider).tracks, hasLength(2));
    },
  );

  test('refresh cancels older request and discards its late result', () async {
    final first = Completer<CatalogSearchPage>();
    repository.respond = (_, _) => first.future;
    await settle();
    final oldScope = repository.calls.single.$2;
    repository.respond = (_, _) async => page(1, id: '456');
    await container.read(provider.notifier).refresh();
    expect(oldScope.cancellation.isCancelled, isTrue);
    first.complete(page(1, id: '123'));
    await settle();
    expect(container.read(provider).tracks.single.key.remoteSongId, '456');
  });

  test('dispose cancels pending operation', () async {
    final pending = Completer<CatalogSearchPage>();
    repository.respond = (_, _) => pending.future;
    await settle();
    final scope = repository.calls.single.$2;
    container.dispose();
    expect(scope.cancellation.isCancelled, isTrue);
    pending.complete(page(1));
    await settle();
  });

  test('incorrect page cannot replace the last successful result', () async {
    repository.respond = (request, _) async => page(1, more: true);
    await settle();
    await container.read(provider.notifier).loadMore();
    expect(container.read(provider).error!.code, ErrorCodes.paginationStalled);
    expect(container.read(provider).pageInfo!.page, 1);
  });

  test(
    'same raw page stops automatic pagination but permits explicit retry',
    () async {
      repository.respond = (request, _) async =>
          page(request.page, more: true).copyWith(
            pageInfo: PageInfo(
              page: request.page,
              pageSize: 20,
              hasMore: true,
              providerPageFingerprint: 'identical-raw-page',
            ),
          );
      await settle();
      await container.read(provider.notifier).loadMore();
      expect(
        container.read(provider).error!.code,
        ErrorCodes.paginationStalled,
      );
      await container.read(provider.notifier).loadMore();
      expect(repository.calls, hasLength(2));
      repository.respond = (request, _) async => page(request.page, id: '456');
      await container.read(provider.notifier).retry();
      expect(container.read(provider).error, isNull);
      expect(container.read(provider).pageInfo!.page, 2);
    },
  );

  test(
    'aggregate feed merges registered sources and advances only active ones',
    () async {
      final kg = SourceCode('kg');
      final aggregate = catalogFeedProvider(
        searchQuery('all', 'test', SearchType.track),
      );
      final combined = ProviderContainer(
        overrides: [
          musicCatalogRepositoryProvider.overrideWithValue(repository),
          musicPlatformRegistryProvider.overrideWithValue(
            PlatformRegistry([
              RecordingPlatformStrategy(platform: SourceCode.kw),
              RecordingPlatformStrategy(platform: kg),
            ]),
          ),
        ],
      );
      addTearDown(combined.dispose);
      repository.respond = (request, _) async => CatalogSearchPage(
        query: request.query,
        source: request.source,
        pageInfo: PageInfo(
          page: request.page,
          pageSize: request.pageSize,
          hasMore: request.source == kg && request.page == 1,
        ),
        tracks: [
          fakeTrack(source: request.source, remoteSongId: '${request.page}'),
        ],
        fetchedAt: DateTime.now().toUtc(),
      );
      combined.listen(aggregate, (_, _) {});
      for (var i = 0; i < 10; i++) {
        await Future<void>.delayed(Duration.zero);
      }
      expect(
        combined
            .read(aggregate)
            .tracks
            .map((Track track) => track.key.sourceCode),
        [SourceCode.kw, kg],
      );
      await combined.read(aggregate.notifier).loadMore();
      expect(repository.calls.map((call) => (call.$1.source, call.$1.page)), [
        (SourceCode.kw, 1),
        (kg, 1),
        (kg, 2),
      ]);
      expect(combined.read(aggregate).tracks, hasLength(3));
    },
  );

  test('artist feed keeps unique artists across pages', () async {
    final artistQuery = searchQuery('kw', '测试作者', SearchType.artist);
    final artistProvider = catalogFeedProvider(artistQuery);
    repository.respond = (request, _) async => CatalogSearchPage(
      query: request.query,
      source: request.source,
      pageInfo: PageInfo(
        page: request.page,
        pageSize: request.pageSize,
        hasMore: request.page == 1,
      ),
      tracks: [fakeTrack(remoteSongId: '${request.page}')],
      fetchedAt: DateTime.now().toUtc(),
    );
    container.listen(artistProvider, (_, _) {});
    for (var i = 0; i < 10; i++) {
      await Future<void>.delayed(Duration.zero);
    }
    expect(container.read(artistProvider).artists.single.name, '测试作者');
    expect(container.read(artistProvider).tracks, isEmpty);
    await container.read(artistProvider.notifier).loadMore();
    expect(container.read(artistProvider).artists, hasLength(1));
    expect(repository.calls.map((call) => (call.$1.type, call.$1.page)), [
      (SearchType.track, 1),
      (SearchType.track, 2),
    ]);
  });

  test('aggregate playlist feed preserves source IDs and pagination', () async {
    repository.playlistSupported = true;
    final kg = SourceCode('kg');
    final playlistProvider = catalogFeedProvider(
      searchQuery('all', '民谣', SearchType.playlist),
    );
    final combined = ProviderContainer(
      overrides: [
        musicCatalogRepositoryProvider.overrideWithValue(repository),
        musicPlatformRegistryProvider.overrideWithValue(
          PlatformRegistry([
            RecordingPlatformStrategy(platform: SourceCode.kw),
            RecordingPlatformStrategy(platform: kg),
          ]),
        ),
      ],
    );
    addTearDown(combined.dispose);
    repository.respond = (request, _) async => CatalogSearchPage(
      query: request.query,
      source: request.source,
      pageInfo: PageInfo(
        page: request.page,
        pageSize: request.pageSize,
        hasMore: request.source == kg && request.page == 1,
      ),
      playlists: [
        fakePlaylist(id: 'shared-id').copyWith(sourceCode: request.source),
      ],
      fetchedAt: DateTime.now().toUtc(),
    );
    combined.listen(playlistProvider, (_, _) {});
    for (var i = 0; i < 10; i++) {
      await Future<void>.delayed(Duration.zero);
    }
    expect(combined.read(playlistProvider).playlists, hasLength(2));
    expect(
      combined.read(playlistProvider).playlists.map((item) => item.sourceCode),
      [SourceCode.kw, kg],
    );
    await combined.read(playlistProvider.notifier).loadMore();
    expect(repository.calls.map((call) => (call.$1.source, call.$1.page)), [
      (SourceCode.kw, 1),
      (kg, 1),
      (kg, 2),
    ]);
    expect(combined.read(playlistProvider).playlists, hasLength(2));
  });
}
