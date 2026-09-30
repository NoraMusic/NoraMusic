import 'dart:async';

import 'package:audio_service/audio_service.dart' as audio_service;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/player/application/audio_playback_service.dart';
import '../../domain/models/track.dart' as domain;
import 'playback_state_provider.dart';

/// PlaybackStateProvider 的实际实现
///
/// 连接到应用的 AudioPlaybackService，提供播放状态给主题脚本
class PlaybackStateProviderImpl implements PlaybackStateProvider {
  PlaybackStateProviderImpl({
    required this.playbackService,
  }) {
    _init();
  }

  final PlaybackService playbackService;

  // 状态缓存
  audio_service.PlaybackState? _currentState;
  audio_service.MediaItem? _currentMediaItem;

  // 事件流控制器
  final _stateController = StreamController<PlaybackState>.broadcast();
  final _trackController = StreamController<Track?>.broadcast();
  final _positionController = StreamController<Duration>.broadcast();
  final _playlistController = StreamController<List<Track>>.broadcast();

  // 订阅
  StreamSubscription<audio_service.PlaybackState>? _stateSub;
  StreamSubscription<audio_service.MediaItem?>? _mediaItemSub;

  /// 初始化订阅
  void _init() {
    // 订阅播放状态变化
    _stateSub = playbackService.playbackStates.listen((state) {
      _currentState = state;
      _stateController.add(_convertPlaybackState(state));

      // 发送位置更新
      if (state.position != null) {
        _positionController.add(state.position);
      }
    });

    // 订阅媒体项变化
    _mediaItemSub = playbackService.mediaItems.listen((mediaItem) {
      _currentMediaItem = mediaItem;
      final track = _convertMediaItemToTrack(mediaItem);
      _trackController.add(track);
    });
  }

  @override
  bool get isPlaying {
    final playing = _currentState?.playing ?? false;
    final processingState = _currentState?.processingState;
    return playing &&
           processingState != audio_service.AudioProcessingState.idle &&
           processingState != audio_service.AudioProcessingState.completed;
  }

  @override
  bool get isPaused {
    final playing = _currentState?.playing ?? false;
    return !playing &&
           _currentState?.processingState != audio_service.AudioProcessingState.idle;
  }

  @override
  bool get isStopped {
    return _currentState?.processingState == audio_service.AudioProcessingState.idle;
  }

  @override
  bool get isLoading {
    final processingState = _currentState?.processingState;
    return processingState == audio_service.AudioProcessingState.loading ||
           processingState == audio_service.AudioProcessingState.buffering;
  }

  @override
  Duration get position {
    return _currentState?.position ?? Duration.zero;
  }

  @override
  Duration get duration {
    return _currentMediaItem?.duration ?? Duration.zero;
  }

  @override
  double get progress {
    final pos = position.inMilliseconds;
    final dur = duration.inMilliseconds;
    if (dur <= 0) return 0.0;
    return (pos / dur).clamp(0.0, 1.0);
  }

  @override
  Track? get currentTrack {
    return _convertMediaItemToTrack(_currentMediaItem);
  }

  @override
  List<Track> get playlist {
    // TODO: 从播放队列获取
    // 需要访问播放队列服务
    return [];
  }

  @override
  int get currentIndex {
    // TODO: 从播放队列获取当前索引
    return -1;
  }

  @override
  PlaybackMode get playbackMode {
    // TODO: 从播放选项获取
    // 需要访问 playback_options
    return PlaybackMode.sequential;
  }

  @override
  bool get isRepeatOne {
    return playbackMode == PlaybackMode.repeatOne;
  }

  @override
  bool get isRepeatAll {
    return playbackMode == PlaybackMode.repeatAll;
  }

  @override
  bool get isShuffle {
    return playbackMode == PlaybackMode.shuffle;
  }

  @override
  double get volume {
    // TODO: 从音频效果控制器获取
    return 1.0;
  }

  @override
  double get speed {
    return _currentState?.speed ?? 1.0;
  }

  @override
  Stream<PlaybackState> get onStateChange => _stateController.stream;

  @override
  Stream<Track?> get onTrackChange => _trackController.stream;

  @override
  Stream<Duration> get onPositionChange => _positionController.stream;

  @override
  Stream<List<Track>> get onPlaylistChange => _playlistController.stream;

  /// 转换 audio_service.PlaybackState 到主题 API 的 PlaybackState
  PlaybackState _convertPlaybackState(audio_service.PlaybackState state) {
    if (state.playing) {
      return PlaybackState.playing;
    }

    switch (state.processingState) {
      case audio_service.AudioProcessingState.idle:
        return PlaybackState.stopped;
      case audio_service.AudioProcessingState.loading:
      case audio_service.AudioProcessingState.buffering:
        return PlaybackState.loading;
      case audio_service.AudioProcessingState.ready:
      case audio_service.AudioProcessingState.completed:
        return PlaybackState.paused;
      default:
        return PlaybackState.stopped;
    }
  }

  /// 转换 MediaItem 到主题 API 的 Track
  Track? _convertMediaItemToTrack(audio_service.MediaItem? mediaItem) {
    if (mediaItem == null) return null;

    return Track(
      id: mediaItem.id,
      name: mediaItem.title,
      artist: mediaItem.artist ?? 'Unknown Artist',
      album: mediaItem.album,
      coverUrl: mediaItem.artUri?.toString(),
      duration: mediaItem.duration,
      coverGradient: null, // TODO: 从封面提取颜色
    );
  }

  /// 释放资源
  void dispose() {
    _stateSub?.cancel();
    _mediaItemSub?.cancel();
    _stateController.close();
    _trackController.close();
    _positionController.close();
    _playlistController.close();
  }
}

/// Riverpod Provider
final playbackStateProviderImplProvider = Provider<PlaybackStateProviderImpl>((ref) {
  final service = ref.watch(audioPlaybackServiceProvider);
  final provider = PlaybackStateProviderImpl(playbackService: service);
  ref.onDispose(provider.dispose);
  return provider;
});
