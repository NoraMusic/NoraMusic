import 'package:flutter/foundation.dart';

/// 播放状态提供者
///
/// 提供当前播放器的状态信息，包括播放状态、曲目信息、进度等。
/// 主题脚本可以根据这些状态实现响应式效果。
abstract class PlaybackStateProvider {
  // ========== 播放状态 ==========

  /// 是否正在播放
  bool get isPlaying;

  /// 是否已暂停
  bool get isPaused;

  /// 是否已停止
  bool get isStopped;

  /// 是否正在加载
  bool get isLoading;

  // ========== 播放进度 ==========

  /// 当前播放位置
  Duration get position;

  /// 曲目总时长
  ///
  /// 如果未知则为 Duration.zero
  Duration get duration;

  /// 播放进度（0.0 - 1.0）
  ///
  /// 等于 position / duration
  /// 如果 duration 为 0，返回 0.0
  double get progress;

  // ========== 当前曲目 ==========

  /// 当前播放的曲目
  ///
  /// 如果没有曲目则为 null
  Track? get currentTrack;

  /// 当前播放列表
  List<Track> get playlist;

  /// 当前曲目在播放列表中的索引
  ///
  /// 如果没有曲目则为 -1
  int get currentIndex;

  // ========== 播放模式 ==========

  /// 播放模式
  PlaybackMode get playbackMode;

  /// 是否正在循环播放当前曲目
  bool get isRepeatOne;

  /// 是否正在循环播放播放列表
  bool get isRepeatAll;

  /// 是否正在随机播放
  bool get isShuffle;

  // ========== 音量和速度 ==========

  /// 音量（0.0 - 1.0）
  double get volume;

  /// 播放速度
  ///
  /// 1.0 为正常速度，0.5 为半速，2.0 为两倍速
  double get speed;

  // ========== 事件流 ==========

  /// 播放状态变化流
  ///
  /// 当播放、暂停、停止状态改变时触发
  Stream<PlaybackState> get onStateChange;

  /// 曲目变化流
  ///
  /// 当切换到新曲目时触发
  Stream<Track?> get onTrackChange;

  /// 播放进度变化流
  ///
  /// 定期发出当前播放位置（通常每秒一次）
  Stream<Duration> get onPositionChange;

  /// 播放列表变化流
  Stream<List<Track>> get onPlaylistChange;
}

/// 播放状态枚举
enum PlaybackState {
  /// 已停止
  stopped,

  /// 正在播放
  playing,

  /// 已暂停
  paused,

  /// 正在加载
  loading,
}

/// 播放模式
enum PlaybackMode {
  /// 顺序播放
  sequential,

  /// 单曲循环
  repeatOne,

  /// 列表循环
  repeatAll,

  /// 随机播放
  shuffle,
}

/// 曲目信息
class Track {
  const Track({
    required this.id,
    required this.name,
    required this.artist,
    this.album,
    this.coverUrl,
    this.duration,
    this.coverGradient,
  });

  /// 曲目 ID
  final String id;

  /// 曲目名称
  final String name;

  /// 艺术家
  final String artist;

  /// 专辑名称
  final String? album;

  /// 封面图片 URL
  final String? coverUrl;

  /// 曲目时长
  final Duration? duration;

  /// 从封面提取的渐变色
  ///
  /// 主题可以使用这些颜色实现动态配色
  final List<int>? coverGradient;

  @override
  String toString() => 'Track(id: $id, name: $name, artist: $artist)';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Track && runtimeType == other.runtimeType && id == other.id;

  @override
  int get hashCode => id.hashCode;
}

/// 播放状态提供者的空实现
///
/// 当播放器不可用时使用
class NullPlaybackStateProvider implements PlaybackStateProvider {
  const NullPlaybackStateProvider();

  @override
  bool get isPlaying => false;

  @override
  bool get isPaused => false;

  @override
  bool get isStopped => true;

  @override
  bool get isLoading => false;

  @override
  Duration get position => Duration.zero;

  @override
  Duration get duration => Duration.zero;

  @override
  double get progress => 0.0;

  @override
  Track? get currentTrack => null;

  @override
  List<Track> get playlist => const [];

  @override
  int get currentIndex => -1;

  @override
  PlaybackMode get playbackMode => PlaybackMode.sequential;

  @override
  bool get isRepeatOne => false;

  @override
  bool get isRepeatAll => false;

  @override
  bool get isShuffle => false;

  @override
  double get volume => 1.0;

  @override
  double get speed => 1.0;

  @override
  Stream<PlaybackState> get onStateChange => const Stream.empty();

  @override
  Stream<Track?> get onTrackChange => const Stream.empty();

  @override
  Stream<Duration> get onPositionChange => const Stream.empty();

  @override
  Stream<List<Track>> get onPlaylistChange => const Stream.empty();
}
