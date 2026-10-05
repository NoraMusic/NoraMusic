import 'package:noramusic/domain/models/track.dart';

/// Owns audio while the phone maintains the queue and acts as a controller.
abstract interface class RemotePlaybackOutput {
  Future<void> playTrack(Track track);
  Future<void> pauseRemote();
  Future<void> resumeRemote();
  Future<void> seekRemote(Duration position);
  Future<void> stopPlayback();
}
