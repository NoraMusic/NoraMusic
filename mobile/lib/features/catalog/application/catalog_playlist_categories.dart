import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/data/catalog/catalog_providers.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/playlist_category.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/services/platform_request_scheduler.dart';
import 'package:noramusic/features/catalog/application/catalog_discovery.dart';

/// 聚合分类按名称合并，同时保存每个平台的筛选 ID。允许部分平台加载失败。
final playlistCategoriesProvider = FutureProvider.autoDispose
    .family<List<PlaylistCategory>, String>((ref, selection) async {
      final repository = ref.watch(musicCatalogRepositoryProvider);
      final aggregate = selection == 'all';
      final sources = aggregate
          ? discoverySources(
              repository,
              ref.watch(musicPlatformRegistryProvider).registeredSources,
              (capabilities) => capabilities.recommendedPlaylists,
            )
          : [SourceCode(selection)];
      final cancellation = CancellationSignal();
      ref.onDispose(cancellation.cancel);
      final scope = RequestScope(
        requestId: 'playlist-categories-$selection',
        generation: 0,
        cancellation: cancellation,
        forceRefresh: ref.isRefresh,
        deadline: DateTime.now().toUtc().add(const Duration(seconds: 15)),
      );
      final lifetime = RequestLifetime(scope);

      Future<
        ({SourceCode source, List<PlaylistCategory>? items, Object? error})
      >
      load(SourceCode source) async {
        try {
          final categories = await lifetime.wait(
            repository.playlistCategories(source, scope: scope),
          );
          return (source: source, items: categories, error: null);
        } catch (error) {
          return (source: source, items: null, error: error);
        }
      }

      try {
        final results = await Future.wait(sources.map(load));
        if (scope.isCancelled) throw requestFailure('Cancelled');
        final loaded = results.where((result) => result.items != null).toList();
        if (loaded.isEmpty && results.isNotEmpty) throw results.first.error!;

        final categories = <String, PlaylistCategory>{};
        final maxCount = loaded.fold(
          0,
          (max, item) => math.max(max, item.items!.length),
        );
        for (var index = 0; index < maxCount; index++) {
          for (final result in loaded) {
            final items = result.items!;
            if (index >= items.length) continue;
            final item = items[index];
            final name = item.name.trim();
            if (name.isEmpty || item.id.trim().isEmpty) continue;
            final id = aggregate ? name.toLowerCase() : item.id;
            final previous = categories[id];
            categories[id] = PlaylistCategory(
              id: id,
              name: aggregate ? previous?.name ?? name : name,
              group: item.group.isEmpty ? previous?.group ?? '' : item.group,
              hot: item.hot || (previous?.hot ?? false),
              sourceIds: {result.source: item.id, ...?previous?.sourceIds},
            );
          }
        }
        return [
          for (final item in categories.values)
            PlaylistCategory(
              id: item.id,
              name: item.name,
              group: item.group,
              hot: item.hot,
              sourceIds: Map.unmodifiable(item.sourceIds),
            ),
        ];
      } finally {
        cancellation.cancel();
      }
    }, retry: (_, _) => null);

/// 分类重建只要平台和分类 ID 没变，就可以复用之前选好的封面。
final class CategoryCoverQuery {
  CategoryCoverQuery(PlaylistCategory category)
    : id = category.id,
      sourceIds = Map.unmodifiable(category.sourceIds);

  final String id;
  final Map<SourceCode, String> sourceIds;

  @override
  bool operator ==(Object other) =>
      other is CategoryCoverQuery &&
      other.id == id &&
      mapEquals(other.sourceIds, sourceIds);

  @override
  int get hashCode => Object.hash(
    id,
    Object.hashAllUnordered(
      sourceIds.entries.map((entry) => Object.hash(entry.key, entry.value)),
    ),
  );
}

/// 为分类选取一个平台封面，平台无图时依次尝试同名分类的其他来源。
final categoryCoverProvider = FutureProvider.autoDispose
    .family<({Uri url, SourceCode source})?, CategoryCoverQuery>((
      ref,
      category,
    ) async {
      final repository = ref.watch(musicCatalogRepositoryProvider);
      final cancellation = CancellationSignal();
      ref.onDispose(cancellation.cancel);
      final scope = RequestScope(
        requestId: 'category-cover-${category.id}',
        priority: RequestPriority.metadata,
        generation: 0,
        deadline: DateTime.now().toUtc().add(const Duration(seconds: 10)),
        cancellation: cancellation,
      );
      final lifetime = RequestLifetime(scope);
      try {
        await lifetime.wait(SchedulerBinding.instance.endOfFrame);
        final sources = category.sourceIds.entries.toList();
        final offset = category.id.hashCode.abs();
        for (var index = 0; index < sources.length; index++) {
          lifetime.check();
          final entry = sources[(offset + index) % sources.length];
          try {
            final page = await lifetime.wait(
              repository.recommendedPlaylists(
                CatalogListRequest(
                  source: entry.key,
                  page: PageRequest(pageSize: 6),
                  category: entry.value,
                ),
                scope: scope,
              ),
            );
            final covers = page.items
                .where((item) => item.coverUrl != null)
                .toList();
            if (covers.isNotEmpty) {
              final item = covers[offset % covers.length];
              // 离屏会销毁卡片。保留成功选中的地址，滚回来时可直接查图片缓存。
              if (!page.stale && ref.mounted) {
                final link = ref.keepAlive();
                final timer = Timer(const Duration(minutes: 15), link.close);
                ref.onDispose(timer.cancel);
              }
              return (
                url: item.coverUrl!,
                source: item.sourceCode ?? entry.key,
              );
            }
          } catch (_) {
            // 该平台不可用时继续尝试下一个。
          }
        }
        return null;
      } catch (_) {
        return null;
      } finally {
        cancellation.cancel();
      }
    });
