import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:noramusic/designsystem/skeleton/skeleton_shimmer.dart';
import 'package:noramusic/theme/tokens/catalog_layout_tokens.dart';
import 'package:noramusic/theme/tokens/playlist_detail_tokens.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

enum TrackSkeletonLayout { standard, catalogPlaylist, libraryPlaylist }

/// 封面、双行文字与末尾操作，按标准歌曲行或歌单歌曲行排列。
class TrackListSkeleton extends StatelessWidget {
  const TrackListSkeleton({
    super.key,
    this.rowCount = 5,
    this.coverSize,
    this.ranked = false,
    this.layout = TrackSkeletonLayout.standard,
    this.label = '加载中',
  });

  final int rowCount;
  final double? coverSize;
  final bool ranked;
  final TrackSkeletonLayout layout;
  final String label;

  @override
  Widget build(BuildContext context) {
    final t = NoraThemeTokens.of(context);
    final standard = layout == TrackSkeletonLayout.standard;
    final library = layout == TrackSkeletonLayout.libraryPlaylist;
    final cover =
        coverSize ??
        (standard
            ? math.max(
                t.heights.iconLg,
                t.heights.rowComfortable - t.space.sm * 2,
              )
            : NoraPlaylistDetailTokens.trackCoverSize);
    final coverRadius = library ? t.shape.rXs : t.shape.rSm;
    final rankGap = switch (layout) {
      TrackSkeletonLayout.standard => t.space.sm,
      TrackSkeletonLayout.catalogPlaylist => NoraPlaylistDetailTokens.gap,
      TrackSkeletonLayout.libraryPlaylist =>
        NoraPlaylistDetailTokens.libraryRankGap,
    };
    final actionWidth = switch (layout) {
      TrackSkeletonLayout.standard => t.heights.appBarCompact,
      TrackSkeletonLayout.catalogPlaylist =>
        NoraPlaylistDetailTokens.actionHeight,
      TrackSkeletonLayout.libraryPlaylist =>
        NoraPlaylistDetailTokens.libraryActionSize,
    };
    final verticalPadding = switch (layout) {
      TrackSkeletonLayout.standard => t.space.sm,
      TrackSkeletonLayout.catalogPlaylist =>
        NoraPlaylistDetailTokens.trackVerticalPadding,
      TrackSkeletonLayout.libraryPlaylist =>
        (NoraPlaylistDetailTokens.libraryTrackHeight - cover) / 2,
    };
    final list = NoraSkeletonGroup(
      label: label,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var index = 0; index < rowCount; index++)
            Padding(
              padding: EdgeInsets.symmetric(
                horizontal: standard ? t.space.xs : 0,
                vertical: math.max(0, verticalPadding),
              ),
              child: Row(
                children: [
                  if (ranked) ...[
                    SizedBox(
                      width: standard
                          ? t.heights.iconLg + t.space.xs
                          : NoraPlaylistDetailTokens.trackRankWidth,
                      child: Center(
                        child: NoraSkeletonBox(
                          width: t.space.sm,
                          height: t.space.md,
                          borderRadius: t.shape.rXs,
                        ),
                      ),
                    ),
                    SizedBox(width: rankGap),
                  ],
                  NoraSkeletonBox(
                    width: cover,
                    height: cover,
                    borderRadius: coverRadius,
                  ),
                  SizedBox(width: t.space.md),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      spacing: t.space.xxs,
                      children: [
                        NoraSkeletonLine(
                          widthFactors: [index.isEven ? 0.74 : 0.58],
                        ),
                        NoraSkeletonLine(
                          style: t.typo.caption,
                          widthFactors: const [0.43],
                        ),
                      ],
                    ),
                  ),
                  SizedBox(
                    width: actionWidth,
                    child: Align(
                      alignment: layout == TrackSkeletonLayout.catalogPlaylist
                          ? AlignmentDirectional.centerEnd
                          : Alignment.center,
                      child: NoraSkeletonBox(
                        width: t.space.xxl,
                        height: t.space.xxl,
                        isCircle: true,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
    return library
        ? MediaQuery.withClampedTextScaling(
            maxScaleFactor: NoraPlaylistDetailTokens.libraryTrackTextScale,
            child: list,
          )
        : list;
  }
}

/// 推荐歌单、专辑及歌单搜索结果的响应式网格。
class PlaylistGridSkeleton extends StatelessWidget {
  const PlaylistGridSkeleton({
    super.key,
    this.itemCount = 4,
    this.label = '加载中',
  });

  final int itemCount;
  final String label;

  @override
  Widget build(BuildContext context) {
    final t = NoraThemeTokens.of(context);
    return NoraSkeletonGroup(
      label: label,
      child: LayoutBuilder(
        builder: (context, constraints) => GridView.builder(
          shrinkWrap: true,
          primary: false,
          padding: EdgeInsets.zero,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: NoraCatalogLayoutTokens.playlistGrid(
            context,
            constraints.maxWidth,
          ),
          itemCount: itemCount,
          itemBuilder: (context, index) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AspectRatio(
                aspectRatio: 1,
                child: NoraSkeletonBox(borderRadius: t.shape.rMd),
              ),
              Expanded(
                child: Padding(
                  padding: NoraCatalogLayoutTokens.playlistMetadataInsets(t),
                  child: Row(
                    children: [
                      const Expanded(
                        child: NoraSkeletonLine(
                          style: NoraCatalogLayoutTokens.playlistTitle,
                          widthFactors: [0.94, 0.69],
                        ),
                      ),
                      SizedBox(
                        width: NoraCatalogLayoutTokens.playlistMenuSize,
                        child: Center(
                          child: NoraSkeletonBox(
                            width: t.space.xs,
                            height: t.heights.iconSm,
                            borderRadius: t.shape.rPill,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 榜单名称、封面和右侧三条预览，尺寸与榜单卡片一致。
class ChartCardSkeleton extends StatelessWidget {
  const ChartCardSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final t = NoraThemeTokens.of(context);
    return NoraSkeletonGroup(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          t.space.md,
          t.space.md,
          t.space.md,
          t.space.md * 2,
        ),
        child: Column(
          spacing: t.space.sm + t.space.xxs,
          children: [
            NoraSkeletonLine(
              style: t.typo.bodyStrong,
              widthFactors: const [0.42],
            ),
            Row(
              children: [
                const NoraSkeletonBox(
                  width: NoraCatalogLayoutTokens.chartCoverSize,
                  height: NoraCatalogLayoutTokens.chartCoverSize,
                ),
                SizedBox(width: t.space.md),
                const Expanded(child: ChartPreviewSkeleton()),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// 榜单卡片已可见时，独立占位曲目预览区域。
class ChartPreviewSkeleton extends StatelessWidget {
  const ChartPreviewSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final t = NoraThemeTokens.of(context);
    return NoraSkeletonGroup(
      label: '加载榜单歌曲',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: t.space.xs,
        children: [
          for (final width in [0.92, 0.76, 0.85])
            ConstrainedBox(
              constraints: const BoxConstraints(
                minHeight: NoraCatalogLayoutTokens.chartTrackMinHeight,
              ),
              child: Row(
                children: [
                  SizedBox(
                    width: t.space.xl,
                    child: Center(
                      child: NoraSkeletonBox(
                        width: t.space.sm,
                        height: t.space.md,
                      ),
                    ),
                  ),
                  SizedBox(width: t.space.sm),
                  Expanded(
                    child: NoraSkeletonLine(
                      style: t.typo.caption,
                      widthFactors: [width],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

enum DetailSkeletonLayout { playlist, album, artist }

/// 详情页的封面、标题、操作栏及首屏歌曲列表。
class DetailHeaderSkeleton extends StatelessWidget {
  const DetailHeaderSkeleton({
    super.key,
    required this.layout,
    this.rowCount = 4,
  });

  final DetailSkeletonLayout layout;
  final int rowCount;

  @override
  Widget build(BuildContext context) {
    final t = NoraThemeTokens.of(context);
    final playlist = layout == DetailSkeletonLayout.playlist;
    final artist = layout == DetailSkeletonLayout.artist;
    return NoraSkeletonGroup(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (playlist) ...[
            Row(
              children: [
                NoraSkeletonBox(
                  width: NoraPlaylistDetailTokens.heroSize,
                  height: NoraPlaylistDetailTokens.heroSize,
                  borderRadius: t.shape.rLg,
                ),
                SizedBox(width: NoraPlaylistDetailTokens.heroGap),
                Expanded(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      minHeight: NoraPlaylistDetailTokens.heroSize,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        NoraSkeletonLine(
                          style: t.typo.heading.merge(
                            NoraPlaylistDetailTokens.titleStyle,
                          ),
                          widthFactors: const [0.94, 0.68],
                        ),
                        Row(
                          spacing: t.space.xs,
                          children: [
                            const NoraSkeletonBox(
                              width: NoraPlaylistDetailTokens.sourceBadgeSize,
                              isCircle: true,
                            ),
                            Expanded(
                              child: NoraSkeletonLine(
                                style: t.typo.caption,
                                widthFactors: const [0.81],
                              ),
                            ),
                          ],
                        ),
                        NoraSkeletonLine(
                          style: t.typo.label,
                          widthFactors: const [0.45],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            Padding(
              padding: NoraPlaylistDetailTokens.actionInsets,
              child: _SkeletonActions(
                count: 3,
                compactTail: true,
                height: NoraPlaylistDetailTokens.actionHeight,
              ),
            ),
            TrackListSkeleton(
              rowCount: rowCount,
              ranked: true,
              layout: TrackSkeletonLayout.catalogPlaylist,
            ),
          ] else ...[
            Padding(
              padding: EdgeInsets.fromLTRB(
                t.space.xl,
                t.space.md,
                t.space.xl,
                0,
              ),
              child: Padding(
                padding: EdgeInsets.all(t.space.xl),
                child: Column(
                  spacing: t.space.md,
                  children: [
                    Center(
                      child: NoraSkeletonBox(
                        width: artist
                            ? NoraCatalogLayoutTokens.artistAvatarSize
                            : NoraCatalogLayoutTokens.albumCoverSize,
                        height: artist
                            ? NoraCatalogLayoutTokens.artistAvatarSize
                            : NoraCatalogLayoutTokens.albumCoverSize,
                        borderRadius: t.shape.rLg,
                        isCircle: artist,
                      ),
                    ),
                    NoraSkeletonLine(
                      style: t.typo.heading,
                      alignment: Alignment.center,
                      widthFactors: const [0.65],
                    ),
                    NoraSkeletonLine(
                      style: t.typo.caption,
                      alignment: Alignment.center,
                      widthFactors: const [0.42],
                    ),
                    _SkeletonActions(
                      count: 2,
                      height: t.components.button.height,
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(
                t.space.xl,
                t.space.xxl,
                t.space.xl,
                t.space.md,
              ),
              child: NoraSkeletonLine(
                style: t.typo.heading,
                widthFactors: const [0.3],
              ),
            ),
            SettingsListSkeleton(
              rowCount: rowCount,
              padding: EdgeInsets.symmetric(horizontal: t.space.xl),
              leadingSize: t.space.huge,
              circle: true,
            ),
          ],
        ],
      ),
    );
  }
}

/// 横向分类胶囊占位，随可用宽度显示可容纳的胶囊。
class ChipRowSkeleton extends StatelessWidget {
  const ChipRowSkeleton({super.key, this.count = 4, this.label = '加载中'});

  final int count;
  final String label;

  @override
  Widget build(BuildContext context) {
    final t = NoraThemeTokens.of(context);
    final caption = t.typo.caption;
    final fontSize = MediaQuery.textScalerOf(context).scale(caption.fontSize!);
    final chipHeight =
        fontSize * (caption.height ?? 1) + (t.space.sm + t.space.xxs) * 2;
    return NoraSkeletonGroup(
      label: label,
      child: LayoutBuilder(
        builder: (context, constraints) {
          var remaining = constraints.maxWidth;
          final chips = <Widget>[];
          for (var index = 0; index < count; index++) {
            final width =
                fontSize * (index.isEven ? 2 : 3) +
                (t.space.lg + t.space.xxs) * 2;
            if (chips.isNotEmpty && width > remaining) break;
            chips.add(
              NoraSkeletonBox(
                width: math.min(width, remaining),
                height: chipHeight,
                borderRadius: t.shape.rPill,
              ),
            );
            remaining -= width + t.space.sm;
          }
          return ConstrainedBox(
            constraints: BoxConstraints(minHeight: t.heights.appBarCompact),
            child: Row(spacing: t.space.sm, children: chips),
          );
        },
      ),
    );
  }
}

/// 有图标或头像、文字及可选尾部控件的列表行。
class SettingsListSkeleton extends StatelessWidget {
  const SettingsListSkeleton({
    super.key,
    this.rowCount = 4,
    this.leadingSize,
    this.showLeading = true,
    this.circle = false,
    this.trailing = true,
    this.widthFactors = const [0.72, 0.48],
    this.padding,
    this.label = '加载中',
  });

  final int rowCount;
  final double? leadingSize;
  final bool showLeading;
  final bool circle;
  final bool trailing;
  final List<double> widthFactors;
  final EdgeInsetsGeometry? padding;
  final String label;

  @override
  Widget build(BuildContext context) {
    final t = NoraThemeTokens.of(context);
    return NoraSkeletonGroup(
      label: label,
      child: Padding(
        padding: padding ?? t.space.pageInsets,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var index = 0; index < rowCount; index++)
              ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: widthFactors.length == 1
                      ? t.heights.rowCompact
                      : t.heights.rowComfortable,
                ),
                child: _ListPlaceholderRow(
                  leadingSize: showLeading
                      ? leadingSize ?? t.heights.iconLg
                      : 0,
                  circle: circle,
                  trailing: trailing,
                  widthFactors: widthFactors,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// 带预览、说明和可选按钮条的内容卡片列表。
class CardListSkeleton extends StatelessWidget {
  const CardListSkeleton({
    super.key,
    this.rowCount = 3,
    this.leadingSize,
    this.circle = false,
    this.trailing = false,
    this.widthFactors = const [0.75, 0.56],
    this.actionCount = 0,
    this.label = '加载中',
  });

  final int rowCount;
  final double? leadingSize;
  final bool circle;
  final bool trailing;
  final List<double> widthFactors;
  final int actionCount;
  final String label;

  @override
  Widget build(BuildContext context) {
    final t = NoraThemeTokens.of(context);
    return NoraSkeletonGroup(
      label: label,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: t.space.sm,
        children: [
          for (var index = 0; index < rowCount; index++)
            DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: t.shape.rMd,
                border: Border.all(
                  color: t.colors.surfaceVariant.withValues(alpha: 0.65),
                ),
              ),
              child: Padding(
                padding: EdgeInsets.all(t.space.lg),
                child: Column(
                  spacing: t.space.md,
                  children: [
                    _ListPlaceholderRow(
                      leadingSize: leadingSize ?? t.heights.appBarCompact,
                      circle: circle,
                      trailing: trailing,
                      widthFactors: widthFactors,
                    ),
                    if (actionCount > 0)
                      _SkeletonActions(
                        count: actionCount,
                        height: t.components.button.height,
                      ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ListPlaceholderRow extends StatelessWidget {
  const _ListPlaceholderRow({
    required this.leadingSize,
    required this.circle,
    required this.trailing,
    required this.widthFactors,
  });

  final double leadingSize;
  final bool circle;
  final bool trailing;
  final List<double> widthFactors;

  @override
  Widget build(BuildContext context) {
    final t = NoraThemeTokens.of(context);
    return Row(
      spacing: t.space.md,
      children: [
        if (leadingSize > 0)
          NoraSkeletonBox(
            width: leadingSize,
            height: leadingSize,
            isCircle: circle,
          ),
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              NoraSkeletonLine(
                widthFactors: [widthFactors.firstOrNull ?? 0.72],
              ),
              if (widthFactors.length > 1)
                NoraSkeletonLine(
                  style: t.typo.caption,
                  widthFactors: widthFactors.skip(1).toList(),
                ),
            ],
          ),
        ),
        if (trailing)
          NoraSkeletonBox(
            width: t.space.xl,
            height: t.space.md,
            borderRadius: t.shape.rPill,
          ),
      ],
    );
  }
}

class _SkeletonActions extends StatelessWidget {
  const _SkeletonActions({
    required this.count,
    required this.height,
    this.compactTail = false,
  });

  final int count;
  final double height;
  final bool compactTail;

  @override
  Widget build(BuildContext context) {
    final t = NoraThemeTokens.of(context);
    return Row(
      spacing: t.space.md,
      children: [
        for (var index = 0; index < count; index++)
          if (compactTail && index > 0)
            NoraSkeletonBox(width: height, height: height, isCircle: true)
          else
            Expanded(
              child: NoraSkeletonBox(
                height: height,
                borderRadius: t.shape.rPill,
              ),
            ),
      ],
    );
  }
}
