import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/domain/models/provider_payload.dart';
import 'package:noramusic/domain/repositories/music_catalog_repository.dart';
import 'package:noramusic/domain/services/platform_request_scheduler.dart';
import 'package:noramusic/domain/services/qishui_track_metadata.dart';

/// 为公开房间快照恢复曲目在原平台的元数据，而不通过房间协议转发明细载荷。
Future<Track> playbackTrackMetadata(
  MusicCatalogRepository catalog,
  Track track, {
  required RequestScope scope,
}) async {
  final lifetime = RequestLifetime(scope)..check();
  if (qishuiPlaybackKey(track.key) != null) {
    return withQishuiPlaybackMetadata(track);
  }
  // 收藏/歌单持久化的曲目可能只保存了部分平台元数据。部分载荷通常只够
  // 展示或返回试听地址，必须重新拉取完整详情后再交给音源解析器。
  if (track.providerPayload?.completeness == PayloadCompleteness.complete) {
    return track;
  }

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
      // 仅标题匹配还不够：房间成员必须解析到同一个 SongKey。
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
      // 搜索不可用时，详情接口作为兜底。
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
