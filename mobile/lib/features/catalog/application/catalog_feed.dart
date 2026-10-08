import 'dart:async';

import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/data/catalog/catalog_providers.dart';
import 'package:noramusic/features/catalog/application/catalog_search.dart';
import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/cover_resource.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/domain/services/platform_request_scheduler.dart';

enum CatalogFeedKind { recommendations, search, playlist, charts }

typedef CatalogFeedQuery = ({
  CatalogFeedKind kind,
  String source,
  String value,
  SearchType type,
  CatalogSort sort,
  int pageSize,
});

CatalogFeedQuery recommendationsQuery(
  String source,
  CatalogSort sort, {
  String category = '',
}) => (
  kind: CatalogFeedKind.recommendations,
  source: source,
  value: category,
  type: SearchType.track,
  sort: sort,
  pageSize: 8,
);

CatalogFeedQuery chartsQuery(String source) => (
  kind: CatalogFeedKind.charts,
  source: source,
  value: '',
  type: SearchType.track,
  sort: CatalogSort.hot,
  pageSize: 3,
);

CatalogFeedQuery searchQuery(String source, String query, SearchType type) => (
  kind: CatalogFeedKind.search,
  source: source,
  value: query,
  type: type,
  sort: CatalogSort.hot,
  pageSize: 20,
);

CatalogFeedQuery playlistQuery(String id) {
  final key = SongKey.parse(id);
  return (
    kind: CatalogFeedKind.playlist,
    source: key.sourceCode.value,
    value: key.remoteSongId,
    type: SearchType.track,
    sort: CatalogSort.hot,
    pageSize: 20,
  );
}

final class CatalogFeedState {
  const CatalogFeedState({
    this.tracks = const [],
    this.artists = const [],
    this.playlists = const [],
    this.playlist,
    this.pageInfo,
    this.loading = true,
    this.error,
    this.stale = false,
    this.fetchedAt,
    this.warnings = const [],
  });
  final List<Track> tracks;
  final List<ArtistRef> artists;
  final List<Playlist> playlists;
  final Playlist? playlist;
  final PageInfo? pageInfo;
  final bool loading;
  final AppError? error;
  final bool stale;
  final DateTime? fetchedAt;
  final List<AppError> warnings;
  bool get hasContent =>
      tracks.isNotEmpty ||
      artists.isNotEmpty ||
      playlists.isNotEmpty ||
      playlist != null;
}

final catalogFeedProvider = NotifierProvider.autoDispose
    .family<CatalogFeedController, CatalogFeedState, CatalogFeedQuery>(
      CatalogFeedController.new,
    );

final class CatalogFeedController extends Notifier<CatalogFeedState> {
  CatalogFeedController(this.query);
  final CatalogFeedQuery query;
  CancellationSignal? _cancel;
  int _generation = 0;
  bool _failedMore = false;
  bool _failedRefresh = false;
  final _pageFingerprints = <String>{};
  Map<SourceCode, int?>? _searchNextPages;
  Map<SourceCode, List<Track>> _searchBufferedTracks = const {};

  @override
  CatalogFeedState build() {
    ref.watch(musicCatalogRepositoryProvider);
    final generation = ++_generation;
    ref.onDispose(() {
      _generation++;
      _cancel?.cancel();
    });
    unawaited(
      Future<void>.microtask(() {
        if (ref.mounted && generation == _generation) return _load();
      }),
    );
    return const CatalogFeedState();
  }

  Future<void> refresh() => _load(refresh: true);
  Future<void> retry() async {
    if (state.loading) return;
    await _load(more: _failedMore, refresh: _failedRefresh);
  }

  Future<void> loadMore() async {
    if (state.loading ||
        state.error != null ||
        state.pageInfo?.hasMore != true) {
      return;
    }
    await _load(more: true);
  }

  Future<void> _load({bool more = false, bool refresh = false}) async {
    if (!ref.mounted) return;
    _cancel?.cancel();
    final cancel = _cancel = CancellationSignal();
    final generation = ++_generation;
    final previous = state;
    final page = more ? (previous.pageInfo?.page ?? 0) + 1 : 1;
    final scope = RequestScope(
      requestId: 'catalog-${query.kind.name}-$generation',
      generation: generation,
      cancellation: cancel,
      deadline: DateTime.now().toUtc().add(const Duration(seconds: 15)),
      forceRefresh: refresh,
    );
    state = CatalogFeedState(
      tracks: previous.tracks,
      artists: previous.artists,
      playlists: previous.playlists,
      playlist: previous.playlist,
      pageInfo: previous.pageInfo,
      stale: previous.stale,
      fetchedAt: previous.fetchedAt,
      warnings: previous.warnings,
    );
    try {
      final repository = ref.read(musicCatalogRepositoryProvider);
      final source = SourceCode(query.source);
      var tracks = <Track>[];
      var artists = <ArtistRef>[];
      var playlists = <Playlist>[];
      var playlist = previous.playlist;
      late PageInfo info;
      late DateTime fetchedAt;
      var stale = false;
      var warnings = <AppError>[];
      Map<SourceCode, int?>? searchNextPages;
      Map<SourceCode, List<Track>>? searchBufferedTracks;
      final lifetime = RequestLifetime(scope);
      switch (query.kind) {
        case CatalogFeedKind.recommendations:
          final result = await lifetime.wait(
            repository.recommendedPlaylists(
              CatalogListRequest(
                source: source,
                page: PageRequest(page: page, pageSize: query.pageSize),
                sort: query.sort,
                category: query.value.isEmpty ? null : query.value,
              ),
              scope: scope,
            ),
          );
          playlists = result.items;
          info = result.pageInfo;
          fetchedAt = result.fetchedAt;
          stale = result.stale;
          warnings = result.warnings;
        case CatalogFeedKind.charts:
          final result = await lifetime.wait(
            repository.charts(
              CatalogListRequest(
                source: source,
                page: PageRequest(page: page, pageSize: query.pageSize),
              ),
              scope: scope,
            ),
          );
          playlists = result.items;
          info = result.pageInfo;
          fetchedAt = result.fetchedAt;
          stale = result.stale;
          warnings = result.warnings;
        case CatalogFeedKind.search:
          final search = await lifetime.wait(
            searchCatalog(
              repository: repository,
              request: SearchRequest(
                query: query.value,
                source: source,
                page: page,
                pageSize: query.pageSize,
                type: query.type,
              ),
              scope: scope,
              registeredSources: query.source == 'all'
                  ? ref.read(musicPlatformRegistryProvider).registeredSources
                  : const [],
              nextPages: more ? _searchNextPages : null,
              bufferedTracks: more ? _searchBufferedTracks : const {},
              onProgress: query.source == 'all'
                  ? (partial) {
                      if (!ref.mounted ||
                          generation != _generation ||
                          cancel.isCancelled) {
                        return;
                      }
                      final partialPage = partial.page;
                      final partialTracks = <SongKey, Track>{
                        if (more)
                          for (final item in previous.tracks) item.key: item,
                        for (final item in partialPage.tracks) item.key: item,
                      };
                      final partialArtists = <String, ArtistRef>{
                        if (more)
                          for (final item in previous.artists)
                            '${item.sourceCode?.value}:${item.remoteId ?? item.name.toLowerCase()}':
                                item,
                        for (final item in partialPage.artists)
                          '${item.sourceCode?.value}:${item.remoteId ?? item.name.toLowerCase()}':
                              item,
                      };
                      final partialPlaylists = <String, Playlist>{
                        if (more)
                          for (final item in previous.playlists)
                            '${item.sourceCode?.value ?? query.source}:${item.id}':
                                item,
                        for (final item in partialPage.playlists)
                          '${item.sourceCode?.value ?? query.source}:${item.id}':
                              item,
                      };
                      state = CatalogFeedState(
                        tracks: List.unmodifiable(partialTracks.values),
                        artists: List.unmodifiable(partialArtists.values),
                        playlists: List.unmodifiable(partialPlaylists.values),
                        playlist: previous.playlist,
                        pageInfo: partialPage.pageInfo,
                        // Keep the content visible while slower platforms
                        // finish; CatalogFeedBody renders its loading footer.
                        loading: true,
                        stale: previous.stale || partialPage.stale,
                        fetchedAt: partialPage.fetchedAt,
                        warnings: [
                          if (more) ...previous.warnings,
                          ...partialPage.warnings,
                        ],
                      );
                    }
                  : null,
            ),
          );
          final result = search.page;
          searchNextPages = search.nextPages;
          searchBufferedTracks = search.bufferedTracks;
          tracks = result.tracks;
          artists = result.artists;
          playlists = result.playlists;
          info = result.pageInfo;
          fetchedAt = result.fetchedAt;
          stale = result.stale;
          warnings = result.warnings;
        case CatalogFeedKind.playlist:
          final key = CatalogEntityKey(
            source: source,
            remoteId: query.value,
            kind: CatalogEntityKind.playlist,
          );
          if (!more) {
            playlist = await lifetime.wait(
              repository.playlist(key, scope: scope),
            );
          }
          final result = await lifetime.wait(
            repository.playlistTracks(
              key,
              PageRequest(page: page, pageSize: query.pageSize),
              scope: scope,
            ),
          );
          tracks = result.items;
          info = result.pageInfo;
          fetchedAt = result.fetchedAt;
          stale = result.stale;
          warnings = result.warnings;
      }
      if (!ref.mounted || generation != _generation || cancel.isCancelled) {
        return;
      }
      if (query.kind == CatalogFeedKind.search) {
        _searchNextPages = searchNextPages;
        _searchBufferedTracks = searchBufferedTracks ?? const {};
      }
      // Keep page advancement independent of cross-page identity deduplication.
      final allTracks = <SongKey, Track>{
        if (more)
          for (final item in previous.tracks) item.key: item,
        for (final item in tracks) item.key: item,
      };
      final allArtists = <String, ArtistRef>{
        if (more)
          for (final item in previous.artists)
            '${item.sourceCode?.value}:${item.remoteId ?? item.name.toLowerCase()}':
                item,
        for (final item in artists)
          '${item.sourceCode?.value}:${item.remoteId ?? item.name.toLowerCase()}':
              item,
      };
      final allPlaylists = <String, Playlist>{
        if (more)
          for (final item in previous.playlists)
            '${item.sourceCode?.value ?? query.source}:${item.id}': item,
        for (final item in playlists)
          '${item.sourceCode?.value ?? query.source}:${item.id}': item,
      };
      if ((query.kind == CatalogFeedKind.playlist &&
              tracks.isEmpty &&
              (info.hasMore ||
                  (info.total != null &&
                      (page - 1) * info.pageSize < info.total!))) ||
          info.page != page ||
          (more &&
              info.providerPageFingerprint != null &&
              _pageFingerprints.contains(info.providerPageFingerprint)) ||
          (more &&
              info.nextCursor != null &&
              info.nextCursor == previous.pageInfo?.nextCursor &&
              info.hasMore)) {
        throw requestFailure(ErrorCodes.paginationStalled);
      }
      if (!more) _pageFingerprints.clear();
      if (info.providerPageFingerprint case final String fingerprint) {
        _pageFingerprints.add(fingerprint);
      }
      state = CatalogFeedState(
        tracks: List.unmodifiable(allTracks.values),
        artists: List.unmodifiable(allArtists.values),
        playlists: List.unmodifiable(allPlaylists.values),
        playlist: playlist,
        pageInfo: info,
        loading: false,
        stale: stale,
        fetchedAt: fetchedAt,
        warnings: [
          ...{
            for (final warning in [if (more) ...previous.warnings, ...warnings])
              '${warning.code}:${warning.message}': warning,
          }.values,
        ],
      );
    } catch (error) {
      if (!ref.mounted || generation != _generation || cancel.isCancelled) {
        return;
      }
      _failedMore = more;
      _failedRefresh = refresh;
      state = CatalogFeedState(
        tracks: previous.tracks,
        artists: previous.artists,
        playlists: previous.playlists,
        playlist: previous.playlist,
        pageInfo: previous.pageInfo,
        loading: false,
        error: catalogError(error),
        stale: previous.hasContent,
        fetchedAt: previous.fetchedAt,
        warnings: previous.warnings,
      );
    } finally {
      cancel.cancel();
    }
  }
}

AppError catalogError(Object error) => error is CatalogException
    ? error.error
    : const AppError(
        code: ErrorCodes.catalogUnavailable,
        message: '目录加载失败，请重试',
        kind: AppErrorKind.network,
        retryable: true,
      );

final catalogTrackProvider = FutureProvider.autoDispose.family<Track, SongKey>((
  ref,
  key,
) async {
  final cancel = CancellationSignal();
  ref.onDispose(cancel.cancel);
  final scope = RequestScope(
    requestId: 'track-detail',
    priority: RequestPriority.metadata,
    forceRefresh: ref.isRefresh,
    generation: 0,
    cancellation: cancel,
    deadline: DateTime.now().toUtc().add(const Duration(seconds: 15)),
  );
  try {
    return await RequestLifetime(scope).wait(
      ref.watch(musicCatalogRepositoryProvider).trackDetails(key, scope: scope),
    );
  } finally {
    cancel.cancel();
  }
});

final chartPreviewProvider = FutureProvider.autoDispose
    .family<CatalogPage<Track>, SongKey>((ref, key) async {
      final cancellation = CancellationSignal();
      ref.onDispose(cancellation.cancel);
      final scope = RequestScope(
        requestId: 'chart-preview-${key.sourceCode.value}-${key.remoteSongId}',
        forceRefresh: ref.isRefresh,
        generation: 0,
        deadline: DateTime.now().toUtc().add(const Duration(seconds: 8)),
        cancellation: cancellation,
      );
      try {
        return await RequestLifetime(scope).wait(
          ref
              .watch(musicCatalogRepositoryProvider)
              .playlistTracks(
                CatalogEntityKey(
                  source: key.sourceCode,
                  remoteId: key.remoteSongId,
                  kind: CatalogEntityKind.playlist,
                ),
                PageRequest(pageSize: 3),
                scope: scope,
              ),
        );
      } finally {
        cancellation.cancel();
      }
    });

final catalogTrackCoverProvider = FutureProvider.autoDispose
    .family<CoverResource?, Track>((ref, track) async {
      final repository = ref.watch(musicCatalogRepositoryProvider);
      if (!repository.capabilities(track.key.sourceCode).cover) return null;
      final cancellation = CancellationSignal();
      ref.onDispose(cancellation.cancel);
      final scope = RequestScope(
        requestId: 'track-cover-${track.key}',
        priority: RequestPriority.metadata,
        generation: 0,
        deadline: DateTime.now().toUtc().add(const Duration(seconds: 30)),
        cancellation: cancellation,
      );
      try {
        final lifetime = RequestLifetime(scope);
        // Start supplemental work after the content frame, even with animations.
        await lifetime.wait(SchedulerBinding.instance.endOfFrame);
        lifetime.check();
        return await lifetime.wait(repository.cover(track, scope: scope));
      } finally {
        cancellation.cancel();
      }
    });
