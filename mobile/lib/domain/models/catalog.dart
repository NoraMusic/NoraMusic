import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';

part 'catalog.freezed.dart';

enum SearchType { track, artist, album, playlist }

enum CatalogSort { hot, newItems }

enum PlaylistKind {
  publicRecommendation,
  userOwned,
  favorite,
  saved,
  remote,
  localImport,
}

@freezed
abstract class Playlist with _$Playlist {
  const factory Playlist({
    required String id,
    required PlaylistKind kind,
    required String title,
    String? description,
    Uri? coverUrl,
    String? ownerId,
    SourceCode? sourceCode,
    @Default(1) int version,
    @Default(false) bool isPublic,
    required DateTime createdAt,
    required DateTime updatedAt,
  }) = _Playlist;
}

@freezed
abstract class PageInfo with _$PageInfo {
  const factory PageInfo({
    required int page,
    required int pageSize,
    int? total,
    required bool hasMore,
    String? nextCursor,
    String? providerPageFingerprint,
    int? providerRawCount,
  }) = _PageInfo;
}

final class PageRequest {
  PageRequest({this.page = 1, this.pageSize = 20, this.cursor}) {
    if (page < 1 || pageSize < 1 || pageSize > 100) {
      throw FormatException('Invalid pagination');
    }
  }

  final int page;
  final int pageSize;
  final String? cursor;
}

final class SearchRequest {
  SearchRequest({
    required String query,
    this.page = 1,
    this.pageSize = 20,
    required this.source,
    this.type = SearchType.track,
  }) : query = query.trim() {
    if (this.query.isEmpty || page < 1 || pageSize < 1 || pageSize > 100) {
      throw FormatException('Invalid search request');
    }
  }

  final String query;
  final int page;
  final int pageSize;
  final SourceCode source;
  final SearchType type;
}

@freezed
abstract class CatalogListRequest with _$CatalogListRequest {
  const factory CatalogListRequest({
    required SourceCode source,
    required PageRequest page,
    String? category,
    @Default(CatalogSort.hot) CatalogSort sort,
  }) = _CatalogListRequest;
}

enum CatalogEntityKind { playlist, artist, album, chart }

@freezed
abstract class CatalogEntityKey with _$CatalogEntityKey {
  const factory CatalogEntityKey({
    required SourceCode source,
    required String remoteId,
    required CatalogEntityKind kind,
  }) = _CatalogEntityKey;
}

@freezed
abstract class CatalogPage<T> with _$CatalogPage<T> {
  const factory CatalogPage({
    required List<T> items,
    required PageInfo pageInfo,
    required DateTime fetchedAt,
    @Default(false) bool stale,
    @Default(<AppError>[]) List<AppError> warnings,
  }) = _CatalogPage<T>;
}

@freezed
abstract class CatalogSearchPage with _$CatalogSearchPage {
  const factory CatalogSearchPage({
    required String query,
    required SourceCode source,
    required PageInfo pageInfo,
    @Default(<Track>[]) List<Track> tracks,
    @Default(<ArtistRef>[]) List<ArtistRef> artists,
    @Default(<AlbumRef>[]) List<AlbumRef> albums,
    @Default(<Playlist>[]) List<Playlist> playlists,
    required DateTime fetchedAt,
    @Default(false) bool stale,
    @Default(<AppError>[]) List<AppError> warnings,
  }) = _CatalogSearchPage;
}

@freezed
abstract class CatalogCapabilities with _$CatalogCapabilities {
  const factory CatalogCapabilities({
    required SourceCode sourceCode,
    @Default(<SearchType>{}) Set<SearchType> searchTypes,
    @Default(false) bool recommendedPlaylists,
    @Default(false) bool playlistTracks,
    @Default(false) bool trackDetails,
    @Default(false) bool artistDetails,
    @Default(false) bool albumDetails,
    @Default(false) bool artistTracks,
    @Default(false) bool albumTracks,
    @Default(false) bool charts,
    @Default(false) bool lyrics,
    @Default(false) bool comments,
    @Default(false) bool cover,
  }) = _CatalogCapabilities;
}

@freezed
abstract class SourceCapability with _$SourceCapability {
  const factory SourceCapability({
    @Default(<String>{}) Set<String> actions,
    @Default(<String>{}) Set<String> qualities,
  }) = _SourceCapability;
}

enum SearchStatus { initial, loading, content, empty, error, unavailable }

@freezed
abstract class SearchState with _$SearchState {
  const factory SearchState({
    @Default('') String query,
    required SourceCode source,
    @Default(SearchStatus.initial) SearchStatus status,
    CatalogSearchPage? result,
    AppError? error,
    @Default(1) int page,
    @Default(false) bool hasMore,
    @Default(false) bool isLoadingMore,
    AppError? nextPageError,
    @Default(0) int requestGeneration,
  }) = _SearchState;
}
