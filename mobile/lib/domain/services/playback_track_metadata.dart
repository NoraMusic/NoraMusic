import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/domain/repositories/music_catalog_repository.dart';
import 'package:noramusic/domain/services/platform_request_scheduler.dart';

/// Recover provider metadata for a public room snapshot without sharing
/// resolver payloads through the room protocol.
Future<Track> playbackTrackMetadata(
  MusicCatalogRepository catalog,
  Track track, {
  required RequestScope scope,
}) async {
  final lifetime = RequestLifetime(scope)..check();
  if (track.providerPayload != null) return track;

  final capabilities = catalog.capabilities(track.key.sourceCode);
  if (capabilities.searchTypes.contains(SearchType.track)) {
    try {
      final result = await lifetime.wait(
        catalog.search(
          SearchRequest(
            query: track.title,
            source: track.key.sourceCode,
            page: 1,
            pageSize: 50,
          ),
          scope: scope,
        ),
      );
      // A matching title is not enough: room members must resolve one SongKey.
      for (final candidate in result.tracks) {
        if (candidate.key == track.key && candidate.providerPayload != null) {
          return candidate;
        }
      }
    } on Exception catch (error) {
      lifetime.check();
      if (error is CatalogException && error.error.code == 'Cancelled') {
        rethrow;
      }
      if (!capabilities.trackDetails) rethrow;
      // The details endpoint remains the fallback when search is unavailable.
    }
  }

  lifetime.check();
  if (capabilities.trackDetails) {
    final candidate = await lifetime.wait(
      catalog.trackDetails(track.key, scope: scope),
    );
    if (candidate.key == track.key && candidate.providerPayload != null) {
      return candidate;
    }
  }
  throw CatalogException(
    AppError(
      code: ErrorCodes.metadataIncomplete,
      message: '未能恢复该歌曲的播放信息，请稍后重试',
      kind: AppErrorKind.notFound,
      retryable: true,
      fieldErrors: {'platform': track.key.sourceCode.value},
    ),
  );
}
