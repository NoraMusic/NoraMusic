import 'package:noramusic/core/services/service_support.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/features/library/application/track_download_service.dart';
import 'package:noramusic/features/library/application/download_rules.dart';
import 'package:noramusic/features/library/application/download_metadata.dart';

class FakeDownloadService implements TrackDownloadService {
  int calls = 0;
  DownloadRules? lastRules;
  DateTime? lastCreatedAt;
  AudioQuality? lastQuality;
  Track? resourceTrack;
  Future<String> Function(Track, ServiceCall, void Function(int, int)) respond =
      (_, _, progress) async {
        progress(100, 100);
        return 'test-completed-audio.mp3';
      };

  @override
  Future<TrackDownloadResult> download(
    Track track,
    ServiceCall call, {
    DownloadRules rules = const DownloadRules(),
    DateTime? createdAt,
    AudioQuality? quality,
    required void Function(int, int) onProgress,
  }) async {
    calls++;
    lastRules = rules;
    lastCreatedAt = createdAt;
    lastQuality = quality;
    return TrackDownloadResult(
      path: await respond(track, call, onProgress),
      resourceTrack: resourceTrack ?? track,
      quality: '320k',
    );
  }
}

class FakeMetadataService implements DownloadMetadataService {
  int calls = 0;
  Track? lastTrack;
  MetadataOutcome outcome = const MetadataOutcome();
  @override
  Future<MetadataOutcome> process(
    Track track,
    String path,
    DownloadRules rules,
    ServiceCall call,
  ) async {
    calls++;
    lastTrack = track;
    return outcome;
  }
}
