import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/app/theme_mode_controller.dart';
import 'package:noramusic/designsystem/nora_components.dart';
import 'package:noramusic/designsystem/nora_theme.dart';
import 'package:noramusic/designsystem/view_states.dart';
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

class _DiscoverContent extends StatefulWidget {
  const _DiscoverContent();

  @override
  State<_DiscoverContent> createState() => _DiscoverContentState();
}

class _DiscoverContentState extends State<_DiscoverContent> {
  String _selectedCategory = '热门';
  bool _expanded = false;

  static const _categories = [
    '热门',
    '流行',
    '摇滚',
    '电子',
    '民谣',
    '说唱',
    '古风',
    '轻音乐',
  ];

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 148),
      children: [
        PageHead(
          '发现',
          sub: '晚上好,来听点新鲜的',
          trailing: const _ThemeModeButton(),
        ),
        // 搜索框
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
                Container(
                  padding: const EdgeInsets.fromLTRB(5, 4, 9, 4),
                  decoration: BoxDecoration(
                    color: ext.surfaceVariant,
                    borderRadius: NoraRadii.full,
                    border: Border.all(color: ext.border),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 15,
                        height: 15,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: LinearGradient(
                            colors: [ext.accent, ext.accentSecondary],
                          ),
                        ),
                        alignment: Alignment.center,
                        child: const Text(
                          '聚',
                          style: TextStyle(
                            fontSize: 8,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        '聚合',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: ext.textPrimary,
                        ),
                      ),
                      const SizedBox(width: 2),
                      Icon(
                        Icons.keyboard_arrow_down,
                        size: 9,
                        color: ext.textSecondary,
                      ),
                    ],
                  ),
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
        // 分类胶囊
        SizedBox(
          height: 46,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            padding: const EdgeInsets.fromLTRB(2, 2, 2, 6),
            itemCount: _categories.length,
            itemBuilder: (context, index) {
              final category = _categories[index];
              final isSelected = _selectedCategory == category;
              return Padding(
                padding: const EdgeInsets.only(right: 8),
                child: GestureDetector(
                  onTap: () {
                    setState(() {
                      _selectedCategory = category;
                      _expanded = false;
                    });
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
            onTap: () => setState(() => _expanded = !_expanded),
            child: Text(
              _expanded ? '收起 ›' : '更多 ›',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: ext.textSecondary,
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        // 歌单网格
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          childAspectRatio: 0.78,
          children: [
            for (var i = 0; i < (_expanded ? 8 : 4); i++)
              _PlaylistCard(index: i),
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
        _ChartCard(
          title: '飙升榜',
          subtitle: '刚刚更新',
          gradient: [const Color(0xFFFF6B35), const Color(0xFFF7931E)],
        ),
        _ChartCard(
          title: '热歌榜',
          subtitle: '更新13首',
          gradient: [const Color(0xFF3B82F6), const Color(0xFF22D3EE)],
        ),
        _ChartCard(
          title: '新歌榜',
          subtitle: '每日更新',
          gradient: [const Color(0xFF10B981), const Color(0xFF34D399)],
        ),
      ],
    );
  }
}

class _PlaylistCard extends StatelessWidget {
  const _PlaylistCard({required this.index});

  final int index;

  static const _titles = [
    '效率加倍｜学习工作专属轻音乐',
    '90后回忆｜MP3时代的流行歌曲',
    '国风热歌来袭｜100首',
    '爱的故事翻唱｜独家',
    '电子舞曲混音',
    '民谣小调',
    '说唱新声代',
    '古风雅韵',
  ];

  static const _plays = ['2.1亿', '1.5亿', '8900万', '7600万', '6500万', '5400万', '4300万', '3200万'];

  static const _gradients = [
    [Color(0xFF3B82F6), Color(0xFF22D3EE)],
    [Color(0xFFF59E0B), Color(0xFFF97316)],
    [Color(0xFF8B5CF6), Color(0xFFA78BFA)],
    [Color(0xFFEC4899), Color(0xFFF472B6)],
    [Color(0xFF06B6D4), Color(0xFF22D3EE)],
    [Color(0xFFF97316), Color(0xFFFB923C)],
    [Color(0xFF6366F1), Color(0xFF818CF8)],
    [Color(0xFF10B981), Color(0xFF34D399)],
  ];

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    final gradient = _gradients[index % _gradients.length];
    final title = _titles[index % _titles.length];
    final plays = _plays[index % _plays.length];
    return InkWell(
      onTap: () {},
      borderRadius: NoraRadii.medium,
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: ext.surface,
          borderRadius: NoraRadii.medium,
          border: Border.all(color: ext.border),
          boxShadow: NoraColors.cardShadow,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: gradient,
                      ),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      title.characters.first,
                      style: const TextStyle(
                        fontSize: 40,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  Positioned(
                    right: 8,
                    bottom: 8,
                    child: Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.4),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.play_arrow,
                        size: 13,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(11, 9, 11, 3),
              child: Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: ext.textPrimary,
                  height: 1.4,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(11, 0, 11, 11),
              child: Row(
                children: [
                  Icon(
                    Icons.play_arrow,
                    size: 11,
                    color: ext.textSecondary,
                  ),
                  const SizedBox(width: 5),
                  Text(
                    plays,
                    style: TextStyle(fontSize: 11, color: ext.textSecondary),
                  ),
                  const SizedBox(width: 5),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                    decoration: BoxDecoration(
                      color: ext.surfaceVariant,
                      borderRadius: NoraRadii.small,
                    ),
                    child: Text(
                      'QQ',
                      style: TextStyle(fontSize: 10, color: ext.textSecondary),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ChartCard extends StatelessWidget {
  const _ChartCard({
    required this.title,
    required this.subtitle,
    required this.gradient,
  });

  final String title;
  final String subtitle;
  final List<Color> gradient;

  static const _songs = [
    ('迷雾派对', '赵一博'),
    ('冷冰冰', 'Double SR/一觉Ysleep'),
    ('Kung Fu Jumpstyle', '概念磨'),
  ];

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: ext.surface,
        borderRadius: NoraRadii.medium,
        border: Border.all(color: ext.border),
        boxShadow: NoraColors.cardShadow,
      ),
      child: Column(
        children: [
          InkWell(
            onTap: () {},
            child: Container(
              margin: const EdgeInsets.all(10),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: gradient,
                ),
                borderRadius: NoraRadii.medium,
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        subtitle,
                        style: TextStyle(
                          fontSize: 11,
                          color: Colors.white.withValues(alpha: 0.85),
                        ),
                      ),
                    ],
                  ),
                  Icon(
                    Icons.graphic_eq,
                    color: Colors.white.withValues(alpha: 0.85),
                    size: 22,
                  ),
                ],
              ),
            ),
          ),
          for (var i = 0; i < 3; i++)
            _ChartItem(
              rank: i + 1,
              title: _songs[i].$1,
              artist: _songs[i].$2,
            ),
          const SizedBox(height: 4),
        ],
      ),
    );
  }
}

class _ChartItem extends StatelessWidget {
  const _ChartItem({
    required this.rank,
    required this.title,
    required this.artist,
  });

  final int rank;
  final String title;
  final String artist;

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    final medalColors = [
      NoraColors.medalGold,
      NoraColors.medalSilver,
      NoraColors.medalBronze,
    ][rank - 1];
    return InkWell(
      onTap: () {},
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          children: [
            Container(
              width: 24,
              height: 24,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: medalColors,
                ),
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: medalColors[0].withValues(alpha: 0.4),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              alignment: Alignment.center,
              child: Text(
                '$rank',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [ext.accent, ext.accentSecondary],
                ),
                borderRadius: NoraRadii.small,
              ),
              alignment: Alignment.center,
              child: Text(
                title.characters.first,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: ext.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    artist,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      color: ext.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
              decoration: BoxDecoration(
                color: ext.surfaceVariant,
                borderRadius: NoraRadii.small,
              ),
              child: Text(
                '网易',
                style: TextStyle(fontSize: 10, color: ext.textSecondary),
              ),
            ),
          ],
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
