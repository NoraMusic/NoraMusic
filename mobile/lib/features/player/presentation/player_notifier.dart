import 'dart:async';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/features/discover/presentation/mock_discover_data.dart';

enum PlaybackMode { sequence, listLoop, shuffle, singleLoop }

final class PlayerState {
  const PlayerState({
    this.currentTrack,
    this.queue = const [],
    this.isPlaying = false,
    this.progress = 0,
    this.mode = PlaybackMode.sequence,
    this.rate = 1.0,
    this.favorites = const {},
    this.followedArtists = const {},
    this.savedCollections = const {},
    this.createdPlaylists = const [],
  });

  final MockTrack? currentTrack;
  final List<MockTrack> queue;
  final bool isPlaying;
  final int progress;
  final PlaybackMode mode;
  final double rate;
  final Set<String> favorites;
  final Set<String> followedArtists;
  final Set<String> savedCollections;
  final List<String> createdPlaylists;

  PlayerState copyWith({
    MockTrack? currentTrack,
    List<MockTrack>? queue,
    bool? isPlaying,
    int? progress,
    PlaybackMode? mode,
    double? rate,
    Set<String>? favorites,
    Set<String>? followedArtists,
    Set<String>? savedCollections,
    List<String>? createdPlaylists,
  }) => PlayerState(
    currentTrack: currentTrack ?? this.currentTrack,
    queue: queue ?? this.queue,
    isPlaying: isPlaying ?? this.isPlaying,
    progress: progress ?? this.progress,
    mode: mode ?? this.mode,
    rate: rate ?? this.rate,
    favorites: favorites ?? this.favorites,
    followedArtists: followedArtists ?? this.followedArtists,
    savedCollections: savedCollections ?? this.savedCollections,
    createdPlaylists: createdPlaylists ?? this.createdPlaylists,
  );

  bool get hasCurrentTrack => currentTrack != null;

  int get currentIndex {
    final current = currentTrack;
    if (current == null) return -1;
    return queue.indexWhere((t) => t.id == current.id);
  }
}

class PlayerNotifier extends Notifier<PlayerState> {
  Timer? _timer;

  @override
  PlayerState build() {
    ref.onDispose(() => _timer?.cancel());
    _tick();
    return const PlayerState();
  }

  void _tick() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!state.isPlaying || state.currentTrack == null) return;
      final next = state.progress + 1;
      final max = state.currentTrack!.duration.inSeconds;
      if (next >= max) {
        _autoNext();
      } else {
        state = state.copyWith(progress: next);
      }
    });
  }

  void _autoNext() {
    switch (state.mode) {
      case PlaybackMode.singleLoop:
        state = state.copyWith(progress: 0);
      case PlaybackMode.listLoop:
        next(loop: true);
      case PlaybackMode.shuffle:
        _playRandom();
      case PlaybackMode.sequence:
        next();
    }
  }

  void _playRandom() {
    if (state.queue.isEmpty) return;
    final nextIndex = Random().nextInt(state.queue.length);
    state = state.copyWith(currentTrack: state.queue[nextIndex], progress: 0);
  }

  void playTrack(MockTrack track, {List<MockTrack>? queue}) {
    state = state.copyWith(
      currentTrack: track,
      queue: queue ?? [track],
      isPlaying: true,
      progress: 0,
    );
  }

  void playQueue(List<MockTrack> queue, {MockTrack? startTrack}) {
    if (queue.isEmpty) return;
    final start = startTrack ?? queue.first;
    state = state.copyWith(
      currentTrack: start,
      queue: queue,
      isPlaying: true,
      progress: 0,
    );
  }

  void togglePlay() {
    if (state.currentTrack == null) return;
    state = state.copyWith(isPlaying: !state.isPlaying);
  }

  void pause() => state = state.copyWith(isPlaying: false);

  void resume() {
    if (state.currentTrack == null) return;
    state = state.copyWith(isPlaying: true);
  }

  void next({bool loop = false}) {
    final queue = state.queue;
    if (queue.isEmpty) return;
    final index = state.currentIndex;
    if (index < 0) {
      state = state.copyWith(
        currentTrack: queue.first,
        progress: 0,
        isPlaying: true,
      );
      return;
    }
    final nextIndex = index + 1;
    if (nextIndex < queue.length) {
      state = state.copyWith(
        currentTrack: queue[nextIndex],
        progress: 0,
        isPlaying: true,
      );
    } else if (loop) {
      state = state.copyWith(
        currentTrack: queue.first,
        progress: 0,
        isPlaying: true,
      );
    } else {
      state = state.copyWith(isPlaying: false, progress: 0);
    }
  }

  void prev() {
    final queue = state.queue;
    if (queue.isEmpty) return;
    final index = state.currentIndex;
    if (index <= 0) {
      state = state.copyWith(currentTrack: queue.first, progress: 0);
      return;
    }
    state = state.copyWith(
      currentTrack: queue[index - 1],
      progress: 0,
      isPlaying: true,
    );
  }

  void seekTo(double fraction) {
    final track = state.currentTrack;
    if (track == null) return;
    final seconds = (track.duration.inSeconds * fraction).toInt();
    state = state.copyWith(
      progress: seconds.clamp(0, track.duration.inSeconds),
    );
  }

  void seekSeconds(int seconds) {
    final track = state.currentTrack;
    if (track == null) return;
    state = state.copyWith(
      progress: seconds.clamp(0, track.duration.inSeconds),
    );
  }

  void cycleMode() {
    const modes = PlaybackMode.values;
    final nextIndex = (modes.indexOf(state.mode) + 1) % modes.length;
    state = state.copyWith(mode: modes[nextIndex]);
  }

  void setRate(double rate) {
    state = state.copyWith(rate: rate);
  }

  void toggleFav(String id) {
    final set = Set<String>.of(state.favorites);
    if (set.contains(id)) {
      set.remove(id);
    } else {
      set.add(id);
    }
    state = state.copyWith(favorites: set);
  }

  bool isFav(String id) => state.favorites.contains(id);

  void toggleFollow(String artistName) {
    final set = Set<String>.of(state.followedArtists);
    if (set.contains(artistName)) {
      set.remove(artistName);
    } else {
      set.add(artistName);
    }
    state = state.copyWith(followedArtists: set);
  }

  bool isFollowed(String artistName) =>
      state.followedArtists.contains(artistName);

  void toggleCollection(String id) {
    final set = Set<String>.of(state.savedCollections);
    if (set.contains(id)) {
      set.remove(id);
    } else {
      set.add(id);
    }
    state = state.copyWith(savedCollections: set);
  }

  bool isCollectionSaved(String id) => state.savedCollections.contains(id);

  /// 保存队列为自建歌单;名称为空或已存在时不重复创建,返回是否新建成功。
  bool createPlaylist(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty || state.createdPlaylists.contains(trimmed)) {
      return false;
    }
    state = state.copyWith(
      createdPlaylists: [...state.createdPlaylists, trimmed],
    );
    return true;
  }

  void removePlaylist(String name) {
    final next = state.createdPlaylists.where((item) => item != name).toList();
    if (next.length == state.createdPlaylists.length) return;
    state = state.copyWith(createdPlaylists: next);
  }

  void addToQueue(MockTrack track) {
    if (state.queue.any((t) => t.id == track.id)) return;
    state = state.copyWith(queue: [...state.queue, track]);
  }

  void removeFromQueue(String id) {
    final current = state.currentTrack;
    final newQueue = state.queue.where((t) => t.id != id).toList();
    if (current != null && current.id == id) {
      state = state.copyWith(
        queue: newQueue,
        currentTrack: newQueue.isEmpty ? null : newQueue.first,
        progress: 0,
      );
    } else {
      state = state.copyWith(queue: newQueue);
    }
  }

  void clearQueueKeepingCurrent() {
    final current = state.currentTrack;
    if (current == null) {
      state = state.copyWith(queue: const []);
      return;
    }
    state = state.copyWith(queue: [current]);
  }

  void playQueuedTrack(String id) {
    final track = state.queue.firstWhere((t) => t.id == id);
    state = state.copyWith(currentTrack: track, progress: 0, isPlaying: true);
  }

  void playNext(MockTrack track) {
    final current = state.currentTrack;
    if (current != null && current.id == track.id) return;
    final queue = List<MockTrack>.of(state.queue);
    final currentIndex = state.currentIndex;
    queue.removeWhere((t) => t.id == track.id);
    final insertIndex = currentIndex < 0 ? 0 : currentIndex + 1;
    queue.insert(insertIndex.clamp(0, queue.length), track);
    state = state.copyWith(queue: queue);
  }
}

final playerProvider = NotifierProvider<PlayerNotifier, PlayerState>(
  PlayerNotifier.new,
);
