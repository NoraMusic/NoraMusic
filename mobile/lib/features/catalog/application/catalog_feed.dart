import 'dart:async';

import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/data/catalog/catalog_providers.dart';
import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/cover_resource.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/domain/services/platform_request_scheduler.dart';
import 'package:noramusic/features/catalog/application/catalog_discovery.dart';
import 'package:noramusic/features/catalog/application/catalog_playlist_categories.dart';
import 'package:noramusic/features/catalog/application/catalog_search.dart';

/// 信息流加载的内容类型：推荐歌单、搜索结果、单个歌单曲目、榜单列表。
enum CatalogFeedKind { recommendations, search, playlist, charts }

/// 信息流查询参数：类型、来源、取值、搜索类型、排序、页大小与页数上限。
typedef CatalogFeedQuery = ({
  CatalogFeedKind kind,
  String source,
  String value,
  SearchType type,
  CatalogSort sort,
  int pageSize,
  int? maxPages,
});

/// 构造推荐歌单查询（每页 8 张，可带分类与预览页数上限）。
CatalogFeedQuery recommendationsQuery(
  String source,
  CatalogSort sort, {
  String category = '',
  int? maxPages,
}) => (
  kind: CatalogFeedKind.recommendations,
  source: source,
  value: category,
  type: SearchType.track,
  sort: sort,
  pageSize: 8,
  maxPages: maxPages,
);

/// 构造榜单查询。首页聚合预览留出 6 个位置，方便各平台各展示一条。
CatalogFeedQuery chartsQuery(String source, {int? pageSize}) => (
  kind: CatalogFeedKind.charts,
  source: source,
  value: '',
  type: SearchType.track,
  sort: CatalogSort.hot,
  pageSize: pageSize ?? (source == 'all' ? 6 : 3),
  maxPages: null,
);

/// 构造搜索查询（每页 20 条）。
CatalogFeedQuery searchQuery(String source, String query, SearchType type) => (
  kind: CatalogFeedKind.search,
  source: source,
  value: query,
  type: type,
  sort: CatalogSort.hot,
  pageSize: 20,
  maxPages: null,
);

/// 由 `source:remoteId` 形式的歌单 id 构造歌单曲目查询（每页 20 条）。
CatalogFeedQuery playlistQuery(String id) {
  final key = SongKey.parse(id);
  return (
    kind: CatalogFeedKind.playlist,
    source: key.sourceCode.value,
    value: key.remoteSongId,
    type: SearchType.track,
    sort: CatalogSort.hot,
    pageSize: 20,
    maxPages: null,
  );
}

/// 信息流状态：曲目/歌手/歌单集合、当前歌单、分页游标与各加载阶段标志。
final class CatalogFeedState {
  const CatalogFeedState({
    this.tracks = const [],
    this.artists = const [],
    this.playlists = const [],
    this.playlist,
    this.pageInfo,
    this.loading = true,
    this.loadingMore = false,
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
  final bool loadingMore;
  final AppError? error;
  final bool stale;
  final DateTime? fetchedAt;
  final List<AppError> warnings;

  /// 是否已有任何可展示内容，决定出错时保留旧内容还是回落到空态。
  bool get hasContent =>
      tracks.isNotEmpty ||
      artists.isNotEmpty ||
      playlists.isNotEmpty ||
      playlist != null;
}

/// 按查询参数派生、可自动回收的信息流状态入口。
final catalogFeedProvider = NotifierProvider.autoDispose
    .family<CatalogFeedController, CatalogFeedState, CatalogFeedQuery>(
      CatalogFeedController.new,
    );

/// 信息流加载控制器：按类型加载推荐/榜单/搜索/歌单并分页。用世代号与取消信号丢弃过期
/// 响应，用页面指纹与游标检测分页停滞，聚合搜索则增量填充并保留各来源游标与缓冲。
final class CatalogFeedController extends Notifier<CatalogFeedState> {
  /// 绑定当前查询参数的控制器实例。
  CatalogFeedController(this.query);
  final CatalogFeedQuery query;
  CancellationSignal? _cancel;
  int _generation = 0;
  bool _failedMore = false;
  bool _failedRefresh = false;
  final _pageFingerprints = <String>{};
  Map<SourceCode, CatalogSearchPosition?>? _searchNextPages;
  Map<SourceCode, List<Track>> _searchBufferedTracks = const {};
  CatalogDiscoveryPosition? _discoveryPosition;
  bool get _hasAggregateCategory =>
      query.kind == CatalogFeedKind.recommendations &&
      query.source == 'all' &&
      query.value.isNotEmpty;

  /// 构建初始加载态并在微任务里发起首屏加载；销毁时递增世代号取消在途请求。
  @override
  CatalogFeedState build() {
    ref.watch(musicCatalogRepositoryProvider);
    if (_hasAggregateCategory) {
      ref.watch(playlistCategoriesProvider(query.source).future);
    }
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
    return (_hasAggregateCategory ? stateOrNull : null) ??
        const CatalogFeedState();
  }

  /// 强制刷新首页数据，绕过缓存。
  Future<void> refresh() => _load(refresh: true);

  /// 重试上次失败的那一步（翻页失败重翻，否则重取首屏）；正在加载时忽略。
  Future<void> retry() async {
    if (state.loading) return;
    if (_hasAggregateCategory) {
      final categories = playlistCategoriesProvider(query.source);
      if (ref.read(categories).hasError) {
        ref.invalidate(categories);
        return;
      }
    }
    await _load(more: _failedMore, refresh: _failedRefresh);
  }

  /// 追加加载下一页；加载中、已有错误或无更多数据时跳过，避免重复请求。
  Future<void> loadMore() async {
    if (state.loading ||
        state.error != null ||
        state.pageInfo?.hasMore != true) {
      return;
    }
    await _load(more: true);
  }

  /// 按查询类型加载一页数据：组装取消信号与请求范围，结果按标识去重合并到既有内容，
  /// 并在页码回退、页面指纹重复或游标停滞时判定为分页停滞抛错，防止「加载更多」空转。
  Future<void> _load({bool more = false, bool refresh = false}) async {
    if (!ref.mounted) return;
    _cancel?.cancel();
    final cancel = _cancel = CancellationSignal();
    final generation = ++_generation;
    final previous = state;
    final page = more ? (previous.pageInfo?.page ?? 0) + 1 : 1;
    state = CatalogFeedState(
      tracks: previous.tracks,
      artists: previous.artists,
      playlists: previous.playlists,
      playlist: previous.playlist,
      pageInfo: previous.pageInfo,
      loadingMore: more,
      stale: previous.stale,
      fetchedAt: previous.fetchedAt,
      warnings: previous.warnings,
    );
    try {
      // 打开分类链接时，分类和歌单列表分别使用各自的请求时限。
      Map<SourceCode, String>? categoryIds;
      if (_hasAggregateCategory && (!more || _discoveryPosition == null)) {
        final categories = await ref.read(
          playlistCategoriesProvider(query.source).future,
        );
        if (!ref.mounted || generation != _generation || cancel.isCancelled) {
          return;
        }
        categoryIds = categories
            .where((category) => category.id == query.value)
            .firstOrNull
            ?.sourceIds;
        if (categoryIds == null) {
          throw const CatalogException(
            AppError(
              code: ErrorCodes.trackNotFound,
              message: '暂无此分类，可以下拉刷新或选择其他分类',
              kind: AppErrorKind.notFound,
              retryable: false,
            ),
          );
        }
      }
      final scope = RequestScope(
        requestId: 'catalog-${query.kind.name}-$generation',
        generation: generation,
        cancellation: cancel,
        deadline: DateTime.now().toUtc().add(const Duration(seconds: 15)),
        forceRefresh: refresh,
      );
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
      Map<SourceCode, CatalogSearchPosition?>? searchNextPages;
      Map<SourceCode, List<Track>>? searchBufferedTracks;
      CatalogDiscoveryPosition? discoveryPosition;
      final lifetime = RequestLifetime(scope);
      switch (query.kind) {
        case CatalogFeedKind.recommendations || CatalogFeedKind.charts:
          final isCharts = query.kind == CatalogFeedKind.charts;
          final fetch = isCharts
              ? repository.charts
              : repository.recommendedPlaylists;
          final CatalogPage<Playlist> result;
          if (query.source == 'all') {
            final position = more ? _discoveryPosition : null;
            final sources = position != null
                ? const <SourceCode>[]
                : discoverySources(
                        repository,
                        ref
                            .read(musicPlatformRegistryProvider)
                            .registeredSources,
                        (capabilities) => isCharts
                            ? capabilities.charts
                            : capabilities.recommendedPlaylists &&
                                  supportsRecommendationSort(
                                    capabilities.sourceCode,
                                    query.sort,
                                  ),
                      )
                      .where(
                        (source) => categoryIds?.containsKey(source) ?? true,
                      )
                      .toList();
            final aggregate = await loadDiscoveryPlaylists(
              fetch: fetch,
              sources: sources,
              scope: scope,
              page: page,
              pageSize: query.pageSize,
              sort: query.sort,
              categoryIds: categoryIds,
              position: position,
            );
            result = aggregate.page;
            discoveryPosition = aggregate.next;
          } else {
            result = await lifetime.wait(
              fetch(
                CatalogListRequest(
                  source: source,
                  page: PageRequest(page: page, pageSize: query.pageSize),
                  sort: query.sort,
                  category: query.value.isEmpty ? null : query.value,
                ),
                scope: scope,
              ),
            );
          }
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
                        // 较慢平台仍在返回时保持已有内容可见，由 CatalogFeedBody 渲染
                        // 底部加载态，避免整页闪回加载占位。
                        loading: true,
                        loadingMore: more,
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
              PageRequest(
                page: page,
                pageSize: query.pageSize,
                cursor: more ? previous.pageInfo?.nextCursor : null,
              ),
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
      // 分页推进与各页之间按标识去重相互独立：去重只影响展示内容，不改变游标进度。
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
      if (query.kind == CatalogFeedKind.search) {
        _searchNextPages = searchNextPages;
        _searchBufferedTracks = searchBufferedTracks ?? const {};
      }
      _discoveryPosition = discoveryPosition;
      if (info.providerPageFingerprint case final String fingerprint) {
        _pageFingerprints.add(fingerprint);
      }
      final maxPages = query.maxPages;
      if (maxPages != null && page >= maxPages && info.hasMore) {
        info = info.copyWith(hasMore: false, nextCursor: null);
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

/// 把加载异常归一成 AppError；非目录异常兜底为可重试的目录不可用网络错误。
AppError catalogError(Object error) => error is CatalogException
    ? error.error
    : const AppError(
        code: ErrorCodes.catalogUnavailable,
        message: '目录加载失败，请重试',
        kind: AppErrorKind.network,
        retryable: true,
      );

/// 按曲目 key 拉取完整详情（补充封面、专辑等元数据），随界面回收并在销毁时取消请求。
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

/// 榜单/歌单卡片预览：仅取前 3 首曲目，超时收紧到 8 秒，避免卡片首屏等待整页数据。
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

/// 一键播放歌单/榜单时的曲目加载入口：单次拉取前 50 首有效曲目并按 key 去重。
final playlistPlaybackLoaderProvider =
    Provider<Future<List<Track>> Function(SourceCode source, String remoteId)>(
      (ref) {
        return (source, remoteId) async {
          final repository = ref.read(musicCatalogRepositoryProvider);
          final cancellation = CancellationSignal();
          final scope = RequestScope(
            requestId: 'playlist-play-${source.value}-$remoteId',
            generation: 0,
            deadline: DateTime.now().toUtc().add(const Duration(seconds: 12)),
            cancellation: cancellation,
          );
          try {
            final page = await RequestLifetime(scope).wait(
              repository.playlistTracks(
                CatalogEntityKey(
                  source: source,
                  remoteId: remoteId,
                  kind: CatalogEntityKind.playlist,
                ),
                PageRequest(page: 1, pageSize: 50),
                scope: scope,
              ),
            );
            final seen = <String>{};
            return [
              for (final track in page.items)
                if (seen.add(track.key.toString())) track,
            ];
          } finally {
            cancellation.cancel();
          }
        };
      },
    );

/// 曲目的补充封面来源：平台不支持独立封面时直接返回空；否则等内容帧渲染结束后才发起
/// 封面请求（优先级 metadata），把带宽和首屏留给列表本身。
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
        // 即便仍有动画，也等内容帧结束后再发起补充封面请求，避免抢占首屏渲染。
        await lifetime.wait(SchedulerBinding.instance.endOfFrame);
        lifetime.check();
        return await lifetime.wait(repository.cover(track, scope: scope));
      } finally {
        cancellation.cancel();
      }
    });
