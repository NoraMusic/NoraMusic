import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/models/playlist_category.dart';
import 'package:noramusic/domain/repositories/music_catalog_repository.dart';
import 'package:noramusic/features/agent/application/agent_catalog_playback.dart';

final class _FakeCatalogRepository implements MusicCatalogRepository {
  _FakeCatalogRepository(this.pages);

  final List<CatalogPage<Playlist>> pages;
  int chartCalls = 0;
  String? categorySeen;

  @override
  CatalogCapabilities capabilities(SourceCode source) => CatalogCapabilities(
    sourceCode: source,
    charts: true,
    recommendedPlaylists: true,
  );

  @override
  Future<List<PlaylistCategory>> playlistCategories(
    SourceCode source, {
    required RequestScope scope,
  }) async {
    return const [PlaylistCategory(id: 'mood', name: '伤感')];
  }

  @override
  Future<CatalogPage<Playlist>> charts(
    CatalogListRequest request, {
    required RequestScope scope,
  }) async {
    chartCalls++;
    return pages[request.page.page - 1];
  }

  @override
  Future<CatalogPage<Playlist>> recommendedPlaylists(
    CatalogListRequest request, {
    required RequestScope scope,
  }) async {
    categorySeen = request.category;
    return pages.first;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName} is not used');
}

Playlist _playlist(String id, String title) => Playlist(
  id: id,
  kind: PlaylistKind.remote,
  title: title,
  sourceCode: SourceCode.kw,
  createdAt: DateTime.utc(2026),
  updatedAt: DateTime.utc(2026),
);

CatalogPage<Playlist> _page(List<Playlist> items, {required bool hasMore}) =>
    CatalogPage(
      items: items,
      pageInfo: PageInfo(page: 1, pageSize: 100, hasMore: hasMore),
      fetchedAt: DateTime.utc(2026),
    );

RequestScope _scope() => RequestScope(
  requestId: 'test-agent-catalog',
  generation: 0,
  deadline: DateTime.now().toUtc().add(const Duration(seconds: 5)),
  cancellation: CancellationSignal(),
);

void main() {
  test(
    'exact chart title wins over related title from an earlier page',
    () async {
      final repository = _FakeCatalogRepository([
        _page([_playlist('related', '每日推荐精选')], hasMore: true),
        _page([_playlist('exact', '每日推荐')], hasMore: false),
      ]);

      final result = await resolveAgentCatalogPlaylist(
        repository: repository,
        sources: const [SourceCode.kw],
        scope: _scope(),
        charts: true,
        query: '每日推荐',
      );

      expect(result.id, 'exact');
      expect(repository.chartCalls, 2);
    },
  );

  test('category name is resolved to the provider category id', () async {
    final repository = _FakeCatalogRepository([
      _page([_playlist('mood-playlist', '伤感歌单')], hasMore: false),
    ]);

    final result = await resolveAgentCatalogPlaylist(
      repository: repository,
      sources: const [SourceCode.kw],
      scope: _scope(),
      charts: false,
      category: '伤感',
    );

    expect(result.id, 'mood-playlist');
    expect(repository.categorySeen, 'mood');
  });
}
