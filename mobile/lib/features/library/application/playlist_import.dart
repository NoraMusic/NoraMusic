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

final playlistImportServiceProvider = Provider(
  (ref) => PlaylistImportService(
    ref.watch(musicCatalogRepositoryProvider),
    resolver: ref.watch(playlistReferenceResolverProvider),
    qishui: ref.watch(qishuiImportProvider),
  ),
);

class ImportedPlaylist {
  const ImportedPlaylist(this.key, this.playlist, this.tracks);
  final CatalogEntityKey key;
  final Playlist playlist;
  final List<Track> tracks;
  String get localId => collectedPlaylistId(key.source.value, key.remoteId);
}

class PlaylistImportService {
  PlaylistImportService(this.repository, {this.resolver, this.qishui});
  final QishuiImportService? qishui;
  final PlaylistReferenceResolver? resolver;
  final MusicCatalogRepository repository;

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
