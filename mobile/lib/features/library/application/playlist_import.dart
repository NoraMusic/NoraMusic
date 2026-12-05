import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/data/catalog/catalog_providers.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/domain/repositories/music_catalog_repository.dart';
import 'package:noramusic/domain/services/platform_request_scheduler.dart';
import 'package:noramusic/features/library/application/collect_playlist.dart';
import 'package:noramusic/features/library/application/playlist_reference.dart';
export 'package:noramusic/features/library/application/playlist_reference.dart'
    show parsePlaylistReference, detectPlaylistSource;

/// 识别旧版导入的不可播放占位曲目。
bool isUnavailableImport(Track track) =>
    track.key.sourceCode.value == 'import_unavailable' &&
    !track.requiresSourceMatching;

/// 歌单导入使用目录仓库和分享链接解析器。
final playlistImportServiceProvider = Provider(
  (ref) => PlaylistImportService(
    ref.watch(musicCatalogRepositoryProvider),
    resolver: ref.watch(playlistReferenceResolverProvider),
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
  /// [resolver] 负责短链与分享码解析。
  PlaylistImportService(this.repository, {this.resolver});
  final PlaylistReferenceResolver? resolver;
  final MusicCatalogRepository repository;

  /// 预览导入内容：解析引用、读取歌单元信息并完整收集曲目。
  Future<ImportedPlaylist> preview(
    String input,
    String source,
    RequestScope scope, {
    void Function(int count)? onProgress,
    void Function(String message)? onStage,
  }) async {
    final lifetime = RequestLifetime(scope)..check();
    final key = resolver == null
        ? parsePlaylistReference(input, source)
        : await lifetime.wait(resolver!.resolve(input, source, scope));
    lifetime.check();
    final isQishui = key.source == SourceCode.qs;
    // 汽水导入和同步需要平台新版本的歌单，不能拿已有的发现缓存当作同步结果。
    final catalogScope = isQishui && !scope.forceRefresh
        ? RequestScope(
            requestId: scope.requestId,
            generation: scope.generation,
            deadline: scope.deadline,
            cancellation: scope.cancellation,
            priority: scope.priority,
            forceRefresh: true,
          )
        : scope;
    final playlist = await lifetime.wait(
      repository.playlist(key, scope: catalogScope),
    );
    final tracks = await collectPlaylistTracks(
      repository,
      key,
      catalogScope,
      onProgress: (count, total) {
        onProgress?.call(count);
        if (isQishui && total != null) onStage?.call('已读取 $count / $total 首');
      },
    );
    lifetime.check();
    if (tracks.isEmpty) throw const FormatException('歌单没有可导入的歌曲');
    return ImportedPlaylist(
      key,
      isQishui ? playlist.copyWith(kind: PlaylistKind.localImport) : playlist,
      List.unmodifiable(
        isQishui
            ? tracks.map((track) => track.withImportSource(SourceCode.qs))
            : tracks,
      ),
    );
  }
}
