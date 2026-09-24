import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import '../data/mock_data.dart';
import '../data/models.dart';

class AppState extends ChangeNotifier {
  String themeMode = 'dark';
  bool ambient = true;
  double fontScale = 1.0;
  bool loggedIn = false;
  bool csConnected = true;

  PlaybackContext _playback = PlaybackContext(
    id: 'queue',
    title: '播放队列',
    songIds: const [],
  );
  PlaybackContext get playbackContext => _playback;
  List<String> get queue => _playback.songIds;
  int get queueIndex => _playback.currentIndex;
  int get mode => _playback.mode.index;
  Song? get currentSong => queueIndex < 0 || queueIndex >= queue.length
      ? null
      : findSong(queue[queueIndex]);
  bool playing = false;
  double progress = 0;
  double rate = 1.0;
  Timer? _timer;
  String? _priorityNext;
  final Random _random = Random();

  final Set<String> favorites = SONGS.map((s) => s.id).toSet();
  final Map<String, Playlist> savedCollections = {};
  final Set<String> followedArtists = {};
  final List<DownloadTask> dlTasks = [
    DownloadTask(findSong('s01')!.id, '无损', '32.4MB', 100, DlStatus.done),
    DownloadTask(findSong('s03')!.id, '高品质', '9.8MB', 64, DlStatus.downloading),
    DownloadTask(findSong('s09')!.id, '无损', '38.1MB', 23, DlStatus.downloading),
    DownloadTask(findSong('s13')!.id, '标准', '5.2MB', 0, DlStatus.paused),
  ];

  List<String> searchHistory = ['周杰伦', '海阔天空', '起风了'];
  String discoverSrc = 'all';
  String searchSrc = 'all';
  String ltSrc = 'all';
  Song? actionSong;

  // Private copies materialize fixture tracks once, including correct counts.
  final List<Playlist> userPl = [
    for (final pl in USER_PL_FALLBACK)
      pl.copyWith(songIds: songIdsOf(PLU_DEMO[pl.id] ?? pl.songIds)),
  ];

  final Map<String, RoomSession> rooms = {
    for (final room in ROOMS)
      room.code: RoomSession(
        name: room.name,
        code: room.code,
        type: 'multi',
        needApproval: true,
        allowInvite: true,
        members: room.members,
        owner: '乐小星',
        isOwner: false,
      ),
  };
  final List<String> _recentRoomCodes = ROOMS.map((r) => r.code).toList();
  List<RoomSession> get recentRooms => _recentRoomCodes
      .map((code) => rooms[code])
      .whereType<RoomSession>()
      .toList();
  RoomSession? currentRoom;

  void refresh() => notifyListeners();

  bool isDownloaded(String id) => dlTasks.any(
    (t) => t.songId == findSong(id)?.id && t.status == DlStatus.done,
  );

  bool isFav(String id) => favorites.contains(findSong(id)?.id);

  void toggleFav(String id) {
    final key = findSong(id)?.id;
    if (key == null) return;
    if (!favorites.remove(key)) favorites.add(key);
    notifyListeners();
  }

  void removeFavorites(Iterable<String> ids) {
    favorites.removeAll(songIdsOf(ids));
    notifyListeners();
  }

  void toggleCollection(Playlist collection) {
    if (savedCollections.remove(collection.id) == null) {
      savedCollections[collection.id] = collection.copyWith(
        songIds: songIdsOf(collection.songIds),
      );
    }
    notifyListeners();
  }

  void toggleFollow(String artist) {
    if (!followedArtists.remove(artist)) followedArtists.add(artist);
    notifyListeners();
  }

  void addDownloads(
    Iterable<String> ids, {
    String quality = '高品质',
    String size = '9.6MB',
  }) {
    for (final id in songIdsOf(ids)) {
      if (dlTasks.any((t) => t.songId == id)) continue;
      dlTasks.add(DownloadTask(id, quality, size, 0, DlStatus.downloading));
    }
    notifyListeners();
  }

  void setTheme(String m) {
    themeMode = m;
    notifyListeners();
  }

  void setAmbient(bool v) {
    ambient = v;
    notifyListeners();
  }

  void setFontScale(double v) {
    fontScale = v;
    notifyListeners();
  }

  void playQueue(
    Iterable<Song> songs, {
    String contextId = 'manual',
    String contextTitle = '播放队列',
    int startIndex = 0,
  }) {
    final items = songs.toList();
    if (items.isEmpty) return;
    final selected = items[startIndex.clamp(0, items.length - 1)].id;
    final ids = songIdsOf(items.map((s) => s.id));
    if (ids.isEmpty) return;
    _priorityNext = null;
    _playback = PlaybackContext(
      id: contextId,
      title: contextTitle,
      songIds: ids,
      currentIndex: max(0, ids.indexOf(selected)),
      mode: _playback.mode,
    );
    _startTrack();
  }

  // Standalone selections replace the context; queue selections retain it.
  void playSong(Song song) =>
      playQueue([song], contextId: 'song:${song.id}', contextTitle: song.title);

  void playQueuedSong(String id) {
    final index = queue.indexOf(findSong(id)?.id ?? '');
    if (index < 0) return;
    _playback = _playback.copyWith(currentIndex: index);
    _startTrack();
  }

  void togglePlay() {
    if (currentSong == null) {
      if (queue.isEmpty) {
        playSong(SONGS.first);
      } else {
        _playback = _playback.copyWith(currentIndex: 0);
        _startTrack();
      }
      return;
    }
    playing = !playing;
    if (playing) {
      if (progress >= currentSong!.duration) progress = 0;
      _startTimer();
    } else {
      _stopTimer();
    }
    notifyListeners();
  }

  void cycleMode() => setPlaybackMode(PlaybackMode.values[(mode + 1) % 4]);

  void setPlaybackMode(PlaybackMode mode) {
    _playback = _playback.copyWith(mode: mode);
    notifyListeners();
  }

  void setRate(double r) {
    if (!r.isFinite || r <= 0) return;
    rate = r;
    notifyListeners();
  }

  void seekTo(double fraction) {
    final song = currentSong;
    if (song == null || !fraction.isFinite) return;
    progress = fraction.clamp(0.0, 1.0).toDouble() * song.duration;
    notifyListeners();
  }

  void next() => _step(1);
  void prev() => _step(-1);

  bool enqueueSong(Song song) {
    if (queue.contains(song.id)) return false;
    _playback = _playback.copyWith(songIds: [...queue, song.id]);
    notifyListeners();
    return true;
  }

  bool playNext(Song song) {
    if (currentSong?.id == song.id) return false;
    final items = List<String>.of(queue);
    final active = currentSong?.id;
    items.remove(song.id);
    final index = active == null ? -1 : items.indexOf(active);
    items.insert(index + 1, song.id);
    _priorityNext = song.id;
    _playback = _playback.copyWith(songIds: items, currentIndex: index);
    notifyListeners();
    return true;
  }

  void removeFromQueue(String id) {
    final index = queue.indexOf(findSong(id)?.id ?? '');
    if (index < 0) return;
    if (queue[index] == _priorityNext) _priorityNext = null;
    final items = List<String>.of(queue)..removeAt(index);
    if (items.isEmpty) {
      _playback = _playback.copyWith(songIds: [], currentIndex: -1);
      playing = false;
      progress = 0;
      _stopTimer();
    } else {
      final nextIndex = index < queueIndex
          ? queueIndex - 1
          : min(queueIndex, items.length - 1);
      final removedCurrent = index == queueIndex;
      _playback = _playback.copyWith(songIds: items, currentIndex: nextIndex);
      if (removedCurrent) progress = 0;
    }
    notifyListeners();
  }

  void clearQueueKeepingCurrent() {
    _priorityNext = null;
    final song = currentSong;
    _playback = _playback.copyWith(
      songIds: song == null ? [] : [song.id],
      currentIndex: song == null ? -1 : 0,
    );
    notifyListeners();
  }

  void addSongsToPlaylist(String playlistId, Iterable<String> ids) {
    final index = userPl.indexWhere((p) => p.id == playlistId);
    if (index < 0) return;
    final pl = userPl[index];
    userPl[index] = pl.copyWith(songIds: songIdsOf([...pl.songIds, ...ids]));
    notifyListeners();
  }

  String newRoomCode() {
    String code;
    do {
      code = (100000 + _random.nextInt(900000)).toString();
    } while (rooms.containsKey(code));
    return code;
  }

  void enterRoom(RoomSession room) {
    currentRoom = room.copyWith();
    rooms[room.code] = currentRoom!;
    _recentRoomCodes.remove(room.code);
    _recentRoomCodes.insert(0, room.code);
    notifyListeners();
  }

  bool joinRoom(String code) {
    final room = rooms[code];
    if (room == null) return false;
    enterRoom(room);
    return true;
  }

  void updateRoom({
    required String name,
    required bool needApproval,
    required bool allowInvite,
  }) {
    final room = currentRoom;
    if (room == null || !room.isOwner || name.trim().isEmpty) return;
    enterRoom(
      room.copyWith(
        name: name.trim(),
        needApproval: needApproval,
        allowInvite: allowInvite,
      ),
    );
  }

  void leaveRoom({bool dissolve = false}) {
    if (dissolve && currentRoom?.isOwner == true) {
      rooms.remove(currentRoom!.code);
      _recentRoomCodes.remove(currentRoom!.code);
    }
    currentRoom = null;
    notifyListeners();
  }

  void removeRecentRoom(String code) {
    _recentRoomCodes.remove(code);
    notifyListeners();
  }

  void clearRecentRooms() {
    _recentRoomCodes.clear();
    notifyListeners();
  }

  void _startTrack() {
    if (currentSong == null) return;
    if (currentSong!.id == _priorityNext) _priorityNext = null;
    playing = true;
    progress = 0;
    _startTimer();
    notifyListeners();
  }

  void _step(int direction, {bool automatic = false}) {
    if (queue.isEmpty) return;
    int index;
    final priorityIndex = _priorityNext == null
        ? -1
        : queue.indexOf(_priorityNext!);
    if (direction > 0 && priorityIndex >= 0) {
      index = priorityIndex;
      _priorityNext = null;
    } else if (automatic && _playback.mode == PlaybackMode.repeatOne) {
      index = queueIndex;
    } else if (_playback.mode == PlaybackMode.shuffle && queue.length > 1) {
      index =
          (max(0, queueIndex) + 1 + _random.nextInt(queue.length - 1)) %
          queue.length;
    } else {
      index = queueIndex + direction;
      if (index < 0 || index >= queue.length) {
        if (_playback.mode == PlaybackMode.sequential) {
          if (direction > 0) {
            playing = false;
            progress = currentSong?.duration.toDouble() ?? 0;
            _stopTimer();
            notifyListeners();
          }
          return;
        }
        index = index < 0 ? queue.length - 1 : 0;
      }
    }
    _playback = _playback.copyWith(currentIndex: index);
    _startTrack();
  }

  void _startTimer() {
    _stopTimer();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      final song = currentSong;
      if (!playing || song == null) return;
      progress += rate;
      if (progress >= song.duration) {
        _step(1, automatic: true);
      } else {
        notifyListeners();
      }
    });
  }

  void _stopTimer() {
    _timer?.cancel();
    _timer = null;
  }

  @override
  void dispose() {
    _stopTimer();
    super.dispose();
  }
}

final appState = AppState();
