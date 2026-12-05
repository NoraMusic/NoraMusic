import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/data/catalog/catalog_providers.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/features/catalog/application/catalog_discovery.dart';
import 'package:noramusic/features/catalog/application/catalog_feed.dart';

final discoverSupportsChartsProvider = Provider.family<bool, String>((
  ref,
  source,
) {
  final repository = ref.watch(musicCatalogRepositoryProvider);
  if (source != 'all') {
    return repository.capabilities(SourceCode(source)).charts;
  }
  return discoverySources(
    repository,
    ref.watch(musicPlatformRegistryProvider).registeredSources,
    (capabilities) => capabilities.charts,
  ).isNotEmpty;
});

/// 发现页「私人漫游」状态：从当前选中音源的热门歌单与榜单中抽样并打乱曲目。
@immutable
class DiscoverRoamingState {
  const DiscoverRoamingState({
    this.tracks = const [],
    this.currentIndex = 0,
    this.loading = false,
    this.errorMessage,
  });

  final List<Track> tracks;
  final int currentIndex;
  final bool loading;
  final String? errorMessage;

  Track? get currentTrack =>
      tracks.isEmpty ? null : tracks[currentIndex % tracks.length];

  DiscoverRoamingState copyWith({
    List<Track>? tracks,
    int? currentIndex,
    bool? loading,
    String? errorMessage,
    bool clearError = false,
  }) => DiscoverRoamingState(
    tracks: tracks ?? this.tracks,
    currentIndex: currentIndex ?? this.currentIndex,
    loading: loading ?? this.loading,
    errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
  );
}

class DiscoverRoamingNotifier extends Notifier<DiscoverRoamingState> {
  DiscoverRoamingNotifier(this.feedSource);

  final String feedSource;
  final _random = math.Random();
  bool _fetching = false;
  int _generation = 0;

  @override
  DiscoverRoamingState build() {
    final hotState = ref.watch(
      catalogFeedProvider(
        recommendationsQuery(feedSource, CatalogSort.hot, maxPages: 3),
      ),
    );
    final chartState = ref.watch(discoverSupportsChartsProvider(feedSource))
        ? ref.watch(catalogFeedProvider(chartsQuery(feedSource)))
        : const CatalogFeedState(loading: false);

    final hasCandidates =
        hotState.playlists.isNotEmpty || chartState.playlists.isNotEmpty;
    final feedsLoading = hotState.loading || chartState.loading;
    final canStart = hasCandidates && (feedSource != 'all' || !feedsLoading);

    if (stateOrNull case final existing?) {
      if (existing.tracks.isEmpty &&
          existing.errorMessage == null &&
          !_fetching &&
          canStart) {
        _fetching = true;
        Future.microtask(
          () => _loadPool(
            hotPlaylists: hotState.playlists,
            charts: chartState.playlists,
            replace: true,
          ),
        );
        return existing.copyWith(loading: true);
      }
      if (existing.tracks.isEmpty && !feedsLoading && !_fetching) {
        return existing.copyWith(
          loading: false,
          errorMessage:
              existing.errorMessage ??
              hotState.error?.message ??
              chartState.error?.message,
        );
      }
      return existing;
    }

    if (canStart) {
      _fetching = true;
      Future.microtask(
        () => _loadPool(
          hotPlaylists: hotState.playlists,
          charts: chartState.playlists,
          replace: true,
        ),
      );
      return const DiscoverRoamingState(loading: true);
    }

    return DiscoverRoamingState(
      loading: feedsLoading,
      errorMessage: feedsLoading
          ? null
          : (hotState.error?.message ?? chartState.error?.message),
    );
  }

  /// 切换到下一首漫游曲目，返回切换后的曲目；接近队尾时后台补拉。
  Track? nextTrack() {
    final tracks = state.tracks;
    if (tracks.isEmpty) return null;
    final nextIndex = (state.currentIndex + 1) % tracks.length;
    state = state.copyWith(currentIndex: nextIndex);
    if (tracks.length - nextIndex <= 4) {
      unawaited(refillInBackground());
    }
    return state.currentTrack;
  }

  /// 切换到上一首漫游曲目，返回切换后的曲目。
  Track? previousTrack() {
    final tracks = state.tracks;
    if (tracks.isEmpty) return null;
    final prevIndex = (state.currentIndex - 1 + tracks.length) % tracks.length;
    state = state.copyWith(currentIndex: prevIndex);
    return state.currentTrack;
  }

  /// 跟随播放器当前曲目同步漫游卡位置（例如底部迷你播放条切歌或播完自动下一首）。
  void syncToTrack(SongKey key) {
    final tracks = state.tracks;
    if (tracks.isEmpty) return;
    final index = tracks.indexWhere((track) => track.key == key);
    if (index == -1 || index == state.currentIndex) return;
    state = state.copyWith(currentIndex: index);
    if (tracks.length - index <= 4) {
      unawaited(refillInBackground());
    }
  }

  /// 主动换一批漫游曲目（用于下拉刷新或出错重试）。
  Future<void> refresh() async {
    final hotState = ref.read(
      catalogFeedProvider(
        recommendationsQuery(feedSource, CatalogSort.hot, maxPages: 3),
      ),
    );
    final charts = _readCharts();
    await _loadPool(
      hotPlaylists: hotState.playlists,
      charts: charts,
      replace: true,
    );
  }

  Future<void> refillInBackground() async {
    if (_fetching) return;
    final hotState = ref.read(
      catalogFeedProvider(
        recommendationsQuery(feedSource, CatalogSort.hot, maxPages: 3),
      ),
    );
    final charts = _readCharts();
    await _loadPool(
      hotPlaylists: hotState.playlists,
      charts: charts,
      replace: false,
    );
  }

  List<Playlist> _readCharts() =>
      ref.read(discoverSupportsChartsProvider(feedSource))
      ? ref.read(catalogFeedProvider(chartsQuery(feedSource))).playlists
      : const [];

  Future<void> _loadPool({
    required List<Playlist> hotPlaylists,
    required List<Playlist> charts,
    required bool replace,
  }) async {
    if (_fetching && !replace) return;
    final picked = _pickCandidates(hotPlaylists, charts);
    if (picked.isEmpty) {
      _fetching = false;
      if (replace && ref.mounted) {
        state = state.copyWith(loading: false);
      }
      return;
    }

    _fetching = true;
    final generation = ++_generation;
    if (replace && state.tracks.isEmpty && ref.mounted) {
      state = state.copyWith(loading: true, clearError: true);
    }

    try {
      final loader = ref.read(playlistPlaybackLoaderProvider);
      final batches = await Future.wait([
        for (final playlist in picked)
          loader(
            playlist.sourceCode ?? SourceCode(feedSource),
            playlist.id,
          ).catchError((_) => const <Track>[]),
      ]);
      if (!ref.mounted || generation != _generation) return;

      final merged = <Track>[];
      final seen = <SongKey>{};
      if (!replace) {
        for (final track in state.tracks) {
          if (seen.add(track.key)) merged.add(track);
        }
      }

      final fresh = <Track>[];
      for (final batch in batches) {
        for (final track in feedSource == 'all' ? batch.take(12) : batch) {
          if (seen.add(track.key)) fresh.add(track);
        }
      }
      fresh.shuffle(_random);

      // 优先把有封面 URL 的曲目排到前面，确保漫游首帧就有高清封面。
      fresh.sort((a, b) {
        final aHasCover = a.coverUrl != null ? 0 : 1;
        final bHasCover = b.coverUrl != null ? 0 : 1;
        return aHasCover.compareTo(bHasCover);
      });
      // 同为有封面的曲目再次局部打乱，保持每次刷新都随机。
      final withCoverCount = fresh.indexWhere(
        (track) => track.coverUrl == null,
      );
      final shuffleEnd = withCoverCount == -1 ? fresh.length : withCoverCount;
      if (shuffleEnd > 1) {
        final head = fresh.sublist(0, shuffleEnd)..shuffle(_random);
        fresh.replaceRange(0, shuffleEnd, head);
      }

      merged.addAll(fresh);
      if (merged.isEmpty) {
        state = state.copyWith(
          loading: false,
          errorMessage: '暂无可漫游的歌曲，请重试',
        );
        return;
      }

      state = DiscoverRoamingState(
        tracks: merged,
        currentIndex: replace ? 0 : state.currentIndex,
        loading: false,
      );
    } catch (_) {
      if (!ref.mounted || generation != _generation) return;
      state = state.copyWith(
        loading: false,
        errorMessage: state.tracks.isEmpty ? '漫游加载失败，请重试' : null,
      );
    } finally {
      if (generation == _generation) {
        _fetching = false;
      }
    }
  }

  List<Playlist> _pickCandidates(
    List<Playlist> hotPlaylists,
    List<Playlist> charts,
  ) {
    final seenIds = <(SourceCode?, String)>{};
    if (feedSource == 'all') {
      final grouped = <SourceCode, List<Playlist>>{};
      for (final item in [...hotPlaylists.take(12), ...charts]) {
        final source = item.sourceCode;
        if (source != null && seenIds.add((source, item.id))) {
          (grouped[source] ??= []).add(item);
        }
      }
      // 每个平台最多选一个歌单，避免少数平台的长歌单填满曲目池。
      if (grouped.length > 1) {
        final pools = grouped.values.toList()..shuffle(_random);
        return [
          for (final pool in pools.take(4)) pool[_random.nextInt(pool.length)],
        ];
      }
      seenIds.clear();
    }

    final result = <Playlist>[];

    void pickOne(List<Playlist> pool, int cap) {
      if (pool.isEmpty) return;
      final candidates = pool.take(cap).toList()..shuffle(_random);
      for (final item in candidates) {
        if (seenIds.add((item.sourceCode, item.id))) {
          result.add(item);
          return;
        }
      }
    }

    pickOne(hotPlaylists, 8);
    pickOne(charts, 5);
    if (result.length < 2) {
      pickOne(hotPlaylists, 12);
    }
    return result;
  }
}

final discoverRoamingProvider = NotifierProvider.autoDispose
    .family<DiscoverRoamingNotifier, DiscoverRoamingState, String>(
      DiscoverRoamingNotifier.new,
    );
