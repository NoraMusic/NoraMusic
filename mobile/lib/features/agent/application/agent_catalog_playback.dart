import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/repositories/music_catalog_repository.dart';
import 'package:noramusic/domain/services/platform_request_scheduler.dart';
import 'package:noramusic/features/agent/application/agent_track_matching.dart';

/// 在对播放器做任何变更之前，从平台目录解析出真实歌单；支持榜单与分类推荐，最多翻 10 页收集候选，按精确/包含匹配取第 resultIndex 项。
Future<Playlist> resolveAgentCatalogPlaylist({
  required MusicCatalogRepository repository,
  required Iterable<SourceCode> sources,
  required RequestScope scope,
  required bool charts,
  String? query,
  String? category,
  int resultIndex = 1,
}) async {
  final lifetime = RequestLifetime(scope);
  CatalogException? failure;
  var supported = false;
  var matchedCategory = category == null;
  for (final source in sources) {
    final capabilities = repository.capabilities(source);
    if (charts ? !capabilities.charts : !capabilities.recommendedPlaylists) {
      continue;
    }
    supported = true;
    try {
      String? categoryId;
      if (!charts && category != null) {
        if ({'全部', '所有', 'all'}.contains(normalizeAgentText(category))) {
          matchedCategory = true;
        } else {
          final categories = await lifetime.wait(
            repository.playlistCategories(source, scope: scope),
          );
          final wanted = normalizeAgentText(category);
          final match = categories
              .where(
                (item) =>
                    item.id == category ||
                    normalizeAgentText(item.name) == wanted,
              )
              .firstOrNull;
          if (match == null) continue;
          matchedCategory = true;
          categoryId = match.id;
        }
      }
      final playlists = <String, Playlist>{};
      for (var page = 1; page <= 10; page++) {
        final request = CatalogListRequest(
          source: source,
          page: PageRequest(page: page, pageSize: 100),
          category: categoryId,
        );
        final result = await lifetime.wait(
          charts
              ? repository.charts(request, scope: scope)
              : repository.recommendedPlaylists(request, scope: scope),
        );
        final before = playlists.length;
        for (final item in result.items) {
          if (item.id.trim().isNotEmpty && item.sourceCode == source) {
            playlists.putIfAbsent(item.id, () => item);
          }
        }
        if (!result.pageInfo.hasMore || playlists.length == before) break;
      }
      final wanted = normalizeAgentText(
        query ?? (charts ? category ?? '' : ''),
      );
      final exact = playlists.values
          .where((item) => normalizeAgentText(item.title) == wanted)
          .toList();
      final related = playlists.values
          .where(
            (item) =>
                wanted.isNotEmpty &&
                normalizeAgentText(item.title).contains(wanted) &&
                normalizeAgentText(item.title) != wanted,
          )
          .toList();
      final matches = wanted.isEmpty
          ? playlists.values.toList()
          : [...exact, ...related];
      if (matches.length >= resultIndex) return matches[resultIndex - 1];
    } on CatalogException catch (error) {
      if (scope.isCancelled ||
          scope.remaining(DateTime.now()) <= Duration.zero) {
        rethrow;
      }
      failure = error;
    }
  }
  if (failure != null) throw failure;
  throw CatalogException(
    AppError(
      code: supported ? 'CatalogNotFound' : ErrorCodes.catalogUnsupported,
      message: !supported
          ? (charts ? '当前平台不支持榜单' : '当前平台不支持分类推荐')
          : !matchedCategory
          ? '平台没有提供分类「$category」，请换一个分类名称'
          : (charts ? '没有找到匹配的榜单' : '该分类没有匹配的推荐歌单'),
      kind: supported ? AppErrorKind.notFound : AppErrorKind.unsupported,
      retryable: false,
    ),
  );
}
