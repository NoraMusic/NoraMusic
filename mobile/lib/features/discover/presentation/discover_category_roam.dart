import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/designsystem/fallback_image.dart';
import 'package:noramusic/designsystem/glass/nora_floating_chrome.dart';
import 'package:noramusic/designsystem/skeleton/nora_skeleton.dart';
import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/models/playlist_category.dart';
import 'package:noramusic/domain/models/song_key.dart';
import 'package:noramusic/features/catalog/application/catalog_feed.dart';
import 'package:noramusic/features/catalog/presentation/catalog_artwork.dart';
import 'package:noramusic/features/discover/presentation/discover_feed_sections.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// 将歌单分类接口结果去重并按高频专区/主题优先排序，供「分类漫游」分批渐进展示。
List<PlaylistCategory> orderedRoamCategories(List<PlaylistCategory> raw) {
  final unique = <String, PlaylistCategory>{};
  for (final category in raw) {
    if (category.id.trim().isEmpty || category.name.trim().isEmpty) continue;
    final previous = unique[category.id];
    unique[category.id] = PlaylistCategory(
      id: category.id,
      name: category.name.trim(),
      group: category.group.isEmpty ? (previous?.group ?? '') : category.group,
      hot: category.hot || (previous?.hot ?? false),
    );
  }

  int priorityOf(PlaylistCategory c) {
    if (c.group.contains('专区') && c.hot) return 0;
    if (c.hot) return 1;
    if (c.group.contains('专区')) return 2;
    if (c.group.contains('主题')) return 3;
    return 4;
  }

  final indexed = unique.values.toList().asMap().entries.toList();
  indexed.sort((a, b) {
    final p = priorityOf(a.value).compareTo(priorityOf(b.value));
    return p != 0 ? p : a.key.compareTo(b.key);
  });
  return [for (final entry in indexed) entry.value];
}

/// 「分类漫游」区域头部：仅保留左侧标题。
class DiscoverCategoryRoamHeader extends StatelessWidget {
  const DiscoverCategoryRoamHeader({super.key});

  @override
  Widget build(BuildContext context) {
    final tokens = NoraThemeTokens.of(context);
    final home = NoraHomeTokens.of(context);
    return Semantics(
      header: true,
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: tokens.space.xxs),
        child: Text('分类漫游', style: home.sectionTitleStyle),
      ),
    );
  }
}

/// 「分类漫游」Apple Music 风格双色调（Duotone）双列海报网格（支持下滑渐进加载）。
class DiscoverCategoryRoamSliver extends StatelessWidget {
  const DiscoverCategoryRoamSliver({
    super.key,
    required this.categories,
    required this.visibleCount,
    required this.loading,
    required this.error,
    required this.source,
    required this.padding,
    required this.onRetry,
    required this.onCategoryTap,
  });

  final List<PlaylistCategory> categories;
  final int visibleCount;
  final bool loading;
  final AppError? error;
  final String source;
  final EdgeInsets padding;
  final VoidCallback onRetry;
  final ValueChanged<PlaylistCategory> onCategoryTap;

  static const _aspectRatio = 1.6; // 16:10
  static const _spacing = 12.0;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraThemeTokens.of(context);

    if (categories.isEmpty) {
      return SliverPadding(
        padding: padding,
        sliver: SliverToBoxAdapter(
          child: loading
              ? NoraSkeletonGroup(
                  label: '加载分类漫游',
                  child: GridView.builder(
                    shrinkWrap: true,
                    primary: false,
                    physics: const NeverScrollableScrollPhysics(),
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 2,
                          mainAxisSpacing: _spacing,
                          crossAxisSpacing: _spacing,
                          childAspectRatio: _aspectRatio,
                        ),
                    itemCount: 6,
                    itemBuilder: (_, _) => NoraSkeletonBox(
                      borderRadius: BorderRadius.circular(tokens.space.lg),
                    ),
                  ),
                )
              : DiscoverFeedMessage(
                  message: error?.message ?? '暂无歌单分类',
                  onRetry: error?.retryable == true ? onRetry : null,
                ),
        ),
      );
    }

    final count = math.min(visibleCount, categories.length);

    return SliverPadding(
      padding: padding,
      sliver: SliverGrid.builder(
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          mainAxisSpacing: _spacing,
          crossAxisSpacing: _spacing,
          childAspectRatio: _aspectRatio,
        ),
        itemCount: count,
        itemBuilder: (context, index) {
          final category = categories[index];
          return _DuotoneCategoryCard(
            key: ValueKey('roam-cat-${category.id}'),
            category: category,
            index: index,
            source: source,
            onTap: () {
              HapticFeedback.lightImpact();
              onCategoryTap(category);
            },
          );
        },
      ),
    );
  }
}

/// 分类漫游底部渐进加载哨兵：随用户下滑自动加载下一批，全部展示后显示收尾提示。
class DiscoverCategoryRoamFooter extends StatelessWidget {
  const DiscoverCategoryRoamFooter({
    super.key,
    required this.shownCount,
    required this.totalCount,
    required this.loadingMore,
  });

  final int shownCount;
  final int totalCount;
  final bool loadingMore;

  @override
  Widget build(BuildContext context) {
    if (totalCount == 0) return const SizedBox.shrink();
    final tokens = NoraThemeTokens.of(context);
    final disableMotion = MediaQuery.disableAnimationsOf(context);
    final allLoaded = shownCount >= totalCount;

    return Padding(
      padding: EdgeInsets.only(top: tokens.space.md, bottom: tokens.space.sm),
      child: Center(
        child: allLoaded
            ? Text(
                '已加载全部 $totalCount 个分类',
                style: tokens.typo.caption.copyWith(
                  fontSize: 12,
                  color: tokens.colors.textTertiary,
                ),
              )
            : Padding(
                padding: EdgeInsets.symmetric(vertical: tokens.space.xs),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: tokens.space.sm,
                  children: [
                    if (!disableMotion && loadingMore)
                      SizedBox.square(
                        dimension: 14,
                        child: CircularProgressIndicator(
                          strokeWidth: 1.8,
                          color: tokens.colors.accent,
                        ),
                      ),
                    if (loadingMore)
                      Text(
                        '正在加载更多...',
                        style: tokens.typo.caption.copyWith(
                          fontSize: 12,
                          color: tokens.colors.textTertiary,
                        ),
                      ),
                  ],
                ),
              ),
      ),
    );
  }
}

class _DuotoneCategoryCard extends ConsumerWidget {
  const _DuotoneCategoryCard({
    super.key,
    required this.category,
    required this.index,
    required this.source,
    required this.onTap,
  });

  final PlaylistCategory category;
  final int index;
  final String source;
  final VoidCallback onTap;

  // 低饱和高级莫兰迪 8 色板（与上方「私人漫游」「排行榜」的烟熏质感同源）。
  static const _palette = [
    Color(0xFF7D4450), // 烟熏酒红
    Color(0xFF8A5846), // 暖陶土
    Color(0xFF4D647D), // 雾霾蓝
    Color(0xFF4A6B60), // 鼠尾草绿
    Color(0xFF655675), // 暮光灰紫
    Color(0xFF736152), // 暖咖棕
    Color(0xFF556270), // 冷灰蓝
    Color(0xFF855362), // 灰粉玫瑰
  ];

  // 去饱和度 + 适度提对比度（1.12x）+ 轻微提亮暗部（+8），保留清晰细节又避免暗部死黑。
  static const _contrast = 1.12;
  static const _lift = 8.0;
  static const _r = 0.2126 * _contrast;
  static const _g = 0.7152 * _contrast;
  static const _b = 0.0722 * _contrast;
  static const _crispGrayscaleFilter = ColorFilter.matrix([
    _r, _g, _b, 0, _lift,
    _r, _g, _b, 0, _lift,
    _r, _g, _b, 0, _lift,
    0, 0, 0, 1, 0,
  ]);

  static IconData _iconFor(PlaylistCategory category) {
    final name = category.name;
    if (name.contains('国风') || name.contains('古风')) {
      return Icons.temple_buddhist_rounded;
    }
    if (name.contains('DJ') || name.contains('dj') || name.contains('舞曲')) {
      return Icons.graphic_eq_rounded;
    }
    if (name.contains('经典') || name.contains('老歌') || name.contains('怀旧')) {
      return Icons.album_rounded;
    }
    if (name.contains('动漫') || name.contains('二次元') || name.contains('游戏')) {
      return Icons.auto_awesome_rounded;
    }
    if (name.contains('短视频') || name.contains('抖音') || name.contains('网红')) {
      return Icons.bolt_rounded;
    }
    if (name.contains('情歌') || name.contains('伤感') || name.contains('恋爱')) {
      return Icons.favorite_rounded;
    }
    if (name.contains('轻音乐') || name.contains('纯音乐') || name.contains('古典')) {
      return Icons.piano_rounded;
    }
    if (name.contains('影视') || name.contains('综艺')) {
      return Icons.movie_rounded;
    }
    if (name.contains('摇滚') || name.contains('电音') || name.contains('电子')) {
      return Icons.headphones_rounded;
    }
    if (name.contains('夜') || name.contains('助眠') || name.contains('治愈')) {
      return Icons.nightlight_round;
    }
    if (name.contains('运动') || name.contains('健身') || name.contains('驾驶')) {
      return Icons.directions_run_rounded;
    }
    if (name.contains('儿童')) {
      return Icons.child_care_rounded;
    }
    if (name.contains('K歌') || name.contains('说唱') || name.contains('民谣')) {
      return Icons.mic_rounded;
    }
    return Icons.music_note_rounded;
  }

  static Color _resolveThemeColor(Color raw, {required bool isDark}) {
    if (!isDark) return raw;
    final hsl = HSLColor.fromColor(raw);
    return hsl.withLightness((hsl.lightness * 0.92).clamp(0.0, 1.0)).toColor();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = NoraThemeTokens.of(context);
    final isDark = tokens.brightness == Brightness.dark;
    final disableMotion = MediaQuery.disableAnimationsOf(context);
    final baseColor = _resolveThemeColor(
      _palette[index % _palette.length],
      isDark: isDark,
    );
    final lighterShade = Color.lerp(baseColor, Colors.white, 0.06)!;
    final darkerShade = Color.lerp(baseColor, Colors.black, 0.16)!;
    final radius = BorderRadius.circular(16);

    final coverUrl = ref
        .watch(categoryCoverProvider((source: source, categoryId: category.id)))
        .value;
    final coverImage = coverUrl == null
        ? null
        : catalogCover(
            ref,
            coverUrl,
            SourceCode(source),
            preferHighResolution: true,
          );
    final duotoneTint = Color.lerp(baseColor, Colors.white, 0.30)!;

    final card = Semantics(
      button: true,
      label: category.name,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: radius,
          boxShadow: isDark
              ? null
              : [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.07),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
        ),
        child: ClipRRect(
          borderRadius: radius,
          child: Stack(
            fit: StackFit.expand,
            children: [
              // 1. 低饱和莫兰迪主题色微渐变底层
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [lighterShade, darkerShade],
                  ),
                ),
              ),
              // 2. 清晰双色调融合层：高清封面去色提对比度 + 提亮莫兰迪色调制（modulate），兼顾主体清晰度与低饱和统一感
              if (coverImage != null)
                ExcludeSemantics(
                  child: Opacity(
                    opacity: 0.72,
                    child: ColorFiltered(
                      colorFilter: ColorFilter.mode(
                        duotoneTint,
                        BlendMode.modulate,
                      ),
                      child: ColorFiltered(
                        colorFilter: _crispGrayscaleFilter,
                        child: FallbackImage(
                          image: coverImage,
                          fit: BoxFit.cover,
                          alignment: const Alignment(0, -0.3),
                          placeholder: _FallbackGlyph(
                            icon: _iconFor(category),
                          ),
                        ),
                      ),
                    ),
                  ),
                )
              else
                ExcludeSemantics(
                  child: _FallbackGlyph(icon: _iconFor(category)),
                ),
              // 3. 轻度底部保护渐变，确保左下角纯白标题始终清晰
              const IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.transparent,
                        Color(0x10000000),
                        Color(0x4A000000),
                      ],
                      stops: [0.40, 0.74, 1.0],
                    ),
                  ),
                ),
              ),
              // 4. 点击交互 + 左下角纯白加粗标题
              Material(
                type: MaterialType.transparency,
                child: InkWell(
                  onTap: onTap,
                  splashColor: Colors.white.withValues(alpha: 0.16),
                  highlightColor: Colors.white.withValues(alpha: 0.08),
                  child: Align(
                    alignment: AlignmentDirectional.bottomStart,
                    child: Padding(
                      padding: const EdgeInsetsDirectional.fromSTEB(
                        12,
                        10,
                        12,
                        10,
                      ),
                      child: Text(
                        category.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          height: 1.2,
                          letterSpacing: -0.2,
                          color: Colors.white,
                          shadows: [
                            Shadow(
                              color: Color(0x38000000),
                              blurRadius: 6,
                              offset: Offset(0, 1),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              // 5. 深色模式 0.5px 内高光描边，确保深色背景下边缘利落
              IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: radius,
                    border: Border.all(
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.14)
                          : Colors.black.withValues(alpha: 0.05),
                      width: 0.5,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    if (disableMotion) return card;

    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.0, end: 1.0),
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
      child: card,
      builder: (context, value, child) => Opacity(
        opacity: value,
        child: Transform.translate(
          offset: Offset(0, 10 * (1 - value)),
          child: child,
        ),
      ),
    );
  }
}

/// 暂无独立封面时的斜置大号半透明图标装饰。
class _FallbackGlyph extends StatelessWidget {
  const _FallbackGlyph({required this.icon});

  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        PositionedDirectional(
          end: -8,
          bottom: -10,
          child: Transform.rotate(
            angle: -0.22,
            child: Icon(
              icon,
              size: 64,
              color: Colors.white.withValues(alpha: 0.22),
              applyTextScaling: false,
            ),
          ),
        ),
      ],
    );
  }
}
