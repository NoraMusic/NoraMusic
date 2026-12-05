import 'dart:math' as math;

import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/repositories/music_catalog_repository.dart';
import 'package:noramusic/domain/services/platform_request_scheduler.dart';

List<SourceCode> discoverySources(
  MusicCatalogRepository repository,
  Iterable<SourceCode> registeredSources,
  bool Function(CatalogCapabilities) supports,
) => [
  for (final source in registeredSources)
    if (source != SourceCode.demo &&
        source != SourceCode.local &&
        supports(repository.capabilities(source)))
      source,
];

/// 酷狗、咪咕和汽水的推荐接口没有最新排序。
bool supportsRecommendationSort(SourceCode source, CatalogSort sort) =>
    sort == CatalogSort.hot || !const {'kg', 'mg', 'qs'}.contains(source.value);

typedef _SourcePage = ({
  CatalogListRequest? next,
  CatalogPage<Playlist>? buffer,
  Set<String> fingerprints,
});

/// 每个平台的续页位置，以及已取回但尚未展示的歌单。
final class CatalogDiscoveryPosition {
  const CatalogDiscoveryPosition._(this._sources, this._nextSource);

  final List<_SourcePage> _sources;
  final int _nextSource;
}

typedef CatalogDiscoveryResult = ({
  CatalogPage<Playlist> page,
  CatalogDiscoveryPosition next,
});

typedef _SourceResult = ({_SourcePage position, AppError? error});

/// 并发取回各平台的分页，再轮流取一条填满展示页。缓冲固定页大小的
/// 平台返回的多余歌单，翻页时优先取缓冲，避免漏歌单或重复回源。
Future<CatalogDiscoveryResult> loadDiscoveryPlaylists({
  required Future<CatalogPage<Playlist>> Function(
    CatalogListRequest, {
    required RequestScope scope,
  })
  fetch,
  required List<SourceCode> sources,
  required RequestScope scope,
  required int page,
  required int pageSize,
  CatalogSort sort = CatalogSort.hot,
  Map<SourceCode, String>? categoryIds,
  CatalogDiscoveryPosition? position,
}) async {
  final providerSize = (pageSize / math.max(1, sources.length)).ceil();
  final sourcePages =
      position?._sources ??
      [
        for (final source in sources)
          (
            next: CatalogListRequest(
              source: source,
              page: PageRequest(pageSize: providerSize),
              sort: sort,
              category: categoryIds?[source],
            ),
            buffer: null,
            fingerprints: const <String>{},
          ),
      ];
  if (sourcePages.isEmpty) {
    throw CatalogException(
      AppError(
        code: ErrorCodes.catalogUnsupported,
        message: sort == CatalogSort.newItems ? '暂无支持最新排序的平台' : '暂无平台提供此内容',
        kind: AppErrorKind.unsupported,
        retryable: false,
      ),
    );
  }

  final lifetime = RequestLifetime(scope);
  Future<_SourceResult> loadSource(_SourcePage current) async {
    final request = current.next;
    if (request == null || current.buffer != null) {
      return (position: current, error: null);
    }
    try {
      lifetime.check();
      final result = await lifetime.wait(fetch(request, scope: scope));
      final info = result.pageInfo;
      final fingerprint = info.providerPageFingerprint;
      if (info.page != request.page.page ||
          current.fingerprints.contains(fingerprint) ||
          (info.hasMore &&
              ((info.nextCursor != null &&
                      info.nextCursor == request.page.cursor) ||
                  (result.items.isEmpty &&
                      (info.providerRawCount ?? 0) == 0)))) {
        throw requestFailure(ErrorCodes.paginationStalled);
      }

      return (
        position: (
          next: info.hasMore
              ? request.copyWith(
                  page: PageRequest(
                    page: info.page + 1,
                    pageSize: request.page.pageSize,
                    cursor: info.nextCursor,
                  ),
                )
              : null,
          buffer: result.copyWith(
            items: [
              for (final item in result.items)
                if (item.sourceCode == null)
                  item.copyWith(sourceCode: request.source)
                else
                  item,
            ],
          ),
          fingerprints: {...current.fingerprints, ?fingerprint},
        ),
        error: null,
      );
    } catch (failure) {
      final error = failure is CatalogException
          ? failure.error
          : requestFailure(ErrorCodes.catalogUnavailable).error;
      return (
        position: error.retryable
            ? current
            : (next: null, buffer: null, fingerprints: current.fingerprints),
        error: error.copyWith(
          message: '${request.source.value} ${error.message}',
        ),
      );
    }
  }

  final results = await Future.wait(sourcePages.map(loadSource));
  if (scope.isCancelled) throw requestFailure('Cancelled');
  final pages = results.map((item) => item.position.buffer).nonNulls.toList();
  final failures = results.map((item) => item.error).nonNulls.toList();
  if (pages.isEmpty && failures.isNotEmpty) {
    throw CatalogException(
      failures.where((error) => error.retryable).firstOrNull ?? failures.first,
    );
  }

  final items = <Playlist>[];
  final offsets = List.filled(results.length, 0);
  var nextSource = position?._nextSource ?? 0;
  var emptySources = 0;
  while (items.length < pageSize && emptySources < results.length) {
    final index = nextSource;
    nextSource = (nextSource + 1) % results.length;
    final available = results[index].position.buffer?.items ?? const [];
    if (offsets[index] == available.length) {
      emptySources++;
      continue;
    }
    items.add(available[offsets[index]++]);
    emptySources = 0;
  }

  final remaining = <_SourcePage>[
    for (final (index, result) in results.indexed)
      (
        next: result.position.next,
        buffer: _remainingBuffer(result.position.buffer, offsets[index]),
        fingerprints: result.position.fingerprints,
      ),
  ];
  return (
    page: CatalogPage(
      items: items,
      pageInfo: PageInfo(
        page: page,
        pageSize: pageSize,
        hasMore: remaining.any(
          (item) => item.next != null || item.buffer != null,
        ),
      ),
      fetchedAt: pages.firstOrNull?.fetchedAt ?? DateTime.now().toUtc(),
      stale: pages.any((item) => item.stale),
      warnings: [...failures, for (final result in pages) ...result.warnings],
    ),
    next: CatalogDiscoveryPosition._(remaining, nextSource),
  );
}

CatalogPage<Playlist>? _remainingBuffer(CatalogPage<Playlist>? page, int used) {
  if (page == null || used >= page.items.length) return null;
  return used == 0 ? page : page.copyWith(items: page.items.sublist(used));
}
