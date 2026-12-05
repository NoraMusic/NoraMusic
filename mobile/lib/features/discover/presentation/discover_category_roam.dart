import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/designsystem/cover_image.dart';
import 'package:noramusic/designsystem/glass/nora_floating_chrome.dart';
import 'package:noramusic/designsystem/skeleton/nora_skeleton.dart';
import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/models/catalog.dart';
import 'package:noramusic/domain/models/playlist_category.dart';
import 'package:noramusic/domain/models/song_key.dart';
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

/// 「分类漫游」区域头部：仅保留左侧标题与右侧轻量进度提示。
class DiscoverCategoryRoamHeader extends StatelessWidget {
  const DiscoverCategoryRoamHeader({
    super.key,
    required this.shownCount,
    required this.totalCount,
    required this.loading,
  });

  final int shownCount;
  final int totalCount;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraThemeTokens.of(context);
    final home = NoraHomeTokens.of(context);
    final progressText = totalCount == 0
        ? (loading ? '加载中' : '')
        : (shownCount >= totalCount
              ? '全部 $totalCount 个分类'
              : '已展示 $shownCount / $totalCount');

    return Semantics(
      header: true,
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: tokens.space.xxs),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Text('分类漫游', style: home.sectionTitleStyle),
            const Spacer(),
            if (progressText.isNotEmpty)
              Text(
                progressText,
                style: tokens.typo.caption.copyWith(
                  fontSize: 12,
                  color: tokens.colors.textTertiary,
                ),
              ),
          ],
        ),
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
    required this.coverPool,
    required this.source,
    required this.padding,
    required this.onRetry,
    required this.onCategoryTap,
  });

  final List<PlaylistCategory> categories;
  final int visibleCount;
  final bool loading;
  final AppError? error;
  final List<Playlist> coverPool;
  final String source;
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
    final coversWithUrl = [
      for (final p in coverPool)
        if (p.coverUrl != null) p,
    ];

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
          final samplePlaylist = coversWithUrl.isEmpty
              ? null
              : coversWithUrl[index % coversWithUrl.length];
          return _CategoryRoamTile(
            key: ValueKey('roam-cat-${category.id}'),
            category: category,
            index: index,
            samplePlaylist: samplePlaylist,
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

/// 分类漫游底部渐进加载哨兵：未加载完显示轻量加载动画，加载完毕收尾提示。
class DiscoverCategoryRoamFooter extends StatelessWidget {
  const DiscoverCategoryRoamFooter({
    super.key,
    required this.shownCount,
    required this.totalCount,
    required this.loadingMore,
    required this.onLoadMoreTap,
  });

  final int shownCount;
  final int totalCount;
  final bool loadingMore;
  final VoidCallback onLoadMoreTap;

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
            : GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: loadingMore ? null : onLoadMoreTap,
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: tokens.space.md,
                    vertical: tokens.space.xs,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: tokens.space.sm,
                    children: [
                      if (!disableMotion)
                        SizedBox.square(
                          dimension: 14,
                          child: CircularProgressIndicator(
                            strokeWidth: 1.8,
                            color: tokens.colors.accent,
                          ),
                        ),
                      Text(
                        loadingMore ? '正在加载更多分类...' : '继续下滑加载更多分类',
                        style: tokens.typo.caption.copyWith(
                          fontSize: 12,
                          color: tokens.colors.textTertiary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
      ),
    );
  }
}

class _CategoryRoamTile extends ConsumerWidget {
  const _CategoryRoamTile({
    super.key,
    required this.category,
    required this.index,
    required this.samplePlaylist,
    required this.source,
    required this.onTap,
  });

  final PlaylistCategory category;
  final int index;
  final Playlist? samplePlaylist;
  final String source;
  final VoidCallback onTap;

  static const _glowColors = [
    Color(0xFFE54354),
    Color(0xFFE07A2F),
    Color(0xFF3B82F6),
    Color(0xFF8B5CF6),
    Color(0xFF10B981),
    Color(0xFFEC4899),
  ];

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
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = NoraThemeTokens.of(context);
    final home = NoraHomeTokens.of(context);
    final isDark = tokens.brightness == Brightness.dark;
    final disableMotion = MediaQuery.disableAnimationsOf(context);
    final glowColor = _glowColors[index % _glowColors.length];
    final radius = BorderRadius.circular(tokens.space.lg);
    final subtitle = _subtitleFor(category);
    final sampleCoverUrl = samplePlaylist?.coverUrl;
    final sampleSource = samplePlaylist?.sourceCode ?? SourceCode(source);

    final tile = Semantics(
      button: true,
      label: '${category.name}，$subtitle',
      child: ClipRRect(
        borderRadius: radius,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: isDark
                ? Colors.white.withValues(alpha: 0.07)
                : Colors.white.withValues(alpha: 0.86),
            borderRadius: radius,
            border: Border.fromBorderSide(home.cardBorder),
          ),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              borderRadius: radius,
              onTap: onTap,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  // 左上角柔和氛围光晕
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
                              glowColor.withValues(alpha: isDark ? 0.20 : 0.16),
                              Colors.transparent,
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  // 右下角微倾圆角封面缩略图
                  PositionedDirectional(
                    end: -4,
                    bottom: -6,
                    child: IgnorePointer(
                      child: ExcludeSemantics(
                        child: Transform.rotate(
                          angle: 0.175,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(11),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(
                                    alpha: isDark ? 0.34 : 0.20,
                                  ),
                                  blurRadius: 10,
                                  offset: const Offset(0, 4),
                                ),
                              ],
                            ),
                            child: DecoratedBox(
                              position: DecorationPosition.foreground,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(11),
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.25),
                                  width: 1,
                                ),
                              ),
                              child: sampleCoverUrl != null
                                  ? CoverImage(
                                      semanticLabel: '',
                                      size: 48,
                                      borderRadius: BorderRadius.circular(11),
                                      image: catalogCover(
                                        ref,
                                        sampleCoverUrl,
                                        sampleSource,
                                        preferHighResolution: false,
                                      ),
                                    )
                                  : Container(
                                      width: 48,
                                      height: 48,
                                      decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(11),
                                        gradient: LinearGradient(
                                          begin: Alignment.topLeft,
                                          end: Alignment.bottomRight,
                                          colors: [
                                            glowColor.withValues(alpha: 0.85),
                                            glowColor.withValues(alpha: 0.45),
                                          ],
                                        ),
                                      ),
                                      child: const Icon(
                                        Icons.music_note_rounded,
                                        size: 20,
                                        color: Colors.white,
                                      ),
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
