import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/provider_payload.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/domain/repositories/music_catalog_repository.dart';
import 'package:noramusic/domain/services/playback_track_metadata.dart';

class _Catalog implements MusicCatalogRepository {
  List<Track> results = [];
  int searches = 0;
  int details = 0;
  late Track detail;

  @override
  Future<CatalogSearchPage> search(
    SearchRequest request, {
    required RequestScope scope,
  }) async {
    searches++;
    expect(request.source, SourceCode.kw);
    expect(request.query, 'Song');
    return CatalogSearchPage(
      query: request.query,
      source: request.source,
      pageInfo: const PageInfo(page: 1, pageSize: 50, hasMore: false),
      tracks: results,
      fetchedAt: DateTime.now().toUtc(),
    );
  }

  @override
  Future<Track> trackDetails(SongKey key, {required RequestScope scope}) async {
    details++;
    return detail;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  final key = SongKey(sourceCode: SourceCode.kw, remoteSongId: '42');
  Track track(String id) {
    final songKey = SongKey(sourceCode: SourceCode.kw, remoteSongId: id);
    final now = DateTime.now().toUtc();
    return Track(
      key: songKey,
      title: 'Song',
      artists: const [ArtistRef(name: 'Artist')],
      sourceLabel: 'kw',
      providerPayload: ProviderPayload(
        key: songKey,
        fetchedAt: now,
        completeness: PayloadCompleteness.partial,
        musicInfo: {
          'source': 'kw',
          'songmid': id,
          'name': 'Song',
          'singer': 'Artist',
          'meta': {'songId': id},
        },
      ),
      createdAt: now,
      updatedAt: now,
    );
  }

  final snapshot = Track(
    key: key,
    title: 'Song',
    artists: const [ArtistRef(name: 'Artist')],
    sourceLabel: 'kw',
    createdAt: DateTime.now().toUtc(),
    updatedAt: DateTime.now().toUtc(),
  );
  RequestScope scope() => RequestScope(
    requestId: 'room-metadata-test',
    generation: 0,
    deadline: DateTime.now().toUtc().add(const Duration(seconds: 15)),
    cancellation: CancellationSignal(),
  );

  test('room metadata uses exact Kuwo search hit', () async {
    final catalog = _Catalog()
      ..results = [track('41'), track('42')]
      ..detail = track('42');
    final recovered = await playbackTrackMetadata(
      catalog,
      snapshot,
      scope: scope(),
    );
    expect(recovered.key, key);
    expect(recovered.providerPayload, isNotNull);
    expect(catalog.searches, 1);
    expect(catalog.details, 0);
  });

  test('room metadata falls back to details without an exact hit', () async {
    final catalog = _Catalog()
      ..results = [track('41')]
      ..detail = track('42');
    final recovered = await playbackTrackMetadata(
      catalog,
      snapshot,
      scope: scope(),
    );
    expect(recovered.key, key);
    expect(catalog.details, 1);
  });
}
