import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/data/catalog/catalog_providers.dart';
import 'package:noramusic/features/catalog/application/catalog_search.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';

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

class RoomSearch extends Notifier<RoomSearchState> {
  Timer? _debounce;
  CancellationSignal? _cancel;
  int _generation = 0;
  String _query = '';
  String _source = 'kw';
  int _page = 0;
  Map<SourceCode, int?>? _nextPages;
  Map<SourceCode, List<Track>> _bufferedTracks = const {};

  @override
  RoomSearchState build() {
    ref.onDispose(() {
      _debounce?.cancel();
      _cancel?.cancel();
    });
    return const RoomSearchState();
  }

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

final roomSearchProvider =
    NotifierProvider.autoDispose<RoomSearch, RoomSearchState>(RoomSearch.new);
