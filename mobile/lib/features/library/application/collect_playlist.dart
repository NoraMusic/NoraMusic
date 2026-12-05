import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/domain/repositories/music_catalog_repository.dart';
import 'package:noramusic/domain/services/platform_request_scheduler.dart';

/// 为收藏的平台歌单生成本地唯一 ID，格式为 `catalog-playlist:<来源>:<远端ID>`。
String collectedPlaylistId(String source, String id) =>
    'catalog-playlist:$source:$id';

/// 逐页读取平台歌单并返回完整曲目列表。
///
/// 只有在所有分页都通过完整性校验后，本地副本才会被发布；任何一页出现
/// 页码错乱、警告、数据倒退或总量不足，都视为分页停滞并抛出异常，
/// 避免把残缺的歌单静默写入收藏。
Future<List<Track>> collectPlaylistTracks(
  MusicCatalogRepository repository,
  CatalogEntityKey key,
  RequestScope scope, {
  required void Function(int count, int? total) onProgress,
}) async {
  final tracks = <SongKey, Track>{};
  final fingerprints = <String>{};
  final cursors = <String>{};
  final isQishui = key.source == SourceCode.qs;
  String? nextCursor;
  int? expectedTotal;
  var rawCount = 0;
  final lifetime = RequestLifetime(scope);
  for (var page = 1; page <= 500; page++) {
    final result = await lifetime.wait(
      repository.playlistTracks(
        key,
        PageRequest(page: page, pageSize: 100, cursor: nextCursor),
        scope: scope,
      ),
    );
    final info = result.pageInfo;
    final count = info.providerRawCount ?? result.items.length;
    final fingerprint = info.providerPageFingerprint;
    final cursor = info.nextCursor;
    expectedTotal ??= info.total;
    final before = tracks.length;
    for (final track in result.items) {
      tracks[track.key] = track;
    }
    rawCount += count;
    final inconsistentQishuiPage =
        isQishui &&
        ((scope.forceRefresh && result.stale) ||
            expectedTotal == null ||
            info.total != expectedTotal ||
            expectedTotal > 10000 ||
            tracks.length != rawCount ||
            rawCount > expectedTotal ||
            (info.hasMore && (cursor == null || rawCount == expectedTotal)));
    if (info.page != page ||
        result.warnings.isNotEmpty ||
        (count > 0 && result.items.isEmpty) ||
        (fingerprint != null && !fingerprints.add(fingerprint)) ||
        (cursor != null && info.hasMore && !cursors.add(cursor)) ||
        (info.hasMore && (count == 0 || tracks.length == before)) ||
        inconsistentQishuiPage ||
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
    onProgress(tracks.length, info.total);
    lifetime.check();
    if (!info.hasMore) return tracks.values.toList(growable: false);
    nextCursor = cursor;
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
