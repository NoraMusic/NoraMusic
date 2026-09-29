import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/domain/repositories/music_catalog_repository.dart';

/// Recover provider metadata for a public room snapshot without sharing
/// resolver payloads through the room protocol.
Future<Track> playbackTrackMetadata(
  MusicCatalogRepository catalog,
  Track track, {
  required RequestScope scope,
}) async {
  if (track.key.sourceCode == SourceCode.kw) {
    try {
      final result = await catalog.search(
        SearchRequest(
          query: track.title,
          source: track.key.sourceCode,
          page: 1,
          pageSize: 50,
        ),
        scope: scope,
      );
      for (final candidate in result.tracks) {
        if (candidate.key == track.key && candidate.providerPayload != null) {
          return candidate;
        }
      }
    } catch (_) {
      if (scope.isCancelled) rethrow;
      // The details endpoint remains the fallback when search is unavailable.
    }
  }
  return catalog.trackDetails(track.key, scope: scope);
}
