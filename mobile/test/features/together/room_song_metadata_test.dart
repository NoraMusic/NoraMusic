import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/data/together/room_protocol.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/cover_resource.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/domain/repositories/music_catalog_repository.dart';
import 'package:noramusic/features/together/application/room_song_metadata.dart';

Track song(String source, String id, int? duration) => Track(
  key: SongKey(sourceCode: SourceCode(source), remoteSongId: id),
  title: '同名歌曲',
  artists: const [ArtistRef(name: '歌手')],
  duration: duration == null ? null : Duration(seconds: duration),
  sourceLabel: source,
  createdAt: DateTime.utc(2026),
  updatedAt: DateTime.utc(2026),
);

class CatalogStub implements MusicCatalogRepository {
  CatalogStub(this.track);
  final Track track;
  bool emptySearch = false;
  bool staleSearch = false;
  bool detailsFail = false;
  int detailsCalls = 0;
  @override
  CatalogCapabilities capabilities(SourceCode source) => CatalogCapabilities(
    sourceCode: source,
    searchTypes: {SearchType.track},
    trackDetails: true,
    cover: true,
  );
  @override
  Future<CatalogSearchPage> search(
    SearchRequest request, {
    required RequestScope scope,
  }) async => CatalogSearchPage(
    query: request.query,
    source: request.source,
    fetchedAt: DateTime.utc(2026),
    pageInfo: const PageInfo(page: 1, pageSize: 50, hasMore: false),
    tracks: [
      song(track.key.sourceCode.value, 'other-id', 30),
      if (!emptySearch)
        staleSearch
            ? song(track.key.sourceCode.value, track.key.remoteSongId, 3)
            : track,
    ],
  );
  @override
  Future<Track> trackDetails(SongKey key, {required RequestScope scope}) async {
    detailsCalls++;
    if (detailsFail) throw StateError('details unavailable');
    return track;
  }

  @override
  Future<CoverResource?> cover(
    Track requested, {
    required RequestScope scope,
  }) async => CoverResource(
    sourceCode: requested.key.sourceCode,
    remoteId: requested.key.remoteSongId,
    uri: Uri.parse('https://example.com/resolved-cover.jpg'),
    fetchedAt: DateTime.utc(2026),
    expiresAt: DateTime.utc(2027),
    cacheKey: 'cover',
  );
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

RequestScope scope() => RequestScope(
  requestId: 'test',
  generation: 0,
  cancellation: CancellationSignal(),
  deadline: DateTime.now().toUtc().add(const Duration(seconds: 15)),
  forceRefresh: true,
);

void main() {
  for (final source in ['kw', 'wy']) {
    test(
      '$source replaces stale duration and resolves cover before creating room snapshot',
      () async {
        final original = song(source, '1001', 3);
        final catalog = CatalogStub(song(source, '1001', 240));
        final fresh = await RoomSongMetadata(catalog)
            .refresh(original, scope: scope());
        final snapshot = RoomTrack.fromTrack(fresh).toJson();
        expect(snapshot['key'], original.key.toString());
        expect(snapshot['durationMs'], 240000);
        expect(snapshot['coverUrl'], 'https://example.com/resolved-cover.jpg');
        expect(original.duration, const Duration(seconds: 3));
      },
    );
    test(
      '$source uses same-ID details when title search omits the song',
      () async {
        final catalog = CatalogStub(song(source, '1001', 240))
          ..emptySearch = true;
        final fresh = await RoomSongMetadata(catalog)
            .refresh(song(source, '1001', null), scope: scope());
        expect(catalog.detailsCalls, 1);
        expect(fresh.key.remoteSongId, '1001');
        expect(fresh.duration, const Duration(seconds: 240));
      },
    );
    test('$source falls back to same-ID search when details fail', () async {
      final catalog = CatalogStub(song(source, '1001', 240))
        ..detailsFail = true;
      final fresh = await RoomSongMetadata(catalog)
          .refresh(song(source, '1001', 3), scope: scope());
      expect(fresh.key.remoteSongId, '1001');
      expect(fresh.duration, const Duration(seconds: 240));
    });
    test(
      '$source prefers same-ID details over a stale non-zero search duration',
      () async {
        final catalog = CatalogStub(song(source, '1001', 240))
          ..staleSearch = true;
        final fresh = await RoomSongMetadata(catalog)
            .refresh(song(source, '1001', 3), scope: scope());
        expect(catalog.detailsCalls, 1);
        expect(fresh.duration, const Duration(seconds: 240));
      },
    );
  }
  test(
    'keeps the original track when metadata refresh is unavailable',
    () async {
      final catalog = CatalogStub(song('wy', '1001', null));
      final result = await RoomSongMetadata(catalog)
          .refresh(song('wy', '1001', 3), scope: scope());
      expect(result.key.remoteSongId, '1001');
      expect(result.duration, const Duration(seconds: 3));
    },
  );
}
