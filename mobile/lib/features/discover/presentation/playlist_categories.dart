import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/data/catalog/catalog_providers.dart';
import 'package:noramusic/designsystem/nora_theme.dart';
import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/models/playlist_category.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/domain/services/platform_request_scheduler.dart';
import 'package:noramusic/features/catalog/application/catalog_feed.dart'
    show catalogError;

final playlistCategoriesProvider = NotifierProvider.autoDispose
    .family<PlaylistCategoriesController, PlaylistCategoriesState, String>(
      PlaylistCategoriesController.new,
    );

class PlaylistCategoriesState {
  const PlaylistCategoriesState({
    this.categories = const [],
    this.loading = true,
    this.error,
  });
  final List<PlaylistCategory> categories;
  final bool loading;
  final AppError? error;
}

class PlaylistCategoriesController extends Notifier<PlaylistCategoriesState> {
  PlaylistCategoriesController(this.source);
  final String source;
  CancellationSignal? _cancel;
  int _generation = 0;

  @override
  PlaylistCategoriesState build() {
    ref.watch(musicCatalogRepositoryProvider);
    ref.onDispose(() {
      _generation++;
      _cancel?.cancel();
    });
    final generation = _generation;
    scheduleMicrotask(() {
      if (ref.mounted && generation == _generation) _load(false);
    });
    return const PlaylistCategoriesState();
  }

  Future<void> refresh() => _load(true);

  Future<void> _load(bool forceRefresh) async {
    if (!ref.mounted) return;
    final generation = ++_generation;
    _cancel?.cancel();
    final cancel = _cancel = CancellationSignal();
    final previous = state;
    final scope = RequestScope(
      requestId: 'playlist-categories-$source',
      generation: generation,
      cancellation: cancel,
      forceRefresh: forceRefresh,
      deadline: DateTime.now().toUtc().add(const Duration(seconds: 15)),
    );
    state = PlaylistCategoriesState(categories: previous.categories);
    try {
      final result = await RequestLifetime(scope).wait(
        ref
            .read(musicCatalogRepositoryProvider)
            .playlistCategories(SourceCode(source), scope: scope),
      );
      if (ref.mounted && generation == _generation) {
        state = PlaylistCategoriesState(categories: result, loading: false);
      }
    } catch (error) {
      if (ref.mounted && generation == _generation) {
        state = PlaylistCategoriesState(
          categories: previous.categories,
          loading: false,
          error: catalogError(error),
        );
      }
    } finally {
      cancel.cancel();
    }
  }
}

class PlaylistCategories extends ConsumerWidget {
  const PlaylistCategories({
    super.key,
    required this.source,
    required this.selected,
    required this.onSelected,
  });
  final String source;
  final String selected;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(playlistCategoriesProvider(source));
    final categories = state.categories;
    final unique = <String, PlaylistCategory>{};
    for (final category in categories) {
      final previous = unique[category.id];
      unique[category.id] = PlaylistCategory(
        id: category.id,
        name: category.name,
        group: category.group.isEmpty ? previous?.group ?? '' : category.group,
        hot: category.hot || (previous?.hot ?? false),
      );
    }
    final hot = unique.values.where((item) => item.hot).toList();
    final visible = (hot.isEmpty ? unique.values : hot).take(8).toList();
    final chosen = unique[selected];
    if (chosen != null && !visible.any((item) => item.id == selected)) {
      visible.insert(0, chosen);
    }
    Widget chip(String id, String name) => Padding(
      padding: const EdgeInsets.only(right: 8),
      child: _CategoryPill(
        name: name,
        selected: selected == id,
        onTap: () => onSelected(id),
      ),
    );
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          chip('', '推荐'),
          if (state.loading)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 12),
              child: SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          if (state.error != null)
            TextButton.icon(
              icon: const Icon(Icons.refresh, size: 18),
              label: const Text('分类加载失败，重试'),
              onPressed: () => ref
                  .read(playlistCategoriesProvider(source).notifier)
                  .refresh(),
            ),
          for (final item in visible) chip(item.id, item.name),
          if (categories.isNotEmpty)
            IconButton(
              tooltip: '全部分类',
              icon: const Icon(Icons.category_outlined),
              onPressed: () async {
                final result = await showModalBottomSheet<String>(
                  context: context,
                  isScrollControlled: true,
                  useRootNavigator: true,
                  builder: (context) => SafeArea(
                    child: FractionallySizedBox(
                      heightFactor: 0.75,
                      child: ListView(
                        padding: const EdgeInsets.all(20),
                        children: [
                          Row(
                            children: [
                              const Expanded(
                                child: Text(
                                  '歌单分类',
                                  style: TextStyle(
                                    fontSize: 20,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              IconButton(
                                tooltip: '关闭',
                                onPressed: () => Navigator.pop(context),
                                icon: const Icon(Icons.close),
                              ),
                            ],
                          ),
                          for (final group
                              in unique.values
                                  .map((item) => item.group)
                                  .toSet()) ...[
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              child: Text(group.isEmpty ? '热门标签' : group),
                            ),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                for (final item in unique.values.where(
                                  (item) => item.group == group,
                                ))
                                  _CategoryPill(
                                    name: item.name,
                                    selected: item.id == selected,
                                    onTap: () =>
                                        Navigator.pop(context, item.id),
                                  ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                );
                if (result != null && context.mounted) onSelected(result);
              },
            ),
        ],
      ),
    );
  }
}

class _CategoryPill extends StatelessWidget {
  const _CategoryPill({
    required this.name,
    required this.selected,
    required this.onTap,
  });

  final String name;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          gradient: selected
              ? LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [ext.accent, ext.accentSecondary],
                )
              : null,
          color: selected ? null : ext.surface,
          borderRadius: NoraRadii.full,
          border: selected || !isDark ? null : Border.all(color: ext.border),
          boxShadow: selected || isDark ? null : NoraColors.cardShadow,
        ),
        child: Text(
          name,
          style: TextStyle(
            fontSize: 13,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
            color: selected ? Colors.white : ext.textPrimary,
          ),
        ),
      ),
    );
  }
}
