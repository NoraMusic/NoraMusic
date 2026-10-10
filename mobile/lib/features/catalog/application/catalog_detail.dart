import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/data/catalog/catalog_providers.dart';
import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/track.dart';

/// 目录详情查询参数：实体标识（歌手/专辑）与每页曲目数量。
typedef CatalogDetailQuery = ({CatalogEntityKey key, int pageSize});

/// 目录详情页状态：实体信息、已加载曲目、分页游标与各加载阶段标志。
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

  /// 是否已有可展示的实体或曲目内容，决定出错时保留旧内容还是回落到空态。
  bool get hasContent => entity != null || tracks.isNotEmpty;
}

/// 按查询参数派生、可自动回收的目录详情状态入口。
final catalogDetailProvider = NotifierProvider.autoDispose
    .family<CatalogDetailController, CatalogDetailState, CatalogDetailQuery>(
      CatalogDetailController.new,
    );

/// 加载并分页歌手/专辑详情：用世代号与取消信号丢弃过期请求，避免翻页竞态串页。
final class CatalogDetailController extends Notifier<CatalogDetailState> {
  /// 绑定当前查询参数（实体标识与分页大小）的控制器实例。
  CatalogDetailController(this.query);

  final CatalogDetailQuery query;
  CancellationSignal? _cancel;
  int _generation = 0;
  bool _failedMore = false;

  /// 构建初始加载态并在微任务里发起首屏加载；组件销毁时递增世代号取消在途请求。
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

  /// 强制刷新当前实体与首页曲目，绕过缓存。
  Future<void> refresh() => _load(refresh: true);

  /// 重试上次失败的那一步：翻页失败则重翻，否则重取首屏。
  Future<void> retry() => _load(more: _failedMore);

  /// 追加加载下一页；正在加载、正在追加或无更多数据时直接返回，避免重复请求。
  Future<void> loadMore() {
    if (state.loading || state.loadingMore || state.pageInfo?.hasMore != true) {
      return Future<void>.value();
    }
    return _load(more: true);
  }

  /// 执行一次详情加载：按 more/refresh 组装分页并取消上一次请求，结果按 key 去重合并；
  /// 世代号或取消信号不匹配时丢弃结果，防止过期响应覆盖新页。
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

/// 把加载异常归一成可展示的 AppError；非目录异常兜底为可重试的网络错误。
AppError _catalogError(Object error) => error is CatalogException
    ? error.error
    : const AppError(
        code: ErrorCodes.catalogUnavailable,
        message: '目录加载失败，请重试',
        kind: AppErrorKind.network,
        retryable: true,
      );
