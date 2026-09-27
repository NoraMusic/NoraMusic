import 'package:noramusic/core/services/service_support.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/features/library/application/track_download_service.dart';

class FakeDownloadService implements TrackDownloadService {
  int calls = 0;
  Future<String> Function(Track, ServiceCall, void Function(int, int)) respond =
      (_, _, progress) async {
        progress(100, 100);
        return 'test-completed-audio.mp3';
      };

  @override
  Future<String> download(
    Track track,
    ServiceCall call, {
    required void Function(int, int) onProgress,
  }) {
    calls++;
    return respond(track, call, onProgress);
  }
}
