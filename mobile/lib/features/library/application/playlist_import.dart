import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/data/catalog/catalog_providers.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/domain/repositories/music_catalog_repository.dart';
import 'package:noramusic/domain/services/platform_request_scheduler.dart';
import 'package:noramusic/features/library/application/collect_playlist.dart';
import 'package:noramusic/features/library/application/playlist_reference.dart';
import 'package:noramusic/features/library/application/qishui_import.dart';
export 'package:noramusic/features/library/application/qishui_import.dart'
    show isUnavailableImport;
export 'package:noramusic/features/library/application/playlist_reference.dart'
    show parsePlaylistReference, detectPlaylistSource;

/// 歌单导入服务的全局 provider，聚合目录仓库、引用解析器与汽水导入服务。
final playlistImportServiceProvider = Provider(
  (ref) => PlaylistImportService(
    ref.watch(musicCatalogRepositoryProvider),
    resolver: ref.watch(playlistReferenceResolverProvider),
    qishui: ref.watch(qishuiImportProvider),
  ),
);

/// 一次歌单导入的完整结果：目录键、歌单信息和全部曲目。
class ImportedPlaylist {
  /// 用平台歌单键、歌单元信息和曲目列表构造导入结果。
  const ImportedPlaylist(this.key, this.playlist, this.tracks);
  final CatalogEntityKey key;
  final Playlist playlist;
  final List<Track> tracks;
  /// 与收藏流程一致的本地歌单 ID，保证导入与收藏复用同一份本地副本。
  String get localId => collectedPlaylistId(key.source.value, key.remoteId);
}

/// 把用户粘贴的分享链接或 ID 解析为可导入的歌单快照。
class PlaylistImportService {
  /// [resolver] 负责短链/分享码解析，[qishui] 仅在处理汽水来源时使用。
  PlaylistImportService(this.repository, {this.resolver, this.qishui});
  final QishuiImportService? qishui;
  final PlaylistReferenceResolver? resolver;
  final MusicCatalogRepository repository;

  /// 预览导入内容：解析引用、读取歌单元信息并完整收集曲目。
  ///
  /// 汽水来源没有标准目录接口，必须走专用的 [QishuiImportService] 通道；
  /// 其他来源先解析出歌单键，再逐页校验式拉取曲目，空歌单视为无效输入。
  Future<ImportedPlaylist> preview(
    String input,
    String source,
    RequestScope scope, {
    void Function(int count)? onProgress,
    void Function(String message)? onStage,
  }) async {
    final lifetime = RequestLifetime(scope)..check();
    if (source == 'qs') {
      final reader = qishui;
      if (reader == null) throw const FormatException('汽水歌单读取服务不可用');
      final result = await lifetime.wait(
        reader.preview(input, scope, onStage: onStage),
      );
      lifetime.check();
      return ImportedPlaylist(result.key, result.playlist, result.tracks);
    }
    final key = resolver == null
        ? parsePlaylistReference(input, source)
        : await lifetime.wait(resolver!.resolve(input, source, scope));
    lifetime.check();
    final playlist = await lifetime.wait(
      repository.playlist(key, scope: scope),
    );
    final tracks = await collectPlaylistTracks(
      repository,
      key,
      scope,
      onProgress: onProgress ?? (_) {},
    );
    lifetime.check();
    if (tracks.isEmpty) throw const FormatException('歌单没有可导入的歌曲');
    return ImportedPlaylist(key, playlist, List.unmodifiable(tracks));
  }
}
