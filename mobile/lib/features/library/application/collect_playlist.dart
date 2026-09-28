import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/domain/repositories/music_catalog_repository.dart';
import 'package:noramusic/domain/services/platform_request_scheduler.dart';

String collectedPlaylistId(String source, String id) =>
    'catalog-playlist:$source:$id';

/// A local copy is published only after every provider page has been validated.
Future<List<Track>> collectPlaylistTracks(
  MusicCatalogRepository repository,
  CatalogEntityKey key,
  RequestScope scope, {
  required void Function(int) onProgress,
}) async {
  final tracks = <SongKey, Track>{};
  final fingerprints = <String>{};
  final cursors = <String>{};
  var rawCount = 0;
  final lifetime = RequestLifetime(scope);
  for (var page = 1; page <= 500; page++) {
    final result = await lifetime.wait(
      repository.playlistTracks(
        key,
        PageRequest(page: page, pageSize: 100),
        scope: scope,
      ),
    );
    final info = result.pageInfo;
    final count = info.providerRawCount ?? result.items.length;
    final fingerprint = info.providerPageFingerprint;
    final cursor = info.nextCursor;
    final before = tracks.length;
    for (final track in result.items) {
      tracks[track.key] = track;
    }
    rawCount += count;
    if (info.page != page ||
        result.warnings.isNotEmpty ||
        (count > 0 && result.items.isEmpty) ||
        (fingerprint != null && !fingerprints.add(fingerprint)) ||
        (cursor != null && info.hasMore && !cursors.add(cursor)) ||
        (info.hasMore && (count == 0 || tracks.length == before)) ||
        (!info.hasMore && info.total != null && rawCount < info.total!)) {
      throw const CatalogException(
        AppError(
          code: ErrorCodes.paginationStalled,
          message: '歌单未能完整读取，请重试',
          kind: AppErrorKind.network,
          retryable: true,
        ),
      );
    }
    onProgress(tracks.length);
    lifetime.check();
    if (!info.hasMore) return tracks.values.toList(growable: false);
  }
  throw const CatalogException(
    AppError(
      code: ErrorCodes.paginationStalled,
      message: '歌单页数超出本次收藏范围',
      kind: AppErrorKind.validation,
      retryable: false,
    ),
  );
}
