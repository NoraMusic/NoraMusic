import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/data/catalog/catalog_providers.dart';
import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/track.dart';

typedef CatalogDetailQuery = ({CatalogEntityKey key, int pageSize});

final class CatalogDetailState {
  const CatalogDetailState({
    this.entity,
    this.tracks = const [],
    this.pageInfo,
    this.loading = true,
    this.loadingMore = false,
    this.error,
    this.stale = false,
    this.fetchedAt,
  });

  final Object? entity;
  final List<Track> tracks;
  final PageInfo? pageInfo;
  final bool loading;
  final bool loadingMore;
  final AppError? error;
  final bool stale;
  final DateTime? fetchedAt;

  bool get hasContent => entity != null || tracks.isNotEmpty;
}

final catalogDetailProvider = NotifierProvider.autoDispose
    .family<CatalogDetailController, CatalogDetailState, CatalogDetailQuery>(
      CatalogDetailController.new,
    );

final class CatalogDetailController extends Notifier<CatalogDetailState> {
  CatalogDetailController(this.query);

  final CatalogDetailQuery query;
  CancellationSignal? _cancel;
  int _generation = 0;
  bool _failedMore = false;

  @override
  CatalogDetailState build() {
    ref.watch(musicCatalogRepositoryProvider);
    final generation = ++_generation;
    ref.onDispose(() {
      _generation++;
      _cancel?.cancel();
    });
    unawaited(
      Future<void>.microtask(() {
        if (ref.mounted && generation == _generation) _load();
      }),
    );
    return const CatalogDetailState();
  }

  Future<void> refresh() => _load(refresh: true);

  Future<void> retry() => _load(more: _failedMore);

  Future<void> loadMore() {
    if (state.loading || state.loadingMore || state.pageInfo?.hasMore != true) {
      return Future<void>.value();
    }
    return _load(more: true);
  }

  Future<void> _load({bool more = false, bool refresh = false}) async {
    if (!ref.mounted) return;
    _cancel?.cancel();
    final cancel = _cancel = CancellationSignal();
    final generation = ++_generation;
    final page = more ? (state.pageInfo?.page ?? 0) + 1 : 1;
    final scope = RequestScope(
      requestId: 'catalog-detail-${query.key.kind.name}-$generation',
      generation: generation,
      cancellation: cancel,
      forceRefresh: refresh,
      deadline: DateTime.now().toUtc().add(const Duration(seconds: 15)),
    );
    final previous = state;
    state = CatalogDetailState(
      entity: previous.entity,
      tracks: previous.tracks,
      pageInfo: previous.pageInfo,
      loading: !more,
      loadingMore: more,
      stale: previous.stale,
      fetchedAt: previous.fetchedAt,
    );
    try {
      final repository = ref.read(musicCatalogRepositoryProvider);
      late final Object? entity;
      late final CatalogPage<Track> pageResult;
      switch (query.key.kind) {
        case CatalogEntityKind.artist:
          entity = more
              ? previous.entity
              : await repository.artist(query.key, scope: scope);
          pageResult = await repository.artistTracks(
            query.key,
            PageRequest(page: page, pageSize: query.pageSize),
            scope: scope,
          );
        case CatalogEntityKind.album:
          entity = more
              ? previous.entity
              : await repository.album(query.key, scope: scope);
          pageResult = await repository.albumTracks(
            query.key,
            PageRequest(page: page, pageSize: query.pageSize),
            scope: scope,
          );
        default:
          throw const CatalogException(
            AppError(
              code: ErrorCodes.catalogUnsupported,
              message: '该目录详情暂不支持分页加载',
              kind: AppErrorKind.unsupported,
              retryable: false,
            ),
          );
      }
      if (!ref.mounted || generation != _generation || cancel.isCancelled) {
        return;
      }
      final tracks = <String, Track>{
        if (more)
          for (final item in previous.tracks) item.key.toString(): item,
        for (final item in pageResult.items) item.key.toString(): item,
      };
      state = CatalogDetailState(
        entity: entity,
        tracks: List.unmodifiable(tracks.values),
        pageInfo: pageResult.pageInfo,
        loading: false,
        stale: pageResult.stale,
        fetchedAt: pageResult.fetchedAt,
      );
    } catch (error) {
      if (!ref.mounted || generation != _generation || cancel.isCancelled) {
        return;
      }
      _failedMore = more;
      state = CatalogDetailState(
        entity: previous.entity,
        tracks: previous.tracks,
        pageInfo: previous.pageInfo,
        loading: false,
        error: _catalogError(error),
        stale: previous.hasContent,
        fetchedAt: previous.fetchedAt,
      );
    } finally {
      cancel.cancel();
    }
  }
}

AppError _catalogError(Object error) => error is CatalogException
    ? error.error
    : const AppError(
        code: ErrorCodes.catalogUnavailable,
        message: '目录加载失败，请重试',
        kind: AppErrorKind.network,
        retryable: true,
      );
