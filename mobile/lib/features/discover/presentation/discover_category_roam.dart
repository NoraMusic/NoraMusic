import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:noramusic/designsystem/glass/nora_floating_chrome.dart';
import 'package:noramusic/designsystem/skeleton/nora_skeleton.dart';
import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/models/playlist_category.dart';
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

/// 「分类漫游」双列轻量横卡网格（支持分批淡入渲染）。
class DiscoverCategoryRoamSliver extends StatelessWidget {
  const DiscoverCategoryRoamSliver({
    super.key,
    required this.categories,
    required this.visibleCount,
    required this.loading,
    required this.error,
    required this.padding,
    required this.onRetry,
    required this.onCategoryTap,
  });

  final List<PlaylistCategory> categories;
  final int visibleCount;
  final bool loading;
  final AppError? error;
  final EdgeInsets padding;
  final VoidCallback onRetry;
  final ValueChanged<PlaylistCategory> onCategoryTap;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraThemeTokens.of(context);
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final tileHeight = math.max(
      66.0,
      (66.0 * textScale.clamp(1.0, 1.35)).ceilToDouble(),
    );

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
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2,
                      mainAxisSpacing: 10,
                      crossAxisSpacing: 10,
                      mainAxisExtent: tileHeight,
                    ),
                    itemCount: 6,
                    itemBuilder: (_, _) => NoraSkeletonBox(
                      height: tileHeight,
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
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          mainAxisExtent: tileHeight,
        ),
        itemCount: count,
        itemBuilder: (context, index) {
          final category = categories[index];
          return _CategoryRoamTile(
            key: ValueKey('roam-cat-${category.id}'),
            category: category,
            index: index,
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

class _CategoryRoamTile extends StatelessWidget {
  const _CategoryRoamTile({
    super.key,
    required this.category,
    required this.index,
    required this.onTap,
  });

  final PlaylistCategory category;
  final int index;
  final VoidCallback onTap;

  // 柔和低饱和色板（浅色/深色各自调和），用于无独立封面时的分类徽章色块。
  static const _lightSwatches = [
    (Color(0xFFF3E4E6), Color(0xFFBC5A68)),
    (Color(0xFFF4EAE0), Color(0xFFB8733E)),
    (Color(0xFFE4ECF7), Color(0xFF4B77B5)),
    (Color(0xFFECE6F7), Color(0xFF7B5FB8)),
    (Color(0xFFE2F1EC), Color(0xFF3E8C75)),
    (Color(0xFFF5E6EE), Color(0xFFB55A88)),
  ];

  static const _darkSwatches = [
    (Color(0xFF3A2429), Color(0xFFE58290)),
    (Color(0xFF3A2C21), Color(0xFFE09E68)),
    (Color(0xFF212D3F), Color(0xFF82B0E8)),
    (Color(0xFF2E2640), Color(0xFFB096E6)),
    (Color(0xFF1F3530), Color(0xFF70C2A9)),
    (Color(0xFF3A2533), Color(0xFFE088B4)),
  ];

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

  static String _subtitleFor(PlaylistCategory category) {
    final name = category.name;
    if (name.contains('国风') || name.contains('古风')) return '古韵戏腔与丝竹';
    if (name.contains('DJ') || name.contains('dj') || name.contains('舞曲')) {
      return '节拍律动与热舞';
    }
    if (name.contains('经典') || name.contains('老歌')) return '跨越年代的旋律';
    if (name.contains('动漫') || name.contains('二次元')) return '二次元燃曲精选';
    if (name.contains('短视频') || name.contains('抖音')) return '近期刷屏热歌';
    if (name.contains('情歌') || name.contains('伤感')) return '温柔心动旋律';
    if (name.contains('网红') || name.contains('网络')) return '人气翻唱与热曲';
    if (name.contains('轻音乐') || name.contains('纯音乐')) return '纯粹器乐与放松';
    if (name.contains('影视')) return '原声与剧集金曲';
    if (name.contains('怀旧')) return '时光里的老味道';
    if (name.contains('流行')) return '当下热播精选';
    if (name.contains('摇滚')) return '电吉他与现场感';
    if (name.contains('民谣')) return '吉他与故事吟唱';
    if (name.contains('电子') || name.contains('电音')) return '合成器与律动';
    if (name.contains('欧美')) return '全球流行风向';
    if (name.contains('粤语')) return '港乐黄金记忆';
    if (name.contains('日语') || name.contains('日系')) return '日系清新与燃曲';
    if (name.contains('韩语') || name.contains('韩流')) return '韩流人气热单';
    if (name.contains('说唱') || name.contains('嘻哈')) return '节奏与押韵现场';
    if (name.contains('治愈') || name.contains('放松')) return '温柔放空时刻';
    if (name.contains('运动') || name.contains('健身')) return '高燃节奏补给';
    if (name.contains('夜') || name.contains('助眠')) return '独处微醺歌单';
    if (name.contains('古典')) return '传世名曲典藏';
    if (name.contains('儿童')) return '童趣陪伴时光';
    if (category.group.isNotEmpty) return '${category.group}精选';
    return '精选歌单';
  }

  @override
  Widget build(BuildContext context) {
    final tokens = NoraThemeTokens.of(context);
    final home = NoraHomeTokens.of(context);
    final isDark = tokens.brightness == Brightness.dark;
    final disableMotion = MediaQuery.disableAnimationsOf(context);
    final swatches = isDark ? _darkSwatches : _lightSwatches;
    final (tileTint, iconColor) = swatches[index % swatches.length];
    final radius = BorderRadius.circular(tokens.space.lg);
    final subtitle = _subtitleFor(category);
    final iconData = _iconFor(category);

    final tile = Semantics(
      button: true,
      label: '${category.name}，$subtitle',
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: isDark ? Colors.white.withValues(alpha: 0.07) : Colors.white,
          borderRadius: radius,
          border: Border.fromBorderSide(home.cardBorder),
          boxShadow: isDark
              ? null
              : [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.045),
                    blurRadius: 10,
                    offset: const Offset(0, 3),
                  ),
                ],
        ),
        child: ClipRRect(
          borderRadius: radius,
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              borderRadius: radius,
              onTap: onTap,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  // 仅深色模式保留极轻氛围光晕，浅色模式保持纯净白底
                  if (isDark)
                    PositionedDirectional(
                      start: -16,
                      top: -16,
                      width: 82,
                      height: 82,
                      child: IgnorePointer(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: RadialGradient(
                              colors: [
                                iconColor.withValues(alpha: 0.16),
                                Colors.transparent,
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  // 右下角柔和低饱和色块 + 语义分类图标（微倾圆角，避免重复人像封面）
                  PositionedDirectional(
                    end: -4,
                    bottom: -6,
                    child: IgnorePointer(
                      child: ExcludeSemantics(
                        child: Transform.rotate(
                          angle: 0.175,
                          child: Container(
                            width: 48,
                            height: 48,
                            decoration: BoxDecoration(
                              color: tileTint,
                              borderRadius: BorderRadius.circular(11),
                              border: Border.all(
                                color: isDark
                                    ? Colors.white.withValues(alpha: 0.10)
                                    : iconColor.withValues(alpha: 0.14),
                                width: 1,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(
                                    alpha: isDark ? 0.28 : 0.08,
                                  ),
                                  blurRadius: 8,
                                  offset: const Offset(0, 3),
                                ),
                              ],
                            ),
                            child: Center(
                              child: Icon(
                                iconData,
                                size: 22,
                                color: iconColor,
                                applyTextScaling: false,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  // 左侧标题与副标题
                  Padding(
                    padding: const EdgeInsetsDirectional.fromSTEB(
                      12,
                      10,
                      54,
                      10,
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          category.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: tokens.typo.bodyStrong.copyWith(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            height: 1.25,
                            color: tokens.colors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: tokens.typo.caption.copyWith(
                            fontSize: 11,
                            height: 1.25,
                            color: tokens.colors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    if (disableMotion) return tile;

    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.0, end: 1.0),
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOutCubic,
      child: tile,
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
