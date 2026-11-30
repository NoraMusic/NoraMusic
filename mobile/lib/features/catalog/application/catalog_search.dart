import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/domain/repositories/music_catalog_repository.dart';

/// 聚合搜索可选的平台来源（标识与展示名），首位为聚合入口。
const catalogSearchSources = [
  ('all', '聚合'),
  ('kw', '酷我'),
  ('kg', '酷狗'),
  ('tx', 'QQ'),
  ('wy', '网易'),
  ('mg', '咪咕'),
];

/// 一次搜索的聚合结果：合并后的分页、各来源下一页游标，以及超出展示上限的缓冲曲目。
typedef CatalogSearchResult = ({
  CatalogSearchPage page,
  Map<SourceCode, int?> nextPages,
  Map<SourceCode, List<Track>> bufferedTracks,
});

/// 搜索进度回调：某个来源先返回时用于增量刷新信息流。
typedef CatalogSearchProgress = void Function(CatalogSearchResult result);

/// 单个来源的搜索产出，含结果、错误或待处理的缓冲曲目。
typedef _SourceSearchResult = ({
  SourceCode source,
  CatalogSearchPage? result,
  Object? error,
  List<Track> pending,
});

/// 聚合搜索每个来源在单页内展示的曲目数上限，超出部分进入缓冲留待下页。
const _tracksPerSource = 5;

/// 并发搜索已注册的在线平台；即使某个来源失败或提前返回，也保留其余来源各自的分页位置，
/// 使「加载更多」能从中断处续翻而不重复或漏页。
Future<CatalogSearchResult> searchCatalog({
  required MusicCatalogRepository repository,
  required SearchRequest request,
  required RequestScope scope,
  required Iterable<SourceCode> registeredSources,
  Map<SourceCode, int?>? nextPages,
  Map<SourceCode, List<Track>> bufferedTracks = const {},
  CatalogSearchProgress? onProgress,
}) async {
  if (request.source.value != 'all') {
    final page = await repository.search(
      _providerRequest(repository, request),
      scope: scope,
    );
    final visiblePage = request.type == SearchType.artist
        ? _artistPage(page, request.query)
        : page;
    return (
      page: visiblePage,
      nextPages: page.pageInfo.hasMore
          ? {request.source: request.page + 1}
          : <SourceCode, int?>{},
      bufferedTracks: const <SourceCode, List<Track>>{},
    );
  }

  final pages =
      nextPages ??
      {
        for (final source in registeredSources)
          if (source != SourceCode.demo &&
              _supportsSearch(repository, source, request.type))
            source: 1,
      };
  if (pages.isEmpty) {
    throw const CatalogException(
      AppError(
        code: ErrorCodes.catalogUnsupported,
        message: '暂无支持此搜索类型的平台',
        kind: AppErrorKind.unsupported,
        retryable: false,
      ),
    );
  }
  final completed = <SourceCode, _SourceSearchResult>{};
  final requests = <Future<void>>[];
  for (final entry in pages.entries) {
    final requestForSource = () async {
      final pending = bufferedTracks[entry.key] ?? const <Track>[];
      if (request.type == SearchType.track &&
          (pending.length >= _tracksPerSource || entry.value == null)) {
        return (
          source: entry.key,
          result: null as CatalogSearchPage?,
          error: null as Object?,
          pending: pending,
        );
      }
      try {
        final result = await repository.search(
          _providerRequest(
            repository,
            SearchRequest(
              query: request.query,
              source: entry.key,
              page: entry.value!,
              pageSize: request.pageSize,
              type: request.type,
            ),
          ),
          scope: scope,
        );
        return (
          source: entry.key,
          result: result,
          error: null as Object?,
          pending: pending,
        );
      } catch (error) {
        return (
          source: entry.key,
          result: null as CatalogSearchPage?,
          error: error as Object?,
          pending: pending,
        );
      }
    }();
    requests.add(
      requestForSource.then((item) {
        completed[item.source] = item;
        // 各请求同时发起，但首条结果不应被较慢的平台拖住：有来源先返回即回调，
        // 期间信息流保持加载态，后续来源陆续补齐；最终结果仍按 `pages` 的固定
        // 平台顺序稳定合并。
        if (onProgress != null &&
            completed.values.any((item) => item.error == null)) {
          onProgress(
            _assembleSearchResult(
              request: request,
              pages: pages,
              bufferedTracks: bufferedTracks,
              completed: completed,
            ),
          );
        }
      }),
    );
  }
  await Future.wait(requests);
  return _assembleSearchResult(
    request: request,
    pages: pages,
    bufferedTracks: bufferedTracks,
    completed: completed,
  );
}

/// 按固定平台顺序汇总已完成来源：歌曲交错排列、超出上限的进缓冲，记录各来源下一页
/// 游标，并把失败来源转成可重试警告而非整页报错。
CatalogSearchResult _assembleSearchResult({
  required SearchRequest request,
  required Map<SourceCode, int?> pages,
  required Map<SourceCode, List<Track>> bufferedTracks,
  required Map<SourceCode, _SourceSearchResult> completed,
}) {
  final results = <_SourceSearchResult>[
    for (final entry in pages.entries)
      completed[entry.key] ??
          (
            source: entry.key,
            result: null,
            error: null,
            pending: bufferedTracks[entry.key] ?? const <Track>[],
          ),
  ];
  final successes = [
    for (final item in results)
      if (completed.containsKey(item.source) && item.error == null) item,
  ];
  if (successes.isEmpty) {
    final error = results.firstWhere((item) => item.error != null).error!;
    if (error is CatalogException) throw error;
    throw const CatalogException(
      AppError(
        code: ErrorCodes.catalogUnavailable,
        message: '搜索失败，请重试',
        kind: AppErrorKind.network,
        retryable: true,
      ),
    );
  }

  final remaining = <SourceCode, int?>{};
  final buffered = <SourceCode, List<Track>>{};
  final warnings = <AppError>[];
  final trackGroups = <List<Track>>[];
  for (final item in results) {
    if (!completed.containsKey(item.source)) {
      remaining[item.source] = pages[item.source];
      if (request.type == SearchType.track) {
        trackGroups.add(item.pending.take(_tracksPerSource).toList());
      }
      continue;
    }
    if (item.error == null) {
      final result = item.result;
      if (request.type == SearchType.track) {
        final tracks = [...item.pending, ...?result?.tracks];
        trackGroups.add(tracks.take(_tracksPerSource).toList());
        final leftover = tracks.skip(_tracksPerSource).toList();
        if (leftover.isNotEmpty) buffered[item.source] = leftover;
      }
      final nextPage = result == null
          ? pages[item.source]
          : result.pageInfo.hasMore
          ? pages[item.source]! + 1
          : null;
      if (nextPage != null || buffered.containsKey(item.source)) {
        remaining[item.source] = nextPage;
      }
      if (result != null) warnings.addAll(result.warnings);
    } else {
      remaining[item.source] = pages[item.source]!;
      if (item.pending.isNotEmpty) buffered[item.source] = item.pending;
      warnings.add(
        AppError(
          code: ErrorCodes.catalogUnavailable,
          message: '${item.source.value} 搜索失败，可加载更多重试',
          kind: AppErrorKind.network,
          retryable: true,
        ),
      );
    }
  }
  final fetched = successes
      .map((item) => item.result)
      .whereType<CatalogSearchPage>()
      .toList();
  return (
    page: CatalogSearchPage(
      query: request.query,
      source: request.source,
      pageInfo: PageInfo(
        page: request.page,
        pageSize: request.type == SearchType.track
            ? pages.length * _tracksPerSource
            : request.pageSize,
        hasMore: remaining.isNotEmpty,
      ),
      tracks: request.type == SearchType.artist
          ? const []
          : request.type == SearchType.track
          ? [
              for (var index = 0; index < _tracksPerSource; index++)
                for (final group in trackGroups)
                  if (index < group.length) group[index],
            ]
          : [for (final item in fetched) ...item.tracks],
      artists: request.type == SearchType.artist
          ? [
              for (final item in fetched)
                ..._matchingArtists(item, request.query),
            ]
          : [for (final item in fetched) ...item.artists],
      albums: [for (final item in fetched) ...item.albums],
      playlists: [for (final item in fetched) ...item.playlists],
      fetchedAt: fetched.isEmpty
          ? DateTime.now().toUtc()
          : fetched.first.fetchedAt,
      stale: fetched.any((item) => item.stale),
      warnings: warnings,
    ),
    nextPages: remaining,
    bufferedTracks: buffered,
  );
}

/// 判断来源是否支持该搜索类型；无独立歌手搜索时退化为用曲目搜索结果映射歌手。
bool _supportsSearch(
  MusicCatalogRepository repository,
  SourceCode source,
  SearchType type,
) {
  final supported = repository.capabilities(source).searchTypes;
  return supported.contains(type) ||
      (type == SearchType.artist && supported.contains(SearchType.track));
}

/// 按来源能力改写请求：来源不支持歌手搜索时降级为曲目搜索，避免直接失败。
SearchRequest _providerRequest(
  MusicCatalogRepository repository,
  SearchRequest request,
) => SearchRequest(
  query: request.query,
  source: request.source,
  page: request.page,
  pageSize: request.pageSize,
  type:
      request.type == SearchType.artist &&
          !repository
              .capabilities(request.source)
              .searchTypes
              .contains(SearchType.artist)
      ? SearchType.track
      : request.type,
);

/// 从单来源搜索结果里抽取匹配歌手并清空曲目，供歌手类型搜索展示。
CatalogSearchPage _artistPage(CatalogSearchPage page, String query) =>
    page.copyWith(tracks: const [], artists: _matchingArtists(page, query));

/// 从页面自带歌手及曲目歌手里按名称匹配去重，规范化来源后返回列表。
List<ArtistRef> _matchingArtists(CatalogSearchPage page, String query) {
  final needle = query.toLowerCase();
  final found = <String, ArtistRef>{};
  for (final artist in [
    ...page.artists,
    for (final track in page.tracks) ...track.artists,
  ]) {
    if (!artist.name.toLowerCase().contains(needle)) continue;
    final source = artist.sourceCode ?? page.source;
    final normalized = artist.copyWith(sourceCode: source);
    found['${source.value}:${artist.remoteId ?? artist.name.toLowerCase()}'] =
        normalized;
  }
  return List.unmodifiable(found.values);
}
