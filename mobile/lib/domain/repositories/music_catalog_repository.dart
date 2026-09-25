import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';

abstract interface class MusicCatalogRepository {
  CatalogCapabilities capabilities(SourceCode source);
  Future<CatalogSearchPage> search(
    SearchRequest request, {
    required RequestScope scope,
  });
  Future<CatalogPage<Playlist>> recommendedPlaylists(
    CatalogListRequest request, {
    required RequestScope scope,
  });
  Future<Playlist> playlist(
    CatalogEntityKey key, {
    required RequestScope scope,
  });
  Future<CatalogPage<Track>> playlistTracks(
    CatalogEntityKey key,
    PageRequest page, {
    required RequestScope scope,
  });
  Future<Track> trackDetails(SongKey key, {required RequestScope scope});
}
