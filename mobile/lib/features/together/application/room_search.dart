import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/data/catalog/catalog_providers.dart';
import 'package:noramusic/features/catalog/application/catalog_search.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';

/// 房间点歌搜索结果状态：已加载曲目、加载中标记、错误信息与是否还有下一页。
class RoomSearchState {
  const RoomSearchState({
    this.tracks = const [],
    this.loading = false,
    this.error,
    this.hasMore = false,
  });
  final List<Track> tracks;
  final bool loading;
  final String? error;
  final bool hasMore;
}

/// 房间内歌曲搜索业务层：输入防抖、按 generation 丢弃过期结果、
/// 多源分页续查（nextPages/bufferedTracks 跨页透传）并按曲目 key 去重合并。
class RoomSearch extends Notifier<RoomSearchState> {
  Timer? _debounce;
  CancellationSignal? _cancel;
  int _generation = 0;
  String _query = '';
  String _source = 'kw';
  int _page = 0;
  Map<SourceCode, CatalogSearchPosition?>? _nextPages;
  Map<SourceCode, List<Track>> _bufferedTracks = const {};

  /// 初始为空状态；Provider 销毁时取消防抖计时器与进行中的搜索。
  @override
  RoomSearchState build() {
    ref.onDispose(() {
      _debounce?.cancel();
      _cancel?.cancel();
    });
    return const RoomSearchState();
  }

  /// 提交新查询：取消旧请求、递增 generation 并重置分页缓冲；
  /// 关键词非空时经 200ms 防抖再发起首屏搜索，避免逐字触发请求。
  void search(String query, String source) {
    _debounce?.cancel();
    _cancel?.cancel();
    _generation++;
    _query = query.trim();
    _source = source;
    _page = 0;
    _nextPages = null;
    _bufferedTracks = const {};
    state = const RoomSearchState();
    if (_query.isEmpty) return;
    _debounce = Timer(const Duration(milliseconds: 200), loadMore);
  }

  /// 加载下一页：12 秒超时并携带取消信号；结果落地前核对 generation、
  /// ref 挂载与取消状态，迟到或已取消的响应直接丢弃。
  Future<void> loadMore() async {
    if (_query.isEmpty || state.loading) return;
    final generation = _generation;
    final cancel = _cancel = CancellationSignal();
    final old = state.tracks;
    state = RoomSearchState(tracks: old, loading: true);
    try {
      final search = await searchCatalog(
        repository: ref.read(musicCatalogRepositoryProvider),
        request: SearchRequest(
          query: _query,
          source: SourceCode(_source),
          page: _page + 1,
        ),
        registeredSources: _source == 'all'
            ? ref.read(musicPlatformRegistryProvider).registeredSources
            : const [],
        nextPages: _nextPages,
        bufferedTracks: _bufferedTracks,
        scope: RequestScope(
          requestId: 'room-search-$generation-${_page + 1}',
          generation: generation,
          deadline: DateTime.now().toUtc().add(const Duration(seconds: 12)),
          cancellation: cancel,
        ),
      ).timeout(const Duration(seconds: 12));
      if (!ref.mounted || generation != _generation || cancel.isCancelled) {
        return;
      }
      _page++;
      _nextPages = search.nextPages;
      _bufferedTracks = search.bufferedTracks;
      state = RoomSearchState(
        tracks: {
          for (final track in [...old, ...search.page.tracks]) track.key: track,
        }.values.toList(),
        hasMore: search.page.pageInfo.hasMore,
      );
    } catch (_) {
      if (ref.mounted && generation == _generation && !cancel.isCancelled) {
        state = RoomSearchState(tracks: old, error: '搜索失败，请重试');
      }
    } finally {
      cancel.cancel();
    }
  }
}

/// 房间搜索 Provider：autoDispose 保证离开页面时中断进行中的搜索请求。
final roomSearchProvider =
    NotifierProvider.autoDispose<RoomSearch, RoomSearchState>(RoomSearch.new);
