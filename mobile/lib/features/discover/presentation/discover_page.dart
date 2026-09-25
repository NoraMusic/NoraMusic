import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/app/theme_mode_controller.dart';
import 'package:noramusic/designsystem/chart_card.dart';
import 'package:noramusic/designsystem/nora_components.dart';
import 'package:noramusic/designsystem/nora_theme.dart';
import 'package:noramusic/designsystem/playlist_card.dart';
import 'package:noramusic/designsystem/source_chip.dart';
import 'package:noramusic/designsystem/view_states.dart';
import 'package:noramusic/features/discover/presentation/discover_notifier.dart';
import 'package:noramusic/features/discover/presentation/mock_discover_data.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';
import 'package:noramusic/features/shared/presentation/page_state.dart';

class DiscoverNotifier extends Notifier<PageState<void>> {
  @override
  PageState<void> build() => const PageContent(null);

  void refresh() {
    state = const PageLoading();
    state = const PageContent(null);
  }
}

final discoverProvider = NotifierProvider<DiscoverNotifier, PageState<void>>(
  DiscoverNotifier.new,
);

class DiscoverPage extends ConsumerWidget {
  const DiscoverPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(discoverProvider);
    return Scaffold(
      key: const ValueKey('route-discover'),
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: NoraThemeExtension.of(context).backgroundGradient,
          ),
        ),
        child: SafeArea(
          child: switch (state) {
            PageLoading() => const LoadingState(),
            PageError(message: final message, canRetry: final canRetry) =>
              ErrorState(
                title: '加载失败',
                description: message,
                actionLabel: canRetry ? '重试' : null,
                onAction: canRetry
                    ? () => ref.read(discoverProvider.notifier).refresh()
                    : null,
              ),
            PageEmpty(message: final message) => EmptyState(
                title: '暂无内容',
                description: message,
              ),
            PageUnavailable(reason: final reason) => EmptyState(
                title: '暂不可用',
                description: reason,
              ),
            _ => const _DiscoverContent(),
          },
        ),
      ),
    );
  }
}

class _DiscoverContent extends ConsumerWidget {
  const _DiscoverContent();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ext = NoraThemeExtension.of(context);
    final selectedCategory = ref.watch(discoverCategoryProvider);
    final expanded = ref.watch(discoverExpandedProvider);
    final source = ref.watch(discoverSourceProvider);

    var playlists = List<MockPlaylist>.of(MockDiscoverData.playlists);
    if (source != 'all') {
      playlists = playlists.where((p) => p.source == source).toList();
    }
    final pattern = MockDiscoverData.categories
        .firstWhere(
          (c) => c.$1 == selectedCategory,
          orElse: () => ('', ''),
        )
        .$2;
    if (pattern.isNotEmpty) {
      final matched = playlists
          .where((p) => RegExp(pattern, caseSensitive: false).hasMatch(p.title))
          .toList();
      if (matched.isNotEmpty) playlists = matched;
    }
    if (!expanded) playlists = playlists.take(4).toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 148),
      children: [
        PageHead(
          '发现',
          sub: '晚上好,来听点新鲜的',
          trailing: const _ThemeModeButton(),
        ),
        GestureDetector(
          onTap: () => context.push('/search'),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: ext.surface,
              borderRadius: NoraRadii.full,
              border: Border.all(color: ext.border),
              boxShadow: NoraColors.cardShadow,
            ),
            child: Row(
              children: [
                SourceChip(
                  value: source,
                  onTap: () => _showSourcePicker(context, ref),
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    '搜索歌曲、歌手、歌单…',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 14, color: ext.textSecondary),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        SizedBox(
          height: 46,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            padding: const EdgeInsets.fromLTRB(2, 2, 2, 6),
            itemCount: MockDiscoverData.categories.length,
            itemBuilder: (context, index) {
              final category = MockDiscoverData.categories[index].$1;
              final isSelected = selectedCategory == category;
              return Padding(
                padding: const EdgeInsets.only(right: 8),
                child: GestureDetector(
                  onTap: () {
                    ref.read(discoverCategoryProvider.notifier).set(category);
                    ref.read(discoverExpandedProvider.notifier).toggle();
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      gradient: isSelected
                          ? LinearGradient(
                              colors: [ext.accent, ext.accentSecondary],
                            )
                          : null,
                      color: isSelected ? null : ext.surface,
                      borderRadius: NoraRadii.full,
                      border: Border.all(
                        color: isSelected ? Colors.transparent : ext.border,
                      ),
                      boxShadow: isSelected
                          ? [
                              BoxShadow(
                                color: ext.accent.withValues(alpha: 0.35),
                                blurRadius: 14,
                                offset: const Offset(0, 4),
                              ),
                            ]
                          : null,
                    ),
                    child: AnimatedDefaultTextStyle(
                      duration: const Duration(milliseconds: 220),
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: isSelected ? Colors.white : ext.textSecondary,
                      ),
                      child: Text(category),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 24),
        SectionTitle(
          '推荐歌单',
          trailing: GestureDetector(
            onTap: () =>
                ref.read(discoverExpandedProvider.notifier).toggle(),
            child: Text(
              expanded ? '收起 ›' : '更多 ›',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: ext.textSecondary,
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        if (playlists.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 28),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: ext.border),
            ),
            child: Text(
              '「${SourceChip.nameOf(source)}」暂无可展示的歌单',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12.5, color: ext.textSecondary),
            ),
          )
        else
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            childAspectRatio: 0.78,
            children: [
              for (final pl in playlists)
                PlaylistCard(
                  title: pl.title,
                  playCount: pl.playCount,
                  source: pl.source,
                  gradient: pl.coverGradient,
                  onTap: () => context.push('/playlist/${pl.id}'),
                ),
            ],
          ),
        const SizedBox(height: 24),
        SectionTitle(
          '排行榜',
          trailing: GestureDetector(
            onTap: () {},
            child: Text(
              '全部榜单 ›',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: ext.textSecondary,
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        for (final chart in MockDiscoverData.charts)
          ChartCard(
            chart: chart,
            onChartTap: () => context.push('/playlist/${chart.id}'),
            onTrackTap: (track) => _playTrack(context, ref, track),
          ),
      ],
    );
  }

  void _playTrack(BuildContext context, WidgetRef ref, MockTrack track) {
    ref.read(playerProvider.notifier).playTrack(track);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('正在播放: ${track.title}')),
    );
  }

  void _showSourcePicker(BuildContext context, WidgetRef ref) {
    final current = ref.read(discoverSourceProvider);
    showModalBottomSheet<void>(
      context: context,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '选择音源',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  color: NoraThemeExtension.of(context).textPrimary,
                ),
              ),
              const SizedBox(height: 12),
              for (final s in MockDiscoverData.sourceCodes)
                ListTile(
                  leading: SourceChip(value: s.$1, onTap: () {}),
                  title: Text(s.$2),
                  trailing: current == s.$1
                      ? Icon(
                          Icons.check,
                          color: NoraThemeExtension.of(context).accent,
                        )
                      : null,
                  onTap: () {
                    ref.read(discoverSourceProvider.notifier).set(s.$1);
                    Navigator.of(context).pop();
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ThemeModeButton extends ConsumerWidget {
  const _ThemeModeButton();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ext = NoraThemeExtension.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Tooltip(
      message: isDark ? '切换到浅色模式' : '切换到深色模式',
      child: GestureDetector(
        onTap: () => ref
            .read(themeModeProvider.notifier)
            .toggle(Theme.of(context).brightness),
        child: Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: ext.surface,
            borderRadius: NoraRadii.medium,
            border: Border.all(color: ext.border),
          ),
          child: Icon(
            isDark ? Icons.wb_sunny_outlined : Icons.dark_mode_outlined,
            color: ext.textPrimary,
            size: 20,
          ),
        ),
      ),
    );
  }
}
