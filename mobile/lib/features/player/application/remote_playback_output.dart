import 'package:noramusic/domain/models/track.dart';

/// 远端播放输出接口：手机保留播放队列并作为控制器，实际音频由远端设备
/// （如投播/一起听的对端）负责播放。
abstract interface class RemotePlaybackOutput {
  /// 让远端播放指定曲目。
  Future<void> playTrack(Track track);
  /// 暂停远端播放。
  Future<void> pauseRemote();
  /// 恢复远端播放。
  Future<void> resumeRemote();
  /// 让远端跳转到指定播放位置。
  Future<void> seekRemote(Duration position);
  /// 停止远端播放。
  Future<void> stopPlayback();
}
