import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/core/logging/app_logger_provider.dart';
import 'package:noramusic/core/services/service_support.dart';
import 'package:noramusic/data/cloud/sync_queue.dart';
import 'package:noramusic/data/services/system_repository.dart';
import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/models/comments.dart';
import 'package:noramusic/domain/models/lyrics.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/services/source_switch_coordinator.dart';
import 'package:noramusic/features/settings/presentation/settings_state.dart';
import 'package:noramusic/features/library/application/library_persistence.dart';
import 'package:noramusic/features/library/application/local_music.dart';
import 'package:noramusic/features/library/application/listening_history.dart';
import 'package:noramusic/features/player/domain/playback_queue_item.dart';
import 'package:noramusic/features/player/domain/playback_session.dart';
import 'package:noramusic/features/player/domain/track_transition.dart';
import 'package:noramusic/features/player/application/playback_session_store.dart';
import 'package:noramusic/features/player/application/playback_session_backup.dart';
import 'package:noramusic/features/player/application/audio_playback_service.dart';
import 'package:noramusic/features/player/application/audio_cache_providers.dart';
import 'package:noramusic/features/player/application/remote_playback_output.dart';
import 'package:noramusic/features/player/application/playback_prefetch_coordinator.dart';
import 'package:just_audio/just_audio.dart';

export 'package:noramusic/features/player/domain/playback_session.dart'
    show PlaybackMode;

/// 播放器界面的不可变状态快照,承载播放队列、曲库曲目、歌词评论、进度与曲库收藏等数据。
final class PlayerState {
  /// 创建播放器状态;所有字段均有默认值,未开始播放时即为此空白状态。
  const PlayerState({
    this.currentTrack,
    this.catalogTrack,
    this.resourceTrack,
    this.catalogTracks = const {},
    this.queue = const [],
    this.isPlaying = false,
    this.isLoading = false,
    this.playbackError,
    this.lyrics,
    this.lyricsLoading = false,
    this.lyricsError,
    this.comments,
    this.commentsLoading = false,
    this.commentsError,
    this.commentsSort = CommentSort.hot,
    this.progress = 0,
    this.playbackPosition,
    this.playbackDuration,
    this.mode = PlaybackMode.sequence,
    this.rate = 1.0,
    this.volume = 1.0,
    this.favorites = const {},
    this.favoriteAddedAt = const {},
    this.favoriteCatalogTracks = const {},
    this.followedArtists = const {},
    this.savedCollections = const {},
    this.createdPlaylists = const [],
    this.recentTracks = const [],
  });

  /// 播放队列中当前条目(本地直放条目或曲目录入条目)。
  final PlaybackQueueItem? currentTrack;

  /// 当前播放的曲库标准曲目;非曲库播放(如本地文件直放)时为 null。
  final Track? catalogTrack;

  /// 解析后实际驱动播放的资源曲目,可能与曲库曲目来自不同音源。
  final Track? resourceTrack;

  /// 队列条目 id 到曲库曲目的映射,切歌时据此恢复曲目录入身份。
  final Map<String, Track> catalogTracks;

  /// 队列中除当前曲目外的曲库曲目列表,供投屏/预取构建后续播放序列。
  List<Track> get catalogQueue => [
    for (final item in queue)
      if (item.id != currentTrack?.id && catalogTracks[item.id] != null)
        catalogTracks[item.id]!,
  ];

  /// 当前播放队列。
  final List<PlaybackQueueItem> queue;

  /// 是否正在播放。
  final bool isPlaying;

  /// 是否正在解析资源或缓冲加载。
  final bool isLoading;

  /// 播放失败提示文案;为 null 表示无错误。
  final String? playbackError;

  /// 当前曲目的歌词文档。
  final LyricsDocument? lyrics;

  /// 歌词是否加载中。
  final bool lyricsLoading;

  /// 歌词加载失败提示文案。
  final String? lyricsError;

  /// 当前曲目的评论文档。
  final CommentsDocument? comments;

  /// 评论是否加载中。
  final bool commentsLoading;

  /// 评论加载失败提示文案。
  final String? commentsError;

  /// 评论当前的排序方式。
  final CommentSort commentsSort;

  /// 粗粒度播放进度(秒),供进度条等非精确场景使用。
  final int progress;

  /// 精确播放位置,供歌词等对时间线敏感的界面使用。
  final Duration? playbackPosition;

  /// 音频资源提供的精确总时长;为 null 时回退到曲目元数据时长。
  final Duration? playbackDuration;

  /// 时间线以已加载资源为准,其次才是曲库曲目或队列条目的时长提示。
  Duration? get duration {
    final value =
        playbackDuration ??
        (catalogTrack != null
            ? catalogTrack!.duration
            : currentTrack?.duration);
    return value != null && value > Duration.zero ? value : null;
  }

  /// 当前播放模式。
  final PlaybackMode mode;

  /// 播放倍速。
  final double rate;

  /// 播放音量(0~1)。
  final double volume;

  /// 已收藏曲目的 key 集合（按最新收藏在前排序）。
  final Set<String> favorites;

  /// 已收藏曲目 key 到收藏时间戳（毫秒）的映射，用于持久化与跨端同步排序。
  final Map<String, int> favoriteAddedAt;

  /// 收藏曲目 id 到曲库曲目元数据的映射,保证仅收藏未播放时也能落库展示。
  final Map<String, Track> favoriteCatalogTracks;

  /// 已关注的歌手名集合。
  final Set<String> followedArtists;

  /// 已收藏的歌单/合集 id 集合。
  final Set<String> savedCollections;

  /// 用户自建歌单名称列表。
  final List<String> createdPlaylists;

  /// 最近播放曲目列表(最多 200 条)。
  final List<Track> recentTracks;

  /// 复制并替换部分字段;clearXxx 参数用于显式清空可空字段(copyWith 无法区分"未传"与"传 null")。
  PlayerState copyWith({
    PlaybackQueueItem? currentTrack,
    bool clearCurrentTrack = false,
    Track? catalogTrack,
    Track? resourceTrack,
    bool clearResourceTrack = false,
    bool clearCatalogTrack = false,
    Map<String, Track>? catalogTracks,
    List<PlaybackQueueItem>? queue,
    bool? isPlaying,
    bool? isLoading,
    String? playbackError,
    bool clearPlaybackError = false,
    LyricsDocument? lyrics,
    bool? lyricsLoading,
    String? lyricsError,
    bool clearLyrics = false,
    CommentsDocument? comments,
    bool? commentsLoading,
    String? commentsError,
    bool clearComments = false,
    CommentSort? commentsSort,
    int? progress,
    Duration? playbackPosition,
    Duration? playbackDuration,
    bool clearPlaybackDuration = false,
    PlaybackMode? mode,
    double? rate,
    double? volume,
    Set<String>? favorites,
    Map<String, int>? favoriteAddedAt,
    Map<String, Track>? favoriteCatalogTracks,
    Set<String>? followedArtists,
    Set<String>? savedCollections,
    List<String>? createdPlaylists,
    List<Track>? recentTracks,
  }) => PlayerState(
    currentTrack: clearCurrentTrack ? null : currentTrack ?? this.currentTrack,
    catalogTrack: clearCatalogTrack
        ? null
        : (catalogTrack ?? this.catalogTrack),
    resourceTrack: clearResourceTrack
        ? null
        : resourceTrack ?? this.resourceTrack,
    catalogTracks: catalogTracks ?? this.catalogTracks,
    queue: queue ?? this.queue,
    isPlaying: isPlaying ?? this.isPlaying,
    isLoading: isLoading ?? this.isLoading,
    playbackError: clearPlaybackError
        ? null
        : (playbackError ?? this.playbackError),
    lyrics: clearLyrics ? null : (lyrics ?? this.lyrics),
    lyricsLoading: lyricsLoading ?? this.lyricsLoading,
    lyricsError: clearLyrics ? null : (lyricsError ?? this.lyricsError),
    comments: clearComments ? null : (comments ?? this.comments),
    commentsLoading: commentsLoading ?? this.commentsLoading,
    commentsError: clearComments ? null : (commentsError ?? this.commentsError),
    commentsSort: commentsSort ?? this.commentsSort,
    progress: progress ?? this.progress,
    playbackPosition: playbackPosition ?? this.playbackPosition,
    playbackDuration: clearPlaybackDuration
        ? null
        : playbackDuration ?? this.playbackDuration,
    mode: mode ?? this.mode,
    rate: rate ?? this.rate,
    volume: volume ?? this.volume,
    favorites: favorites ?? this.favorites,
    favoriteAddedAt: favoriteAddedAt ?? this.favoriteAddedAt,
    favoriteCatalogTracks: favoriteCatalogTracks ?? this.favoriteCatalogTracks,
    followedArtists: followedArtists ?? this.followedArtists,
    savedCollections: savedCollections ?? this.savedCollections,
    createdPlaylists: createdPlaylists ?? this.createdPlaylists,
    recentTracks: recentTracks ?? this.recentTracks,
  );

  /// 是否存在当前播放条目。
  bool get hasCurrentTrack => currentTrack != null;

  /// 当前曲目在播放队列中的下标;不在队列中时为 -1。
  int get currentIndex {
    final current = currentTrack;
    if (current == null) return -1;
    return queue.indexWhere((t) => t.id == current.id);
  }
}

/// 播放器核心状态机 Notifier:统一驱动播放队列、曲库解析播放、歌词评论加载、
/// 一起听房间同步、投屏远程输出与失败恢复,并持久化曲库收藏与最近播放。
class PlayerNotifier extends Notifier<PlayerState> {
  /// 当前一起听房间 id;为 null 表示不在房间中。
  String? _roomId;
  bool _roomSession = false;
  Future<void>? _sessionInitialization;
  bool _externalStartupRequested = false;
  Future<bool>? _externalResume;

  /// 是否处于仅离线模式(只允许本地缓存文件播放)。
  bool _offlineOnly = false;

  /// 向房间服务端发送控制指令的回调(播放/暂停/进度等)。
  Future<void> Function(String, Duration?)? _roomControl;

  /// 当前投屏输出通道;为 null 表示未投屏。
  RemotePlaybackOutput? _remoteOutput;

  /// 房间播放期间禁止投屏接管,避免两套输出同时驱动音频。
  bool get canCast => _roomId == null;

  /// 是否正在通过投屏输出播放。
  bool get isRemotePlayback => _remoteOutput != null;

  /// 接管投屏输出:作废本地播放代次并静默本机引擎,后续状态由远程事件回灌。
  Future<void> attachRemoteOutput(RemotePlaybackOutput output) async {
    if (!canCast) throw StateError('请先退出一起听再投屏');
    ++_playGeneration;
    _pendingCatalogGeneration = null;
    _ensurePrefetch().invalidate();
    _stopListening();
    _remoteOutput = output;
    try {
      final phone = ref.read(audioPlaybackServiceProvider);
      await phone.stop().timeout(const Duration(seconds: 5));
      await phone.pause().timeout(const Duration(seconds: 5));
    } catch (_) {
      if (identical(_remoteOutput, output)) _remoteOutput = null;
      rethrow;
    }
    if (ref.mounted && identical(_remoteOutput, output)) {
      _userPaused = false;
      state = state.copyWith(
        isPlaying: true,
        isLoading: false,
        rate: 1,
        clearPlaybackError: true,
      );
    }
  }

  /// 解除投屏输出;仅当传入对象仍是当前通道时生效,可选择是否同步复位播放态。
  void detachRemoteOutput(
    RemotePlaybackOutput output, {
    bool updateState = true,
  }) {
    if (!identical(_remoteOutput, output)) return;
    _remoteOutput = null;
    ++_playGeneration;
    _pendingCatalogGeneration = null;
    if (updateState && ref.mounted) {
      state = state.copyWith(isPlaying: false, isLoading: false);
    }
  }

  /// 接收投屏端回传的播放进度;忽略已失效通道、解析中或有错误的状态,
  /// 并在远程播放完成时按代次去重触发自动切歌。
  void updateRemotePlayback(
    RemotePlaybackOutput output, {
    required bool playing,
    Duration? position,
    Duration? duration,
    bool completed = false,
  }) {
    if (!ref.mounted ||
        !identical(_remoteOutput, output) ||
        _pendingCatalogGeneration != null ||
        state.playbackError != null) {
      return;
    }
    state = state.copyWith(
      isPlaying: playing,
      isLoading: false,
      progress: position?.inSeconds,
      playbackPosition: position,
      playbackDuration: duration != null && duration > Duration.zero
          ? duration
          : null,
    );
    if (completed && _completedGeneration != _playGeneration) {
      _completedGeneration = _playGeneration;
      _autoNext();
    }
  }

  /// 加入一起听房间:与投屏互斥,并作废本地预取计划(房间播放由房主统一驱动)。
  void attachRoom(
    String id, {
    Future<void> Function(String, Duration?)? control,
  }) {
    if (_remoteOutput != null) throw StateError('请先退出投屏再加入一起听');
    savePlaybackSession();
    _roomSession = true;
    _ensurePrefetch().invalidate();
    _roomId = id;
    _roomControl = control;
  }

  /// 退出房间:解绑房间控制回调;若仍有曲目在解析,延后一个微任务回落普通播放。
  void detachRoom(String id) {
    if (_roomId != id) return;
    _roomId = null;
    _roomControl = null;
    if (!ref.mounted) return;
    if (_audioSubscription != null || _engineSubscription != null) {
      final service = ref.read(audioPlaybackServiceProvider);
      if (service is RoomAudioService) {
        (service as RoomAudioService).bindRoomControl(null);
      }
    }
    if (_pendingCatalogGeneration != null) {
      scheduleMicrotask(() {
        if (ref.mounted && _roomId == null) _leaveCatalogPlayback();
      });
    }
  }

  /// 房间内停止当前曲库播放(仅当仍在该房间且正在播放曲库曲目时生效)。
  Future<void> stopRoomPlayback(String id) async {
    if (_roomId != id || state.catalogTrack == null) return;
    ++_playGeneration;
    _ensurePrefetch().invalidate();
    _pendingCatalogGeneration = null;
    await ref.read(audioPlaybackServiceProvider).stop();
    if (ref.mounted && _roomId == id) {
      state = state.copyWith(isPlaying: false, isLoading: false);
    }
  }

  /// 房间指令驱动播放指定曲库曲目,roomId 用于防止退出房间后旧指令仍在生效。
  Future<void> playRoomTrack(String id, Track track) async {
    if (_roomId != id) return;
    await playCatalogTrack(track, roomId: id);
  }

  /// 取消房间内正在进行的资源解析并停止引擎(如房主切歌时成员端的清理)。
  Future<void> cancelRoomResolution(String id) async {
    if (!ref.mounted || _roomId != id || _pendingCatalogGeneration == null) {
      return;
    }
    ++_playGeneration;
    _pendingCatalogGeneration = null;
    await ref
        .read(audioPlaybackServiceProvider)
        .stop()
        .timeout(const Duration(seconds: 5));
  }

  /// 向房间服务端发送控制指令;失败仅记录日志,不打断本地播放。
  void _sendRoomControl(String type, [Duration? position]) {
    final control = _roomControl;
    if (control == null) return;
    unawaited(
      control(type, position).catchError((Object error) {
        if (ref.mounted && _roomId != null) {
          ref.read(appLoggerProvider).record('room.control', error);
        }
      }),
    );
  }

  /// 应用来自房间其他成员的同步控制:先钳制到有效时长再 seek,随后恢复或暂停。
  Future<void> applyRoomControl(
    String id,
    Duration position,
    bool playing,
  ) async {
    if (_roomId != id) return;
    final service = ref.read(audioPlaybackServiceProvider);
    final duration = state.duration;
    if (duration != null && position > duration) position = duration;
    await service.seek(position).timeout(const Duration(seconds: 5));
    if (_roomId != id) return;
    if (playing) {
      unawaited(service.resume().catchError((Object _) {}));
    } else {
      await service.pause().timeout(const Duration(seconds: 5));
    }
  }

  /// 秒级进度定时器,仅在无引擎事件的降级场景推进进度。
  Timer? _timer;
  StreamSubscription<PlaybackState>? _audioSubscription;
  StreamSubscription<MediaItem?>? _mediaSubscription;
  StreamSubscription<PlaybackResourceEvent>? _resourceSubscription;
  StreamSubscription<PlaybackEngineEvent>? _engineSubscription;
  CancellationSignal? _lyricsCancellation;
  CancellationSignal? _commentsCancellation;

  /// 播放代次:每次切换/停止递增,用于丢弃旧请求的异步回调结果。
  int _playGeneration = 0;

  /// 正在解析资源、尚未就绪的曲库播放代次;非 null 时屏蔽引擎快照回灌。
  int? _pendingCatalogGeneration;

  /// 已处理过 completed 事件的代次,防止引擎重复上报导致连跳两首。
  int? _completedGeneration;

  /// 已写入最近播放的代次,保证每首曲目只记录一次。
  int? _recordedGeneration;

  /// 最近一次进入失败恢复流程的代次,避免同一代次重复恢复。
  int? _failedGeneration;

  /// 本轮失败链中已跳过(解析失败)的队列条目 id,防止循环重试。
  final _failedQueueKeys = <String>{};

  /// 上一次可听播放位置,用于判断是否真正连续播放(满 1 秒才清失败链)。
  Duration? _lastAudiblePosition;

  /// 是否由用户主动暂停,暂停期间忽略引擎快照避免状态被"复活"。
  bool _userPaused = false;
  PlaybackPrefetchCoordinator? _prefetch;
  var _prefetchDisposeHookRegistered = false;

  /// 队列版本号:队列或模式变化时递增,使旧的预取计划失效。
  var _queueRevision = 0;

  /// 懒创建预取协调器;仅在音频服务支持预取时真正 prepare,并注册释放回调。
  PlaybackPrefetchCoordinator _ensurePrefetch() {
    final existing = _prefetch;
    if (existing != null) return existing;
    final created = PlaybackPrefetchCoordinator(
      prepare: (track, cancellation) async {
        final service = ref.read(audioPlaybackServiceProvider);
        if (_offlineOnly) {
          return service is AudioPlaybackService
              ? service.prepareNext(
                  track,
                  cancellation: cancellation,
                  offlineOnly: true,
                )
              : null;
        }
        if (service is! PrefetchPlaybackService) return null;
        return (service as PrefetchPlaybackService).prepareNext(
          track,
          cancellation: cancellation,
        );
      },
      preloadAudio: (preparation, cancellation) async {
        final service = ref.read(audioPlaybackServiceProvider);
        if (service is! PrefetchPlaybackService) return;
        await (service as PrefetchPlaybackService).preloadAudio(
          preparation,
          cancellation,
        );
      },
    );
    _prefetch = created;
    if (!_prefetchDisposeHookRegistered) {
      _prefetchDisposeHookRegistered = true;
      ref.onDispose(created.invalidate);
    }
    return created;
  }

  /// 结束当前会话的收听时长统计(切换曲目或暂停时调用)。
  void _stopListening() {
    ref
        .read(listeningHistoryProvider.notifier)
        .update(session: _playGeneration, audible: false);
  }

  /// 构建初始状态:注册预取与订阅清理,启动进度定时器,并从本地持久化恢复曲库数据。
  @override
  PlayerState build() {
    _ensurePrefetch();
    ref.read(listeningHistoryProvider);
    ref.onDispose(() {
      _timer?.cancel();
      _audioSubscription?.cancel();
      _mediaSubscription?.cancel();
      _resourceSubscription?.cancel();
      _engineSubscription?.cancel();
      _lyricsCancellation?.cancel();
      _commentsCancellation?.cancel();
    });
    _tick();
    listenSelf((previous, next) {
      final selectedTrackChanged =
          previous?.currentTrack?.id != next.currentTrack?.id;
      final planChanged =
          previous == null ||
          previous.queue != next.queue ||
          selectedTrackChanged ||
          previous.mode != next.mode ||
          previous.catalogTracks != next.catalogTracks;
      if (planChanged) {
        savePlaybackSession();
        _syncPrefetchPlan(next);
      }
      if (previous?.isPlaying == true && !next.isPlaying && !next.isLoading) {
        _prefetch?.pause();
      }
      final becameAudible =
          next.isPlaying &&
          !next.isLoading &&
          (previous?.isPlaying != true || previous?.isLoading == true);
      if ((becameAudible || (planChanged && next.isPlaying)) &&
          _canPrefetch(next)) {
        unawaited(_warmNext());
      }
    });
    ref.listen(
      settingsProvider.select(
        (settings) => (settings.crossfade, settings.trackTransition),
      ),
      (_, _) {
        if (!state.isPlaying || state.isLoading || !_canPrefetch(state)) return;
        _syncPrefetchPlan(state);
        unawaited(_warmNext());
      },
    );
    final saved = ref.read(libraryPersistenceProvider).read('player-library');
    final library = saved == null ? const PlayerState() : _libraryState(saved);
    final session = ref.read(playbackSessionStoreProvider).session;
    return session == null ? library : _restoreSession(library, session);
  }

  PlayerState _restoreSession(PlayerState base, PlaybackSession session) =>
      base.copyWith(
        queue: session.queue,
        currentTrack: session.current,
        catalogTrack: session.current?.catalogTrack,
        catalogTracks: session.catalogTracks,
        mode: session.mode,
        isPlaying: false,
        isLoading: false,
        progress: 0,
        playbackPosition: Duration.zero,
      );

  /// 队列变更即写入，生命周期回调只作补充，避免依赖无法保证的退出通知。
  void savePlaybackSession() {
    if (_roomSession || _roomId != null) return;
    final store = ref.read(playbackSessionStoreProvider);
    if (state.queue.isEmpty &&
        store.session == null &&
        _queueRevision == 0 &&
        _playGeneration == 0) {
      return;
    }
    final session = PlaybackSession(
      queue: [
        for (final item in state.queue)
          PlaybackQueueItem(
            track: item.track,
            catalogTrack: state.catalogTracks[item.id] ?? item.catalogTrack,
          ),
      ],
      currentId: state.currentTrack?.id,
      mode: state.mode,
      updatedAt: DateTime.now().toUtc(),
    );
    unawaited(
      store.save(session).catchError((Object error) {
        if (ref.mounted) {
          ref.read(appLoggerProvider).record('playback.save', error);
        }
      }),
    );
  }

  /// 每次进程启动只执行一次；远端只允许恢复本设备，且不能覆盖启动后的操作。
  Future<void> initializePlaybackSession({bool playOnStartup = true}) {
    if (!playOnStartup) _externalStartupRequested = true;
    return _sessionInitialization ??= _initializePlaybackSession();
  }

  Future<void> _initializePlaybackSession() async {
    final backup = ref.read(playbackSessionBackupProvider);
    final revision = _queueRevision;
    final generation = _playGeneration;
    if (revision != 0 || generation != 0) return;
    bool untouched() =>
        ref.mounted &&
        _queueRevision == revision &&
        _playGeneration == generation &&
        !_roomSession &&
        _roomId == null &&
        _remoteOutput == null &&
        !state.isPlaying &&
        !state.isLoading;
    if (ref.read(playbackSessionStoreProvider).session == null) {
      try {
        final recovered = await backup.recover();
        if (!untouched()) return;
        if (recovered != null) state = _restoreSession(state, recovered);
      } catch (error) {
        if (ref.mounted) {
          ref.read(appLoggerProvider).record('playback.restore', error);
        }
      }
    }
    if (!untouched() ||
        _externalStartupRequested ||
        !ref.read(settingsProvider).autoPlayOnStartup ||
        state.currentTrack == null) {
      return;
    }
    // 随机模式也从关闭前的歌曲开始，后续切歌才遵循模式。
    playQueuedTrack(state.currentTrack!.id);
  }

  /// 系统播放键、车机连接和快捷指令共用这个入口。多个同时到达的指令只恢复一次。
  Future<bool> resumeFromExternal({Future<bool> Function()? canStart}) =>
      _externalResume ??= _resumeFromExternal(canStart).whenComplete(() {
        _externalResume = null;
      });

  Future<bool> _resumeFromExternal(Future<bool> Function()? canStart) async {
    final generation = _playGeneration;
    await initializePlaybackSession(playOnStartup: false);
    if (!ref.mounted ||
        _roomSession ||
        _roomId != null ||
        _remoteOutput != null) {
      return false;
    }
    if (canStart != null && !await canStart()) return false;
    if (!ref.mounted || generation != _playGeneration) return false;
    if (state.isPlaying) return true;

    final track = state.catalogTrack ?? state.currentTrack?.track;
    if (track == null || _pendingCatalogGeneration != null) return false;
    final service = ref.read(audioPlaybackServiceProvider);
    final current = service.currentPlaybackState;
    if (state.catalogTrack == null ||
        state.playbackError != null ||
        current.processingState == AudioProcessingState.idle ||
        current.processingState == AudioProcessingState.error ||
        current.processingState == AudioProcessingState.completed) {
      await _playCatalogTrack(
        track,
        offlineOnly: _offlineOnly,
        externalRequest: true,
        canStart: canStart,
      );
    } else {
      _userPaused = false;
      await service.resume();
    }
    if (!ref.mounted || state.catalogTrack?.key != track.key || _userPaused) {
      return false;
    }
    final playback = service.currentPlaybackState;
    if (playback.playing) return true;
    if (state.playbackError != null || (canStart != null && !await canStart())) {
      return false;
    }
    try {
      final result = await service.playbackStates
          .timeout(const Duration(seconds: 4))
          .firstWhere(
            (snapshot) =>
                snapshot.playing ||
                snapshot.processingState == AudioProcessingState.error,
          );
      return ref.mounted &&
          state.catalogTrack?.key == track.key &&
          !_userPaused &&
          result.playing;
    } on TimeoutException {
      return false;
    }
  }

  /// 用云端同步快照替换本地曲库字段，保留当前播放会话等运行态字段。
  /// 该入口只由同步器调用，不会再次写入同步队列，避免远端回灌形成循环。
  Future<void> applyRemoteLibrary(
    Map<String, dynamic> saved, {
    VoidCallback? check,
  }) async {
    final persistence = ref.read(libraryPersistenceProvider);
    final current = persistence.read('player-library');
    if (current != null && jsonEncode(current) == jsonEncode(saved)) {
      check?.call();
      return;
    }
    final next = _libraryState(saved);
    await persistence.writeConfirmed(
      'player-library',
      saved,
      fromSync: true,
      check: check,
    );
    if (!ref.mounted) return;
    check?.call();
    state = state.copyWith(
      favorites: next.favorites,
      favoriteAddedAt: next.favoriteAddedAt,
      favoriteCatalogTracks: next.favoriteCatalogTracks,
      followedArtists: next.followedArtists,
      savedCollections: next.savedCollections,
      createdPlaylists: next.createdPlaylists,
      recentTracks: next.recentTracks,
    );
  }

  PlayerState _libraryState(Map<String, dynamic> saved) {
    final rawFavoriteAddedAt = saved['favoriteAddedAt'] as Map? ?? const {};
    final favoriteAddedAt = <String, int>{
      for (final entry in rawFavoriteAddedAt.entries)
        if (entry.key is String &&
            entry.value is int &&
            (entry.value as int) > 0)
          entry.key as String: entry.value as int,
    };
    final rawFavorites = (saved['favorites'] as List? ?? []).cast<String>();
    final orderIndex = <String, int>{};
    final uniqueFavorites = <String>[];
    for (final id in rawFavorites) {
      if (orderIndex.putIfAbsent(id, () => uniqueFavorites.length) ==
          uniqueFavorites.length) {
        uniqueFavorites.add(id);
      }
    }
    uniqueFavorites.sort((a, b) {
      final tsA = favoriteAddedAt[a] ?? 0;
      final tsB = favoriteAddedAt[b] ?? 0;
      if (tsA != tsB) return tsB.compareTo(tsA);
      return (orderIndex[a] ?? 0).compareTo(orderIndex[b] ?? 0);
    });
    return PlayerState(
      favorites: uniqueFavorites.toSet(),
      favoriteAddedAt: {
        for (final id in uniqueFavorites)
          if (favoriteAddedAt[id] != null) id: favoriteAddedAt[id]!,
      },
      favoriteCatalogTracks: {
        for (final value in saved['tracks'] as List? ?? [])
          (value['key'] as String): restoreLibraryTrack(
            Map<String, dynamic>.from(value as Map),
          ),
      },
      followedArtists: (saved['artists'] as List? ?? []).cast<String>().toSet(),
      savedCollections: (saved['collections'] as List? ?? [])
          .cast<String>()
          .toSet(),
      createdPlaylists: (saved['playlists'] as List? ?? []).cast<String>(),
      recentTracks: [
        for (final value in saved['recent'] as List? ?? [])
          restoreLibraryTrack(Map<String, dynamic>.from(value as Map)),
      ],
    );
  }

  /// 将收藏、关注、合集、自建歌单与最近播放持久化到本地曲库存储。
  void _saveLibrary({Track? playedTrack}) {
    final persistence = ref.read(libraryPersistenceProvider);
    final oldTimes =
        persistence.read('player-library')?['recentPlayedAt'] as Map? ??
        const {};
    final value = <String, dynamic>{
      'favorites': state.favorites.toList(),
      'favoriteAddedAt': {
        for (final id in state.favorites)
          if (state.favoriteAddedAt[id] != null) id: state.favoriteAddedAt[id]!,
      },
      'tracks': state.favoriteCatalogTracks.values
          .map(storeLibraryTrack)
          .toList(),
      'artists': state.followedArtists.toList(),
      'collections': state.savedCollections.toList(),
      'playlists': state.createdPlaylists,
      'recent': state.recentTracks.map(storeLibraryTrack).toList(),
      'recentPlayedAt': {
        for (final track in state.recentTracks)
          if (oldTimes.containsKey(track.key.toString()))
            track.key.toString(): oldTimes[track.key.toString()],
        if (playedTrack != null)
          playedTrack.key.toString(): DateTime.now().toUtc().toIso8601String(),
      },
    };
    persistence.savePlayer(value);
  }

  /// 秒级进度兜底定时器:仅在没有曲库引擎事件回灌的本地直放场景推进进度,
  /// 到达曲目时长时触发自动切歌。
  void _tick() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!state.isPlaying ||
          state.currentTrack == null ||
          state.catalogTrack != null) {
        return;
      }
      final next = state.progress + 1;
      final max = state.currentTrack!.duration.inSeconds;
      if (next >= max) {
        _autoNext();
      } else {
        state = state.copyWith(
          progress: next,
          playbackPosition: Duration(seconds: next),
        );
      }
    });
  }

  /// 队列发生变化:递增版本号并作废现有预取计划,避免按旧顺序预取。
  void _queueChanged() {
    _queueRevision++;
    _ensurePrefetch().invalidate();
  }

  /// 将界面播放模式映射为预取协调器使用的模式。
  PrefetchPlaybackMode _prefetchMode(PlaybackMode mode) => switch (mode) {
    PlaybackMode.sequence => PrefetchPlaybackMode.sequence,
    PlaybackMode.listLoop => PrefetchPlaybackMode.listLoop,
    PlaybackMode.shuffle => PrefetchPlaybackMode.shuffle,
    PlaybackMode.singleLoop => PrefetchPlaybackMode.singleLoop,
  };

  bool _canPrefetch(PlayerState state) =>
      ref.mounted &&
      _roomId == null &&
      _remoteOutput == null &&
      (!_offlineOnly || _overlapEnabled) &&
      state.catalogTrack != null &&
      state.mode != PlaybackMode.singleLoop;

  bool get _overlapEnabled {
    final settings = ref.read(settingsProvider);
    return settings.crossfade &&
        settings.trackTransition != TrackTransitionMode.shortFade;
  }

  Future<void> _warmNext() async {
    final generation = _playGeneration;
    final prefetch = _ensurePrefetch();
    await prefetch.warm();
    if (!ref.mounted ||
        generation != _playGeneration ||
        !state.isPlaying ||
        state.isLoading ||
        !_canPrefetch(state) ||
        !_overlapEnabled) {
      return;
    }
    final playback = ref.read(audioPlaybackServiceProvider);
    if (playback is! AudioPlaybackService) return;
    PlaybackPreparation? next() => prefetch.peekPreparedNext(
      skipFailed: ref.read(settingsProvider).skipOnPlaybackFailure,
    );
    final prepared = next();
    if (prepared == null) return;
    final track = prepared.originalTrack;
    bool stillExpected() =>
        ref.mounted &&
        generation == _playGeneration &&
        !_userPaused &&
        state.isPlaying &&
        !state.isLoading &&
        _canPrefetch(state) &&
        _overlapEnabled &&
        identical(next(), prepared);
    await playback.prepareTrackTransition(
      prepared,
      stillExpected: stillExpected,
      requestNext: () {
        if (!stillExpected()) return;
        final claimed = prefetch.takePreparedFor(track);
        unawaited(
          _playCatalogTrack(
            track,
            continuingFailureChain: true,
            prepared: claimed,
            offlineOnly: _offlineOnly,
            automaticTransition: true,
          ),
        );
      },
    );
  }

  /// 仅在曲目、队列或模式变化时遍历队列。恢复播放可复用暂停前的计划。
  void _syncPrefetchPlan(PlayerState state) {
    if (!_canPrefetch(state)) return;
    final current = state.catalogTrack!;
    final prefetch = _ensurePrefetch();
    if (prefetch.hasPlanFor(current: current, queueRevision: _queueRevision)) {
      return;
    }
    final tracks = state.queue
        .map((item) => state.catalogTracks[item.id])
        .whereType<Track>()
        .toList();
    prefetch.sync(
      queue: tracks,
      current: current,
      mode: _prefetchMode(state.mode),
      queueRevision: _queueRevision,
    );
  }

  /// 在用户开始播放前预热曲库曲目。
  ///
  /// 仅解析短期有效的播放地址并检查完整本地缓存,
  /// 不启动音频引擎,也不会把不完整的音频发布为离线缓存。
  void primeCatalogTracks(Iterable<Track> tracks) {
    if (!ref.mounted || _roomId != null || state.catalogTrack != null) return;
    final candidates = tracks.take(_ensurePrefetch().maxCandidates).toList();
    if (candidates.isEmpty) return;
    _ensurePrefetch().prime(tracks: candidates, queueRevision: _queueRevision);
    unawaited(_ensurePrefetch().warm());
  }

  /// 当前曲目自然播完后的自动切歌:房间模式不接管(由房主统一驱动);
  /// 优先认领预取协调器已准备好的下一首,失败再按播放模式回退。
  void _autoNext() {
    if (_roomId != null) return;
    if (state.catalogTrack != null && state.mode != PlaybackMode.singleLoop) {
      final claimed = _ensurePrefetch().claimNext(
        skipFailed: ref.read(settingsProvider).skipOnPlaybackFailure,
      );
      if (claimed != null) {
        final (track, preparation) = claimed;
        unawaited(
          playCatalogTrack(
            track,
            continuingFailureChain: true,
            prepared: preparation,
            offlineOnly: _offlineOnly,
          ),
        );
        return;
      }
    }
    switch (state.mode) {
      case PlaybackMode.singleLoop:
        if (state.catalogTrack case final track?) {
          unawaited(playCatalogTrack(track, offlineOnly: _offlineOnly));
        } else {
          state = state.copyWith(progress: 0, playbackPosition: Duration.zero);
        }
      case PlaybackMode.listLoop:
        next(loop: true);
      case PlaybackMode.shuffle:
        _playRandom();
      case PlaybackMode.sequence:
        next();
    }
  }

  /// 随机播放:从队列中排除当前曲目后随机挑选一首播放。
  void _playRandom() {
    if (state.queue.isEmpty) return;
    final currentId = state.currentTrack?.id;
    final candidates = state.queue.length > 1
        ? state.queue.where((item) => item.id != currentId).toList()
        : state.queue;
    if (candidates.isEmpty) return;
    final nextIndex = Random().nextInt(candidates.length);
    playQueuedTrack(candidates[nextIndex].id);
  }

  /// 重新从头播放当前曲目:曲库曲目重新走解析播放,本地条目仅复位进度。
  void _replayCurrent() {
    final current = state.catalogTrack;
    if (current != null) {
      unawaited(playCatalogTrack(current, offlineOnly: _offlineOnly));
      return;
    }
    if (state.currentTrack != null) {
      state = state.copyWith(
        isPlaying: true,
        progress: 0,
        playbackPosition: Duration.zero,
      );
    }
  }

  /// 播放本地队列条目(非曲目录入),可顺带替换整个播放队列;房间模式下忽略。
  void playTrack(PlaybackQueueItem track, {List<PlaybackQueueItem>? queue}) {
    if (_roomId != null) return;
    _roomSession = false;
    _offlineOnly = false;
    _leaveCatalogPlayback();
    _queueChanged();
    state = state.copyWith(
      currentTrack: track,
      queue: queue ?? [track],
      catalogTracks: const {},
      isPlaying: true,
      progress: 0,
      playbackPosition: Duration.zero,
      clearPlaybackDuration: true,
      clearLyrics: true,
      clearComments: true,
    );
  }

  /// 播放曲库曲目:先把音源载荷解析为真实播放地址,再交给引擎播放。
  ///
  /// 关键协同:
  /// - 用 _playGeneration 代次隔离并发调用,过期回调一律丢弃;
  /// - 若存在投屏通道则改走远程播放;房间模式走房间专用准备流程;
  /// - 命中预取结果（prepared）时直接复用已解析资源,避免重复解析;
  /// - 解析期间置 _pendingCatalogGeneration,屏蔽引擎快照回灌。
  Future<void> playCatalogTrack(
    Track track, {
    String? roomId,
    bool continuingFailureChain = false,
    PlaybackPreparation? prepared,
    bool offlineOnly = false,
  }) => _playCatalogTrack(
    track,
    roomId: roomId,
    continuingFailureChain: continuingFailureChain,
    prepared: prepared,
    offlineOnly: offlineOnly,
  );

  Future<void> _playCatalogTrack(
    Track track, {
    String? roomId,
    bool continuingFailureChain = false,
    PlaybackPreparation? prepared,
    bool offlineOnly = false,
    bool automaticTransition = false,
    bool externalRequest = false,
    Future<bool> Function()? canStart,
  }) async {
    if ((_roomId != null && _roomId != roomId) ||
        (_pendingCatalogGeneration != null &&
            state.catalogTrack?.key == track.key)) {
      prepared?.release();
      return;
    }
    if (canStart != null ||
        (offlineOnly && prepared?.localUri == null) ||
        roomId != null ||
        _remoteOutput != null) {
      prepared?.release();
      prepared = null;
    } else if (!offlineOnly) {
      prepared ??= _ensurePrefetch().takePreparedFor(track);
    }
    if (roomId == null) _roomSession = false;
    _stopListening();
    _offlineOnly = offlineOnly;
    if (offlineOnly) _ensurePrefetch().invalidate();
    if (!continuingFailureChain) {
      _failedQueueKeys.clear();
      if (!_ensurePrefetch().hasPlanFor(
        current: track,
        queueRevision: _queueRevision,
      )) {
        _ensurePrefetch().invalidate();
      }
    }
    _userPaused = false;
    _lastAudiblePosition = null;
    final generation = ++_playGeneration;
    _pendingCatalogGeneration = generation;
    final mock = _catalogQueueItem(track);
    if (!state.queue.any((item) => item.id == mock.id)) _queueRevision++;
    state = state.copyWith(
      currentTrack: mock,
      catalogTrack: track,
      clearResourceTrack: true,
      catalogTracks: {...state.catalogTracks, mock.id: track},
      queue: state.queue.any((item) => item.id == mock.id)
          ? state.queue
          : [...state.queue, mock],
      isPlaying: false,
      isLoading: true,
      clearPlaybackError: true,
      progress: 0,
      playbackPosition: Duration.zero,
      clearPlaybackDuration: true,
      clearLyrics: true,
    );
    if (!track.requiresSourceMatching) {
      unawaited(_loadLyrics(track, generation));
    }
    if (!_offlineOnly &&
        track.key.sourceCode != SourceCode.local &&
        !track.requiresSourceMatching) {
      unawaited(_loadComments(track, generation, sort: CommentSort.hot));
    }
    final remote = _remoteOutput;
    if (remote != null && !offlineOnly) {
      try {
        await remote.playTrack(track);
        if (ref.mounted &&
            generation == _playGeneration &&
            identical(_remoteOutput, remote)) {
          state = state.copyWith(isPlaying: true, isLoading: false);
        }
      } catch (error) {
        if (ref.mounted && generation == _playGeneration) {
          state = state.copyWith(
            isPlaying: false,
            isLoading: false,
            playbackError: failureText(error),
          );
        }
      } finally {
        if (_pendingCatalogGeneration == generation) {
          _pendingCatalogGeneration = null;
        }
      }
      return;
    }
    PlaybackService? service;
    try {
      final playback = ref.read(audioPlaybackServiceProvider);
      service = playback;
      if (playback is ResourcePlaybackService) {
        final resources = playback as ResourcePlaybackService;
        resources.bindLocalControl(_acceptLocalControl);
        resources.setFavorite(state.favorites.contains(track.key.toString()));
        _engineSubscription ??= resources.engineEvents.listen((event) {
          if (event.originalKey == state.catalogTrack?.key &&
              event.generation == resources.playbackGeneration &&
              event.operation == resources.resourceOperation) {
            _acceptPlaybackSnapshot(event.state);
          }
        });
      } else {
        _audioSubscription ??= playback.playbackStates.listen(
          _acceptPlaybackSnapshot,
        );
      }
      _mediaSubscription ??= playback.mediaItems.listen(_acceptMediaItem);
      if (playback is ResourcePlaybackService) {
        _resourceSubscription ??= (playback as ResourcePlaybackService)
            .resourceEvents
            .listen(_acceptResource);
      }
      // Android 13+ 在应用获得通知权限前会隐藏前台服务通知。
      // 仅在 activity 可见且用户明确触发播放时才发起权限请求。
      if (!externalRequest &&
          !automaticTransition &&
          WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
        await const SystemRepository().ensureNotificationPermission();
      }
      if (!ref.mounted || generation != _playGeneration) return;
      if (roomId != null && playback is RoomAudioService) {
        final roomAudio = playback as RoomAudioService;
        roomAudio.bindRoomControl(_roomControl);
        await roomAudio
            .prepareRoomTrack(track)
            .timeout(const Duration(seconds: 32));
      } else if (canStart != null && playback is AudioPlaybackService) {
        await playback
            .playWhenReady(track, canStart: canStart, offlineOnly: offlineOnly)
            .timeout(
              SourceSwitchCoordinator.maxResolutionBudget +
                  const Duration(seconds: 35),
            );
      } else {
        if (offlineOnly &&
            prepared?.localUri != null &&
            playback is AudioPlaybackService) {
          final preparation = prepared!;
          prepared = null;
          await playback
              .playPrepared(track, preparation, offlineOnly: true)
              .timeout(const Duration(seconds: 35));
        } else if (!offlineOnly &&
            prepared != null &&
            playback is PrefetchPlaybackService) {
          final preparation = prepared;
          prepared = null;
          await (playback as PrefetchPlaybackService)
              .playPrepared(track, preparation)
              .timeout(const Duration(seconds: 35));
        } else {
          await playback
              .play(track, offlineOnly: offlineOnly)
              .timeout(
                SourceSwitchCoordinator.maxResolutionBudget +
                    const Duration(seconds: 35),
              );
        }
      }
      if (ref.mounted && generation == _playGeneration) {
        _pendingCatalogGeneration = null;
        _acceptMediaItem(playback.currentMediaItem);
        _acceptPlaybackSnapshot(playback.currentPlaybackState);
      }
    } catch (error) {
      if (ref.mounted && generation == _playGeneration) {
        if (canStart == null) {
          await _finishPlaybackFailure(error, generation, service);
        } else {
          state = state.copyWith(
            isPlaying: false,
            isLoading: false,
            playbackError: failureText(error),
          );
        }
      }
    } finally {
      prepared?.release();
      if (_pendingCatalogGeneration == generation) {
        _pendingCatalogGeneration = null;
      }
    }
  }

  /// 接收引擎的资源切换事件:更新实际播放的资源曲目;
  /// 当资源与之前不同(音源切换)时,按原始曲库曲目重新拉取歌词与评论。
  void _acceptResource(PlaybackResourceEvent event) {
    final playback = ref.read(audioPlaybackServiceProvider);
    if (!ref.mounted ||
        _remoteOutput != null ||
        state.catalogTrack?.key != event.originalKey ||
        playback is! ResourcePlaybackService ||
        event.generation !=
            (playback as ResourcePlaybackService).playbackGeneration ||
        _userPaused) {
      return;
    }
    final previous = state.resourceTrack;
    state = state.copyWith(resourceTrack: event.track);
    final original = state.catalogTrack!;
    if (previous?.key == event.track.key ||
        (previous == null &&
            original.key == event.track.key &&
            !original.requiresSourceMatching)) {
      return;
    }
    unawaited(_loadLyrics(original, _playGeneration));
    unawaited(_loadComments(original, _playGeneration, sort: CommentSort.hot));
  }

  /// 引擎运行中报错时的恢复尝试:回到失败位置重新解析资源;
  /// 恢复成功后清除错误并回灌快照,失败则转入统一的失败收尾流程。
  Future<void> _recoverPlaybackFailure(
    Object error,
    int generation,
    Duration position,
  ) async {
    if (!ref.mounted ||
        _remoteOutput != null ||
        generation != _playGeneration ||
        _failedGeneration == generation ||
        _userPaused) {
      return;
    }
    _failedGeneration = generation;
    _pendingCatalogGeneration = generation;
    _stopListening();
    _lastAudiblePosition = null;
    state = state.copyWith(isLoading: true, isPlaying: false);
    final playback = ref.read(audioPlaybackServiceProvider);
    try {
      if (_roomId != null || playback is! ResourcePlaybackService) throw error;
      await (playback as ResourcePlaybackService).recover(error, position);
      if (!ref.mounted || generation != _playGeneration) return;
      _pendingCatalogGeneration = null;
      _failedGeneration = null;
      state = state.copyWith(clearPlaybackError: true);
      _acceptMediaItem(playback.currentMediaItem);
      _acceptPlaybackSnapshot(playback.currentPlaybackState);
    } catch (failure) {
      await _finishPlaybackFailure(failure, generation, playback);
    }
  }

  /// 播放失败的统一收尾:记录日志、停止引擎、展示错误;
  /// 若开启"失败跳过",则优先认领预取的下一首,否则按队列顺序找首个未失败条目,
  /// 全部失败时提示无歌可放。被主动取消的解析不算失败。
  Future<void> _finishPlaybackFailure(
    Object error,
    int generation,
    PlaybackService? service,
  ) async {
    if (!ref.mounted || generation != _playGeneration || _userPaused) {
      return;
    }
    if (isResolutionCancelled(error)) {
      _pendingCatalogGeneration = null;
      state = state.copyWith(isLoading: false, isPlaying: false);
      return;
    }
    _stopListening();
    _pendingCatalogGeneration = generation;
    ref.read(appLoggerProvider).record(playbackFailurePhase(error), error);
    state = state.copyWith(
      isPlaying: false,
      isLoading: false,
      playbackError: playbackFailureMessage(error),
    );
    try {
      await service?.stop().timeout(const Duration(seconds: 3));
    } catch (stopError) {
      if (ref.mounted) {
        ref.read(appLoggerProvider).record('playback.stop', stopError);
      }
    }
    if (!ref.mounted || generation != _playGeneration || _userPaused) return;
    _pendingCatalogGeneration = null;
    if (_roomId != null || !ref.read(settingsProvider).skipOnPlaybackFailure) {
      return;
    }
    final current = state.currentTrack;
    if (current == null) return;
    _failedQueueKeys.add(current.id);
    final preparedNext = _offlineOnly
        ? null
        : _ensurePrefetch().claimNext(skipFailed: true);
    if (preparedNext != null) {
      final (track, preparation) = preparedNext;
      await playCatalogTrack(
        track,
        continuingFailureChain: true,
        prepared: preparation,
        offlineOnly: _offlineOnly,
      );
      return;
    }
    final index = state.currentIndex;
    final ordered = [
      ...state.queue.skip(index < 0 ? 0 : index + 1),
      if (state.mode == PlaybackMode.listLoop)
        ...state.queue.take(index < 0 ? 0 : index),
    ];
    for (final item in ordered) {
      if (_failedQueueKeys.contains(item.id)) continue;
      final track = state.catalogTracks[item.id];
      if (track == null) continue;
      await playCatalogTrack(
        track,
        continuingFailureChain: true,
        offlineOnly: _offlineOnly,
      );
      return;
    }
    state = state.copyWith(
      isLoading: false,
      isPlaying: false,
      playbackError: '当前队列没有可继续播放的歌曲',
    );
  }

  /// 接收媒体条目元数据:仅在当前曲库播放已就绪且时长有效时更新精确总时长。
  void _acceptMediaItem(MediaItem? item) {
    if (!ref.mounted ||
        _remoteOutput != null ||
        _pendingCatalogGeneration != null ||
        state.playbackError != null ||
        state.catalogTrack == null ||
        item?.id != state.catalogTrack!.key.toString()) {
      return;
    }
    final playback = ref.read(audioPlaybackServiceProvider);
    if (playback is ResourcePlaybackService &&
        item?.extras?['playbackGeneration'] !=
            (playback as ResourcePlaybackService).playbackGeneration) {
      return;
    }
    final duration = item?.duration;
    if (duration == null ||
        duration <= Duration.zero ||
        duration == state.playbackDuration) {
      return;
    }
    state = state.copyWith(playbackDuration: duration);
  }

  /// 接收引擎播放状态快照并回灌到界面状态:更新播放/加载态、进度与错误,
  /// 驱动收听时长统计、最近播放记录、错误恢复与自动切歌。
  void _acceptPlaybackSnapshot(PlaybackState snapshot) {
    if (!ref.mounted ||
        _remoteOutput != null ||
        state.catalogTrack == null ||
        _pendingCatalogGeneration != null ||
        state.playbackError != null ||
        _userPaused) {
      return;
    }
    // 解析中与失败尝试的状态由自身流程管理,直到显式重试;
    // just_audio 在 stop 完成后仍可能发出 idle/position 事件,需要屏蔽。
    final processing = snapshot.processingState;
    final active = snapshot.playing &&
        (processing == AudioProcessingState.ready ||
            processing == AudioProcessingState.loading ||
            processing == AudioProcessingState.buffering);
    final audible = active && processing == AudioProcessingState.ready;
    if (audible) {
      final previous = _lastAudiblePosition;
      if (previous != null &&
          snapshot.updatePosition - previous >= const Duration(seconds: 1)) {
        _failedQueueKeys.clear();
      }
      if (previous == null ||
          snapshot.updatePosition < previous ||
          snapshot.updatePosition - previous >= const Duration(seconds: 1)) {
        _lastAudiblePosition = snapshot.updatePosition;
      }
    }
    ref
        .read(listeningHistoryProvider.notifier)
        .update(
          track: active ? state.catalogTrack : null,
          session: _playGeneration,
          audible: audible,
        );
    if (audible && _recordedGeneration != _playGeneration) {
      _recordedGeneration = _playGeneration;
      final track = state.catalogTrack!;
      state = state.copyWith(
        recentTracks: [
          track,
          ...state.recentTracks.where((item) => item.key != track.key),
        ].take(200).toList(),
      );
      _saveLibrary(playedTrack: track);
      unawaited(_recordPlayEvent(track).catchError((Object _) {}));
    }
    if (processing == AudioProcessingState.error) {
      unawaited(
        _recoverPlaybackFailure(
          PlaybackEngineFailure(snapshot.errorMessage ?? '音频加载失败，请重试'),
          _playGeneration,
          state.playbackPosition ?? Duration(seconds: state.progress),
        ),
      );
      return;
    }
    if (processing == AudioProcessingState.completed) {
      if (_roomId != null) {
        state = state.copyWith(
          isPlaying: false,
          progress: snapshot.updatePosition.inSeconds,
          playbackPosition: snapshot.updatePosition,
        );
        return;
      }
      if (_completedGeneration == _playGeneration) return;
      _completedGeneration = _playGeneration;
      _autoNext();
      return;
    }
    state = state.copyWith(
      isPlaying: active,
      isLoading:
          processing == AudioProcessingState.loading ||
          processing == AudioProcessingState.buffering,
      playbackError: processing == AudioProcessingState.error
          ? snapshot.errorMessage ?? '音频加载失败，请重试'
          : null,
      progress: snapshot.updatePosition.inSeconds,
      playbackPosition: snapshot.updatePosition,
    );
  }

  Future<void> _recordPlayEvent(Track track) async {
    final queue = ref.read(cloudSyncQueueProvider);
    await queue.recordEvent(
      eventType: 'play',
      trackKey: track.key.toString(),
      trackSnapshot: storeLibraryTrack(track),
      occurredAt: DateTime.now().toUtc(),
      sourcePlatform: track.key.sourceCode.value,
      deviceId: await queue.deviceId(),
    );
  }

  /// 退出曲库播放回到本地直放:作废预取与代次、取消歌词评论请求并停止引擎。
  void _leaveCatalogPlayback() {
    _ensurePrefetch().invalidate();
    _stopListening();
    ++_playGeneration;
    _pendingCatalogGeneration = null;
    _lyricsCancellation?.cancel();
    _lyricsCancellation = null;
    _commentsCancellation?.cancel();
    _commentsCancellation = null;
    if (state.catalogTrack != null) {
      unawaited(ref.read(audioPlaybackServiceProvider).stop());
      state = state.copyWith(
        clearCatalogTrack: true,
        clearResourceTrack: true,
        clearPlaybackDuration: true,
        playbackPosition: Duration.zero,
        clearPlaybackError: true,
        isLoading: false,
        clearLyrics: true,
        clearComments: true,
      );
    }
  }

  /// 打开歌词页时为缺少歌词的曲目补取一次，复用已有歌词和在途请求。
  Future<void> loadLyricsOnOpen() async {
    final track = state.catalogTrack;
    if (track == null ||
        state.lyricsLoading ||
        state.lyrics?.lines.isNotEmpty == true) {
      return;
    }
    await _loadLyrics(track, _playGeneration, forceRefresh: true);
  }

  /// 手动重试时允许为离线播放的曲库曲目联网补取歌词。
  Future<void> retryLyrics() async {
    final track = state.catalogTrack;
    if (track == null || state.lyricsLoading) return;
    await _loadLyrics(
      track,
      _playGeneration,
      forceRefresh: true,
      allowNetworkWhenOffline: true,
    );
  }

  /// 弹层打开时复用当前曲目的非空评论，缺失或为空时向平台刷新。
  Future<void> loadCommentsOnOpen() async {
    final track = state.catalogTrack;
    if (track == null || track.key.sourceCode == SourceCode.local) return;
    final comments = state.comments;
    if (comments != null &&
        comments.trackKey == track.key &&
        comments.items.isNotEmpty) {
      return;
    }
    await loadComments(forceRefresh: true);
  }

  /// 加载当前曲库曲目的评论；同排序正在加载时，强制刷新可替换在途请求。
  Future<void> loadComments({
    CommentSort? sort,
    bool forceRefresh = false,
  }) async {
    final track = state.catalogTrack;
    final selectedSort = sort ?? state.commentsSort;
    if (track == null ||
        (!forceRefresh &&
            state.commentsLoading &&
            selectedSort == state.commentsSort)) {
      return;
    }
    await _loadComments(
      track,
      _playGeneration,
      sort: selectedSort,
      forceRefresh: forceRefresh,
    );
  }

  /// 加载指定曲目的歌词:优先本地/缓存文件,曲库曲目再走目录加载器;
  /// 通过 RequestScope(请求代次 + 截止时间 + 取消信号)丢弃过期结果,
  /// 自动缓存开启时顺带回写歌词与封面到音频文件缓存。
  Future<void> _loadLyrics(
    Track track,
    int generation, {
    bool forceRefresh = false,
    bool allowNetworkWhenOffline = false,
  }) async {
    _lyricsCancellation?.cancel();
    final cancellation = _lyricsCancellation = CancellationSignal();
    state = state.copyWith(lyricsLoading: true, clearLyrics: true);
    final scope = RequestScope(
      requestId: 'player-lyrics-$generation',
      generation: generation,
      deadline: DateTime.now().toUtc().add(const Duration(seconds: 12)),
      cancellation: cancellation,
      forceRefresh: forceRefresh,
    );
    try {
      final lyrics = await (() async {
        final local = await _loadLocalLyrics(track, cancellation);
        if (local != null || track.key.sourceCode == SourceCode.local) {
          return local;
        }
        if (cancellation.isCancelled ||
            (_offlineOnly && !allowNetworkWhenOffline)) {
          return null;
        }
        return ref.read(playerLyricsLoaderProvider)(
          state.resourceTrack ?? track,
          scope,
        );
      })().timeout(const Duration(seconds: 12));
      if (!ref.mounted ||
          generation != _playGeneration ||
          state.catalogTrack?.key != track.key ||
          cancellation.isCancelled) {
        return;
      }
      if (track.key.sourceCode != SourceCode.local &&
          ref.read(settingsProvider).autoCache) {
        unawaited(
          ref
              .read(audioFileCacheProvider)
              .updateMetadata(
                track,
                lyrics: lyrics,
                coverUrl: state.resourceTrack?.coverUrl ?? track.coverUrl,
              )
              .catchError((Object _) {}),
        );
      }
      state = state.copyWith(
        lyrics: lyrics == null
            ? null
            : LyricsDocument(
                trackKey: track.key,
                lines: lyrics.lines,
                translatedLines: lyrics.translatedLines,
                romanizedLines: lyrics.romanizedLines,
                sourceCode: lyrics.sourceCode,
                fetchedAt: lyrics.fetchedAt,
              ),
        lyricsLoading: false,
        clearLyrics: lyrics == null,
      );
    } on CatalogException catch (error) {
      _setLyricsError(generation, track, cancellation, error.error.message);
    } on TimeoutException {
      _setLyricsError(generation, track, cancellation, '歌词加载超时，请重试');
    } catch (_) {
      _setLyricsError(generation, track, cancellation, '歌词加载失败，请重试');
    } finally {
      cancellation.cancel();
      if (identical(_lyricsCancellation, cancellation)) {
        _lyricsCancellation = null;
      }
    }
  }

  /// 读取本地歌词文件;曲库曲目缺文件时不报错,继续回退到缓存歌词。
  Future<LyricsDocument?> _loadLocalLyrics(
    Track track,
    CancellationSignal cancellation,
  ) async {
    LyricsDocument? local;
    try {
      local = await ref
          .read(localMusicRepositoryProvider)
          .lyrics(track.key, const [], cancellation);
    } on FileSystemException {
      // 曲库曲目尚无完整下载时交给目录加载器处理。
      if (track.key.sourceCode == SourceCode.local) rethrow;
    }
    if (local != null) return local;
    return ref.read(audioFileCacheProvider).cachedLyrics(track.key);
  }

  /// 设置歌词加载错误;仅当代次与曲目仍匹配且未被取消时生效。
  void _setLyricsError(
    int generation,
    Track track,
    CancellationSignal cancellation,
    String message,
  ) {
    if (!ref.mounted ||
        generation != _playGeneration ||
        state.catalogTrack?.key != track.key ||
        cancellation.isCancelled) {
      return;
    }
    state = state.copyWith(lyricsLoading: false, lyricsError: message);
  }

  /// 按指定排序加载评论;通过 RequestScope 代次与取消信号丢弃过期结果,
  /// 资源曲目(若有)优先于曲库曲目参与查询。
  Future<void> _loadComments(
    Track track,
    int generation, {
    required CommentSort sort,
    bool forceRefresh = false,
  }) async {
    _commentsCancellation?.cancel();
    final cancellation = _commentsCancellation = CancellationSignal();
    state = state.copyWith(
      commentsLoading: true,
      clearComments: true,
      commentsSort: sort,
    );
    final scope = RequestScope(
      requestId: 'player-comments-$generation-${sort.name}',
      generation: generation,
      deadline: DateTime.now().toUtc().add(const Duration(seconds: 12)),
      cancellation: cancellation,
      forceRefresh: forceRefresh,
    );
    try {
      final comments = await ref
          .read(playerCommentsLoaderProvider)(
            state.resourceTrack ?? track,
            scope,
            sort,
          )
          .timeout(const Duration(seconds: 12));
      if (!ref.mounted ||
          generation != _playGeneration ||
          state.catalogTrack?.key != track.key ||
          cancellation.isCancelled) {
        return;
      }
      state = state.copyWith(
        comments: comments == null
            ? null
            : CommentsDocument(
                trackKey: track.key,
                items: comments.items,
                total: comments.total,
                sort: comments.sort,
                fetchedAt: comments.fetchedAt,
              ),
        commentsLoading: false,
        clearComments: comments == null,
      );
    } on CatalogException catch (error) {
      _setCommentsError(generation, track, cancellation, error.error.message);
    } on TimeoutException {
      _setCommentsError(generation, track, cancellation, '评论加载超时，请重试');
    } catch (_) {
      _setCommentsError(generation, track, cancellation, '评论加载失败，请重试');
    } finally {
      cancellation.cancel();
      if (identical(_commentsCancellation, cancellation)) {
        _commentsCancellation = null;
      }
    }
  }

  /// 设置评论加载错误;仅当代次与曲目仍匹配且未被取消时生效。
  void _setCommentsError(
    int generation,
    Track track,
    CancellationSignal cancellation,
    String message,
  ) {
    if (!ref.mounted ||
        generation != _playGeneration ||
        state.catalogTrack?.key != track.key ||
        cancellation.isCancelled) {
      return;
    }
    state = state.copyWith(commentsLoading: false, commentsError: message);
  }

  /// 用本地条目整体替换播放队列并指定起始曲目;房间模式下忽略。
  void playQueue(
    List<PlaybackQueueItem> queue, {
    PlaybackQueueItem? startTrack,
  }) {
    if (_roomId != null) return;
    if (queue.isEmpty) return;
    _roomSession = false;
    _leaveCatalogPlayback();
    _queueChanged();
    final start = startTrack ?? queue.first;
    state = state.copyWith(
      currentTrack: start,
      queue: queue,
      catalogTracks: const {},
      isPlaying: true,
      progress: 0,
      playbackPosition: Duration.zero,
    );
  }

  /// 用曲库曲目整体替换播放队列,并解析播放第一首。
  void playLibraryQueue(List<Track> tracks) {
    unawaited(playCatalogQueue(tracks));
  }

  /// 播放/暂停切换:房间模式广播给全房;曲库播放解析中时忽略,其余直接翻转状态。
  void togglePlay() {
    if (_roomId != null) {
      _sendRoomControl(state.isPlaying ? 'room.pause' : 'room.play');
      return;
    }
    if (state.currentTrack == null) return;
    if (state.catalogTrack != null) {
      if (_pendingCatalogGeneration != null) return;
      if (state.isPlaying) {
        pause();
      } else {
        resume();
      }
      return;
    }
    state = state.copyWith(isPlaying: !state.isPlaying);
  }

  /// 暂停播放:房间模式广播暂停;投屏时作废代次后暂停远端;
  /// 曲库播放置 _userPaused 并作废未完成的解析，防止引擎事件覆盖暂停态。
  Future<void> pause() async {
    if (_roomId != null) {
      _sendRoomControl('room.pause');
      return;
    }
    final remote = _remoteOutput;
    if (remote != null) {
      ++_playGeneration;
      _pendingCatalogGeneration = null;
      await remote.pauseRemote();
      if (ref.mounted) {
        state = state.copyWith(isPlaying: false, isLoading: false);
      }
      return;
    }
    if (state.catalogTrack != null) {
      _ensurePrefetch().pause();
      _userPaused = true;
      _stopListening();
      if (_pendingCatalogGeneration != null) {
        ++_playGeneration;
        _pendingCatalogGeneration = null;
      }
      state = state.copyWith(isPlaying: false, isLoading: false);
      await ref.read(audioPlaybackServiceProvider).pause();
    } else {
      state = state.copyWith(isPlaying: false);
    }
  }

  /// 处理系统媒体控制/通知栏按钮转发的操作(play/pause/seek/stop/上下曲/收藏),
  /// 并映射到对应的房间或投屏分支。
  Future<void> _acceptLocalControl(String action, Duration? position) async {
    if (!ref.mounted) return;
    switch (action) {
      case 'play':
        await resume();
      case 'pause':
        await pause();
      case 'seek':
        if (position != null) seekSeconds(position.inSeconds);
      case 'stop':
        if (_remoteOutput case final remote?) {
          await remote.stopPlayback();
          if (ref.mounted) state = state.copyWith(isPlaying: false);
          return;
        }
        if (_roomId != null) {
          _sendRoomControl('room.pause');
          return;
        }
        _userPaused = true;
        _ensurePrefetch().invalidate();
        ++_playGeneration;
        _pendingCatalogGeneration = null;
        _stopListening();
        state = state.copyWith(
          isPlaying: false,
          isLoading: false,
          progress: 0,
          playbackPosition: Duration.zero,
        );
        await ref.read(audioPlaybackServiceProvider).stop();
      case 'previous':
        prev();
      case 'next':
        next();
      case 'favorite':
      case 'favorite.add':
      case 'favorite.remove':
        final current = state.catalogTrack;
        final key = current?.key.toString() ?? state.currentTrack?.id;
        if (key == null) return;
        final selected = state.favorites.contains(key);
        if (action == 'favorite.add' && selected ||
            action == 'favorite.remove' && !selected) {
          return;
        }
        toggleFav(key, track: current);
    }
  }

  /// 恢复播放:房间/投屏各走自身通道;曲库播放在错误或 idle 态下改为重新解析播放。
  Future<void> resume() async {
    if (_roomId != null) {
      _sendRoomControl('room.play');
      return;
    }
    final remote = _remoteOutput;
    if (remote != null) {
      if (_pendingCatalogGeneration != null) return;
      if (state.playbackError != null) {
        await playCatalogTrack(state.catalogTrack!);
      } else {
        await remote.resumeRemote();
        if (ref.mounted) state = state.copyWith(isPlaying: true);
      }
      return;
    }
    if (state.currentTrack == null) return;
    _userPaused = false;
    if (state.catalogTrack != null) {
      if (_pendingCatalogGeneration != null) return;
      final service = ref.read(audioPlaybackServiceProvider);
      if (state.playbackError != null ||
          service.currentPlaybackState.processingState ==
              AudioProcessingState.error ||
          service.currentPlaybackState.processingState ==
              AudioProcessingState.idle) {
        unawaited(playCatalogTrack(state.catalogTrack!));
      } else {
        await service.resume();
      }
      return;
    }
    state = state.copyWith(isPlaying: true);
  }

  /// 切换下一首:房间模式广播 next;按播放模式决定重播/随机/顺序推进,
  /// 曲库条目优先复用预取结果;队列走完且非循环时停止播放。
  void next({bool loop = false}) {
    if (_roomId != null) {
      _sendRoomControl('next');
      return;
    }
    final queue = state.queue;
    if (queue.isEmpty) return;
    final index = state.currentIndex;
    if (index < 0) {
      playQueuedTrack(queue.first.id);
      return;
    }

    // 手动与自动切歌都要遵循所选播放模式。loop 标记保留给自动列表循环路径,
    // 用户主动点击"下一首"时由模式分支决定行为。
    if (!loop) {
      switch (state.mode) {
        case PlaybackMode.singleLoop:
          _replayCurrent();
          return;
        case PlaybackMode.listLoop:
          loop = true;
        case PlaybackMode.shuffle:
          final claimed = _offlineOnly
              ? null
              : _ensurePrefetch().claimNext(skipFailed: false);
          if (claimed case (final track, final preparation)) {
            unawaited(playCatalogTrack(track, prepared: preparation));
          } else {
            _playRandom();
          }
          return;
        case PlaybackMode.sequence:
          break;
      }
    }

    final nextIndex = index + 1;
    if (nextIndex < queue.length) {
      playQueuedTrack(queue[nextIndex].id);
    } else if (loop) {
      playQueuedTrack(queue.first.id);
    } else {
      if (state.catalogTrack != null) {
        unawaited(_acceptLocalControl('stop', null));
      }
      state = state.copyWith(
        isPlaying: false,
        progress: 0,
        playbackPosition: Duration.zero,
      );
    }
  }

  /// 切换上一首:房间模式广播 previous;首曲或无匹配时回到队列第一首。
  void prev() {
    if (_roomId != null) {
      _sendRoomControl('previous');
      return;
    }
    final queue = state.queue;
    if (queue.isEmpty) return;
    final index = state.currentIndex;
    if (index <= 0) {
      playQueuedTrack(queue.first.id);
      return;
    }
    playQueuedTrack(queue[index - 1].id);
  }

  /// 按 0~1 比例拖动进度:房间模式广播 seek;曲库播放先更新本地状态再驱动引擎,
  /// 解析中禁止拖动以避免与未就绪的资源竞争。
  void seekTo(double fraction) {
    final duration = state.duration;
    if (state.currentTrack == null ||
        duration == null ||
        !fraction.isFinite ||
        _pendingCatalogGeneration != null) {
      return;
    }
    final position = Duration(
      milliseconds: (duration.inMilliseconds * fraction.clamp(0.0, 1.0))
          .round(),
    );
    if (_roomId != null) {
      _sendRoomControl('room.seek', position);
      return;
    }
    if (state.catalogTrack != null) {
      _lastAudiblePosition = null;
      state = state.copyWith(
        progress: position.inSeconds,
        playbackPosition: position,
      );
      unawaited(
        (_remoteOutput?.seekRemote(position) ??
                ref.read(audioPlaybackServiceProvider).seek(position))
            .catchError((Object error) {
              if (ref.mounted) {
                state = state.copyWith(playbackError: error.toString());
              }
            }),
      );
      return;
    }
    state = state.copyWith(
      progress: position.inSeconds,
      playbackPosition: position,
    );
  }

  /// 按秒数跳转进度,行为与 seekTo 一致但入参为绝对秒数并钳制到时长内。
  void seekSeconds(int seconds) {
    if (_roomId != null) {
      _sendRoomControl('room.seek', Duration(seconds: max(0, seconds)));
      return;
    }
    if (state.currentTrack == null || _pendingCatalogGeneration != null) return;
    final duration = state.duration;
    final bounded = duration == null
        ? max(0, seconds)
        : seconds.clamp(0, duration.inSeconds);
    if (state.catalogTrack != null) {
      _lastAudiblePosition = null;
      final position = Duration(seconds: bounded);
      state = state.copyWith(progress: bounded, playbackPosition: position);
      unawaited(
        (_remoteOutput?.seekRemote(position) ??
                ref.read(audioPlaybackServiceProvider).seek(position))
            .catchError((Object error) {
              if (ref.mounted) {
                state = state.copyWith(playbackError: error.toString());
              }
            }),
      );
      return;
    }
    state = state.copyWith(
      progress: bounded,
      playbackPosition: Duration(seconds: bounded),
    );
  }

  /// 循环切换到下一个播放模式;房间模式下不可更改。
  void cycleMode() {
    if (_roomId != null) return;
    const modes = PlaybackMode.values;
    final nextIndex = (modes.indexOf(state.mode) + 1) % modes.length;
    setMode(modes[nextIndex]);
  }

  /// 设置播放模式:模式影响预取顺序,因此同步递增队列版本并作废预取计划。
  void setMode(PlaybackMode mode) {
    if (_roomId != null) throw StateError('一起听期间暂不支持修改播放模式');
    if (state.mode == mode) return;
    _queueRevision++;
    _ensurePrefetch().invalidate();
    state = state.copyWith(mode: mode);
  }

  /// 设置本地引擎音量(0~1);投屏期间音量由远端设备控制,直接拒绝。
  Future<void> setVolume(double volume) async {
    if (_remoteOutput != null) throw StateError('投屏期间暂不支持修改远程音量');
    if (!volume.isFinite || volume < 0 || volume > 1) {
      throw ArgumentError.value(volume, 'volume');
    }
    final bounded = volume.clamp(0.0, 1.0).toDouble();
    await ref
        .read(audioPlaybackServiceProvider)
        .setVolume(bounded)
        .timeout(const Duration(seconds: 5));
    if (ref.mounted) state = state.copyWith(volume: bounded);
  }

  /// 供需要感知成败的调用方使用的可等待 seek 指令;钳制到有效时长,
  /// 房间/投屏/本地分别路由,并在完成后按代次校验再回写状态。
  Future<void> seekPosition(Duration position) async {
    if (state.currentTrack == null) throw StateError('当前没有正在播放的歌曲');
    if (_pendingCatalogGeneration != null) throw StateError('歌曲正在加载，请稍后再调整进度');
    final duration = state.duration;
    final bounded = position < Duration.zero
        ? Duration.zero
        : duration != null && position > duration
        ? duration
        : position;
    if (_roomId != null) {
      final control = _roomControl;
      if (control == null) throw StateError('一起听暂不支持调整进度');
      await control('room.seek', bounded).timeout(const Duration(seconds: 5));
      return;
    }
    final trackId = state.currentTrack!.id;
    final generation = _playGeneration;
    if (state.catalogTrack != null) {
      await (_remoteOutput?.seekRemote(bounded) ??
              ref.read(audioPlaybackServiceProvider).seek(bounded))
          .timeout(const Duration(seconds: 5));
    }
    if (ref.mounted &&
        generation == _playGeneration &&
        state.currentTrack?.id == trackId) {
      _lastAudiblePosition = null;
      state = state.copyWith(
        progress: bounded.inSeconds,
        playbackPosition: bounded,
      );
    }
  }

  /// 是否有一次倍速设置尚未完成,防止快速连点导致引擎 speed 调用交错。
  bool _ratePending = false;

  /// 设置播放倍速(仅白名单档位);投屏不支持,房间模式下忽略。
  Future<void> setRate(double rate) async {
    if (_remoteOutput != null) throw StateError('投屏暂不支持倍速');
    if (_roomId != null) return;
    if (_ratePending || ![0.5, 0.75, 1.0, 1.25, 1.5, 2.0].contains(rate)) {
      return;
    }
    _ratePending = true;
    try {
      if (state.catalogTrack != null) {
        await ref
            .read(audioPlaybackServiceProvider)
            .setSpeed(rate)
            .timeout(const Duration(seconds: 5));
      }
      if (ref.mounted) state = state.copyWith(rate: rate);
    } finally {
      _ratePending = false;
    }
  }

  /// 睡眠定时器到点:投屏直接暂停;本地按是否仍在解析分别选择停止或暂停,
  /// 并置用户暂停标记防止引擎事件把播放态"复活"。
  Future<void> expireSleepTimer() async {
    if (_remoteOutput != null) {
      await pause();
      return;
    }
    _userPaused = true;
    int generation;
    // 先作废旧的曲目解析代次,再停止引擎,避免解析完成后自动开播。
    if (_pendingCatalogGeneration != null) {
      ++_playGeneration;
      generation = _playGeneration;
      _pendingCatalogGeneration = null;
      await ref
          .read(audioPlaybackServiceProvider)
          .stop()
          .timeout(const Duration(seconds: 5));
    } else if (state.catalogTrack != null) {
      generation = _playGeneration;
      await ref
          .read(audioPlaybackServiceProvider)
          .pause()
          .timeout(const Duration(seconds: 5));
    } else {
      generation = _playGeneration;
    }
    if (ref.mounted && generation == _playGeneration) {
      _stopListening();
      state = state.copyWith(isPlaying: false, isLoading: false);
    }
  }

  int _nextFavoriteTimestamp([int count = 1]) {
    var maxExisting = 0;
    for (final ts in state.favoriteAddedAt.values) {
      if (ts > maxExisting) maxExisting = ts;
    }
    final now = DateTime.now().millisecondsSinceEpoch;
    return now >= maxExisting + count ? now : maxExisting + count;
  }

  /// 切换收藏:同步维护收藏 key 集（最新收藏在前）与曲库元数据映射;
  /// 若命中当前播放曲目,顺带把收藏态同步给资源引擎(通知栏按钮)。
  void toggleFav(String id, {Track? track}) {
    final catalogTracks = Map<String, Track>.of(state.favoriteCatalogTracks);
    final addedAt = Map<String, int>.of(state.favoriteAddedAt);
    final Set<String> favorites;
    if (state.favorites.contains(id)) {
      favorites = Set<String>.of(state.favorites)..remove(id);
      catalogTracks.remove(id);
      addedAt.remove(id);
    } else {
      favorites = <String>{id, ...state.favorites};
      addedAt[id] = _nextFavoriteTimestamp();
      final current = state.catalogTrack;
      final metadata =
          track ??
          (current != null && current.key.toString() == id ? current : null);
      if (metadata != null) catalogTracks[id] = metadata;
    }
    _updateFavorites(favorites, catalogTracks, addedAt);
  }

  /// 整批加入收藏并一次保存（新增曲目置顶在前），返回新增的收藏数。
  int addFavoriteTracks(Iterable<Track> tracks) {
    final catalogTracks = Map<String, Track>.of(state.favoriteCatalogTracks);
    final addedAt = Map<String, int>.of(state.favoriteAddedAt);
    final incoming = <String>[];
    final seenIncoming = <String>{};
    for (final track in tracks) {
      final id = track.key.toString();
      if (!state.favorites.contains(id) && seenIncoming.add(id)) {
        incoming.add(id);
      }
      // 旧版收藏可能只保存了歌曲 ID。补全这些条目，使它们能在收藏页显示。
      catalogTracks.putIfAbsent(id, () => track);
    }
    final added = incoming.length;
    if (added > 0 ||
        catalogTracks.length > state.favoriteCatalogTracks.length) {
      if (added > 0) {
        final base = _nextFavoriteTimestamp(added);
        for (var i = 0; i < incoming.length; i++) {
          addedAt[incoming[i]] = base - i;
        }
      }
      final favorites = <String>{...incoming, ...state.favorites};
      _updateFavorites(favorites, catalogTracks, addedAt);
    }
    return added;
  }

  /// 整批取消收藏并一次保存，返回实际移除的数量。
  int removeFavoriteIds(Iterable<String> ids) {
    final targetIds = ids.toSet();
    if (targetIds.isEmpty) return 0;
    final favorites = Set<String>.of(state.favorites);
    final catalogTracks = Map<String, Track>.of(state.favoriteCatalogTracks);
    final addedAt = Map<String, int>.of(state.favoriteAddedAt);
    var removed = 0;
    for (final id in targetIds) {
      if (favorites.remove(id)) removed += 1;
      catalogTracks.remove(id);
      addedAt.remove(id);
    }
    if (removed > 0) {
      _updateFavorites(favorites, catalogTracks, addedAt);
    }
    return removed;
  }

  void _updateFavorites(
    Set<String> favorites,
    Map<String, Track> catalogTracks,
    Map<String, int> favoriteAddedAt,
  ) {
    final currentId = state.catalogTrack?.key.toString();
    final currentFavorite = favorites.contains(currentId);
    final favoriteChanged =
        currentFavorite != state.favorites.contains(currentId);
    state = state.copyWith(
      favorites: favorites,
      favoriteAddedAt: favoriteAddedAt,
      favoriteCatalogTracks: catalogTracks,
    );
    if (favoriteChanged) {
      try {
        final playback = ref.read(audioPlaybackServiceProvider);
        if (playback is ResourcePlaybackService) {
          (playback as ResourcePlaybackService).setFavorite(currentFavorite);
        }
      } catch (_) {
        // 音频 handler 尚未初始化时，收藏仍可保存。
      }
    }
    _saveLibrary();
  }

  /// 指定曲目是否已收藏。
  bool isFav(String id) => state.favorites.contains(id);

  /// 切换歌手关注状态并持久化。
  void toggleFollow(String artistName) {
    final set = Set<String>.of(state.followedArtists);
    if (set.contains(artistName)) {
      set.remove(artistName);
    } else {
      set.add(artistName);
    }
    state = state.copyWith(followedArtists: set);
    _saveLibrary();
  }

  /// 歌手是否已关注。
  bool isFollowed(String artistName) =>
      state.followedArtists.contains(artistName);

  /// 切换歌单/合集收藏状态并持久化。
  void toggleCollection(String id) {
    final set = Set<String>.of(state.savedCollections);
    if (set.contains(id)) {
      set.remove(id);
    } else {
      set.add(id);
    }
    state = state.copyWith(savedCollections: set);
    _saveLibrary();
  }

  /// 歌单/合集是否已收藏。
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
    _saveLibrary();
    return true;
  }

  /// 移除自建歌单;名称不存在时不做改动。
  void removePlaylist(String name) {
    final next = state.createdPlaylists.where((item) => item != name).toList();
    if (next.length == state.createdPlaylists.length) return;
    state = state.copyWith(createdPlaylists: next);
    _saveLibrary();
  }

  /// 追加到队尾;已在队列中时去重跳过。
  void addToQueue(PlaybackQueueItem track) {
    if (state.queue.any((t) => t.id == track.id)) return;
    _queueChanged();
    state = state.copyWith(queue: [...state.queue, track]);
  }

  /// 从队列移除条目;移除的是当前曲目时顺延播放下一条,队列空则整体停止。
  void removeFromQueue(String id) {
    if (_roomId != null) return;
    final current = state.currentTrack;
    final index = state.currentIndex;
    final newQueue = state.queue.where((t) => t.id != id).toList();
    if (newQueue.length == state.queue.length) return;
    _queueChanged();
    final catalogTracks = {...state.catalogTracks}..remove(id);
    state = state.copyWith(queue: newQueue, catalogTracks: catalogTracks);
    if (current != null && current.id == id) {
      if (newQueue.isEmpty) {
        _leaveCatalogPlayback();
        state = state.copyWith(
          clearCurrentTrack: true,
          isPlaying: false,
          progress: 0,
          playbackPosition: Duration.zero,
        );
      } else {
        playQueuedTrack(newQueue[index.clamp(0, newQueue.length - 1)].id);
      }
    }
  }

  /// 清空播放队列但保留当前曲目(无当前曲目时清空一切)。
  void clearQueueKeepingCurrent() {
    if (_roomId != null) return;
    final current = state.currentTrack;
    if (current == null) {
      _queueChanged();
      state = state.copyWith(queue: const [], catalogTracks: const {});
      return;
    }
    _queueChanged();
    state = state.copyWith(
      queue: [current],
      catalogTracks: {current.id: ?state.catalogTrack},
    );
  }

  /// 播放队列中指定 id 的条目;曲库条目走解析播放并沿用离线标记,本地条目仅切换状态。
  void playQueuedTrack(String id) {
    if (_roomId != null) return;
    final track = state.queue.where((t) => t.id == id).firstOrNull;
    if (track == null) return;
    _roomSession = false;
    final catalog = state.catalogTracks[id];
    if (catalog != null) {
      unawaited(playCatalogTrack(catalog, offlineOnly: _offlineOnly));
      return;
    }
    _leaveCatalogPlayback();
    state = state.copyWith(
      currentTrack: track,
      progress: 0,
      playbackPosition: Duration.zero,
      isPlaying: true,
    );
  }

  /// 用 [tracks] 整体替换当前播放队列,并从第一首开始播放。
  Future<void> playCatalogQueue(
    List<Track> tracks, {
    Track? startTrack,
    bool offlineOnly = false,
  }) async {
    if (_roomId != null) return;
    if (tracks.isEmpty) return;
    _roomSession = false;
    final start =
        startTrack != null && tracks.any((t) => t.key == startTrack.key)
        ? startTrack
        : tracks.first;
    final prepared = offlineOnly
        ? null
        : _ensurePrefetch().takePreparedFor(start);
    _queueChanged();
    final items = [for (final track in tracks) _catalogQueueItem(track)];
    state = state.copyWith(
      queue: items,
      isPlaying: false,
      catalogTracks: {
        for (var index = 0; index < items.length; index++)
          items[index].id: tracks[index],
      },
    );
    await playCatalogTrack(start, prepared: prepared, offlineOnly: offlineOnly);
  }

  /// 插队播放:把条目移到当前曲目之后的下一位,重复条目先移除再插入。
  void playNext(PlaybackQueueItem track) {
    final current = state.currentTrack;
    if (current != null && current.id == track.id) return;
    final queue = List<PlaybackQueueItem>.of(state.queue);
    queue.removeWhere((t) => t.id == track.id);
    final currentIndex = queue.indexWhere((t) => t.id == current?.id);
    final insertIndex = currentIndex < 0 ? 0 : currentIndex + 1;
    queue.insert(insertIndex.clamp(0, queue.length), track);
    _queueChanged();
    state = state.copyWith(queue: queue);
  }

  /// 曲库曲目追加到队尾;空闲时顺带预热该曲目,播放中则更新预取计划。
  void enqueueCatalogTrack(Track track) {
    final item = _catalogQueueItem(track);
    if (state.queue.any((value) => value.id == item.id)) return;
    _queueChanged();
    state = state.copyWith(
      catalogTracks: {...state.catalogTracks, item.id: track},
      queue: [...state.queue, item],
    );
    if (state.catalogTrack == null) {
      primeCatalogTracks([track]);
    }
  }

  /// 曲库曲目插队到下一位;空闲无当前曲目时直接播放它。
  void playCatalogNext(Track track) {
    if (state.currentTrack == null) {
      unawaited(playCatalogTrack(track));
      return;
    }
    final item = _catalogQueueItem(track);
    state = state.copyWith(
      catalogTracks: {...state.catalogTracks, item.id: track},
    );
    playNext(item);
  }

  /// 把曲库曲目包装为队列条目,使其能统一进入播放队列展示。
  PlaybackQueueItem _catalogQueueItem(Track track) =>
      PlaybackQueueItem(track: track, catalogTrack: track);
}

/// 音频引擎层失败的包装异常,携带可直接展示的用户提示文案。
final class PlaybackEngineFailure implements Exception {
  /// 以指定提示文案创建引擎失败异常。
  const PlaybackEngineFailure(this.message);

  /// 面向用户的失败提示。
  final String message;
}

/// 将各类播放异常翻译为面向用户的中文提示文案。
String playbackFailureMessage(Object error) => switch (error) {
  OfflinePlaybackException() => '离线模式下没有可用的音频文件',
  PlaybackEngineFailure(:final message) => message,
  FileSystemException() => '本地音频已移动、被清理或不可读取，请刷新本地音乐',
  SourceException(error: AppError(code: ErrorCodes.noActiveSource)) =>
    '音源未激活，请到“音源与插件”开启已导入的音源后重试',
  SourceException(:final error) => error.message,
  CatalogException(:final error) => '无法获取曲目详情：${error.message}',
  TimeoutException() => '获取播放资源超时，请重试',
  PlayerException(:final code) => '音频加载失败（$code），请重试或更换音源',
  _ => '播放失败，请重试或更换音源',
};

/// 归类播放异常所属的失败阶段,供日志与远程诊断按阶段统计。
String playbackFailurePhase(Object error) => switch (error) {
  OfflinePlaybackException() => 'playback.offline',
  PlaybackEngineFailure() => 'playback.audio',
  SourceException(error: AppError(code: ErrorCodes.noActiveSource)) =>
    'playback.noActiveSource',
  SourceException() => 'playback.resolve',
  CatalogException() => 'playback.metadata',
  PlayerException() => 'playback.audio',
  TimeoutException() => 'playback.timeout',
  _ => 'playback.start',
};

/// 播放器全局状态入口,界面通过它读写播放状态并调用传输指令。
final playerProvider = NotifierProvider<PlayerNotifier, PlayerState>(
  PlayerNotifier.new,
);

/// 歌词加载器签名:按曲目与请求作用域取歌词,不可用时返回 null。
typedef PlayerLyricsLoader = Future<LyricsDocument?> Function(
  Track track,
  RequestScope scope,
);

/// 歌词加载器注入点;默认为空实现,由目录层在启动时注入真实加载逻辑。
final playerLyricsLoaderProvider = Provider<PlayerLyricsLoader>(
  (ref) =>
      (_, _) async => null,
);

/// 评论加载器签名:按曲目、请求作用域与排序取评论,不可用时返回 null。
typedef PlayerCommentsLoader = Future<CommentsDocument?> Function(
  Track track,
  RequestScope scope,
  CommentSort sort,
);

/// 评论加载器注入点;默认为空实现,由目录层在启动时注入真实加载逻辑。
final playerCommentsLoaderProvider = Provider<PlayerCommentsLoader>(
  (ref) =>
      (_, _, _) async => null,
);
