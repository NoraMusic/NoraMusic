import 'package:noramusic/data/catalog/adapters/shared/catalog_json.dart';
import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/catalog_entities.dart';
import 'package:noramusic/domain/models/catalog_operation.dart';
import 'package:noramusic/domain/models/cover_resource.dart';
import 'package:noramusic/domain/models/comments.dart';
import 'package:noramusic/domain/models/lyrics.dart';
import 'package:noramusic/domain/models/platform_page_rules.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/domain/models/playlist_category.dart';
import 'package:noramusic/domain/services/music_platform_strategy.dart';

abstract class CatalogStrategy implements MusicPlatformStrategy {
  @override
  Future<List<PlaylistCategory>> playlistCategories({
    required RequestScope scope,
  }) async => unsupported();
  @override
  String get adapterVersion => '1';
  Never unsupported() =>
      throw catalogFailure(ErrorCodes.catalogUnsupported, '此平台暂未接入该目录能力');
  void requireSource(SourceCode source) {
    if (source != code) throw const FormatException('Wrong platform');
  }

  void requirePlaylist(CatalogEntityKey key) {
    requireSource(key.source);
    if (key.kind != CatalogEntityKind.playlist) {
      throw const FormatException('Expected playlist');
    }
    requiredText(key.remoteId);
  }

  void requireSearch(SearchRequest request) {
    requireSource(request.source);
    if (request.type != SearchType.track) unsupported();
  }

  void requireList(CatalogListRequest request, {bool newItems = false}) {
    requireSource(request.source);
    if (request.category != null ||
        (!newItems && request.sort == CatalogSort.newItems)) {
      unsupported();
    }
  }

  @override
  PlatformPageRules pageRulesFor(CatalogOperation operation) {
    if (operation == CatalogOperation.charts && capabilities.charts) {
      return PlatformPageRules(
        firstPage: 1,
        pageSizeMode: PlatformPageSizeMode.variable,
        maxPageSize: 100,
        hasMoreRule: PlatformHasMoreRule.total,
      );
    }
    if (!{
      CatalogOperation.search,
      CatalogOperation.recommendedPlaylists,
      CatalogOperation.playlistTracks,
    }.contains(operation)) {
      unsupported();
    }
    return PlatformPageRules(
      firstPage: 1,
      pageSizeMode: PlatformPageSizeMode.variable,
      maxPageSize: 100,
      hasMoreRule: PlatformHasMoreRule.total,
    );
  }

  @override
  Future<Artist> getArtist(
    CatalogEntityKey key, {
    required RequestScope scope,
  }) async => unsupported();
  @override
  Future<Album> getAlbum(
    CatalogEntityKey key, {
    required RequestScope scope,
  }) async => unsupported();
  @override
  Future<CatalogPage<Track>> getArtistTracks(
    CatalogEntityKey key,
    PageRequest page, {
    required RequestScope scope,
  }) async => unsupported();
  @override
  Future<CatalogPage<Track>> getAlbumTracks(
    CatalogEntityKey key,
    PageRequest page, {
    required RequestScope scope,
  }) async => unsupported();
  @override
  Future<CatalogPage<Playlist>> charts(
    CatalogListRequest request, {
    required RequestScope scope,
  }) async => unsupported();
  @override
  Future<LyricsDocument?> getLyrics(
    Track track, {
    required RequestScope scope,
  }) async => unsupported();
  @override
  Future<CommentsDocument> getComments(
    Track track, {
    required CommentSort sort,
    required RequestScope scope,
  }) async => unsupported();
  @override
  Future<CoverResource?> getCover(
    Track track, {
    required RequestScope scope,
  }) async => unsupported();
}
