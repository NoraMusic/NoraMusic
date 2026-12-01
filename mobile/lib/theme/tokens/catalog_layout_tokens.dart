import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// 封面尺寸和目录网格规格，由正文与加载占位共用。
abstract final class NoraCatalogLayoutTokens {
  static const albumCoverSize = 170.0;
  static const artistAvatarSize = 96.0;
  static const trackCoverSize = 46.0;
  static const chartCoverSize = 92.0;
  static const chartTrackMinHeight = 28.0;
  static const playlistMenuSize = 38.0;
  static const playlistTitle = TextStyle(
    fontSize: 13.5,
    fontWeight: FontWeight.w500,
    height: 1.36,
  );

  static EdgeInsets playlistMetadataInsets(NoraThemeTokens tokens) =>
      EdgeInsets.fromLTRB(
        tokens.space.sm + tokens.space.xxs,
        tokens.space.sm,
        tokens.space.xxs,
        tokens.space.sm,
      );

  static SliverGridDelegateWithFixedCrossAxisCount playlistGrid(
    BuildContext context,
    double width,
  ) {
    final tokens = NoraThemeTokens.of(context);
    final count = width >= 700 ? 4 : 2;
    final gap = tokens.space.md;
    final tileWidth = math.max(0.0, width - gap * (count - 1)) / count;
    return SliverGridDelegateWithFixedCrossAxisCount(
      crossAxisCount: count,
      crossAxisSpacing: gap,
      mainAxisSpacing: tokens.space.lg,
      mainAxisExtent: playlistTileMainAxisExtent(context, tileWidth),
    );
  }
}

/// 主轴高度预留方形封面、两行标题和更多按钮。
double playlistTileMainAxisExtent(BuildContext context, double width) {
  final tokens = NoraThemeTokens.of(context);
  const style = NoraCatalogLayoutTokens.playlistTitle;
  final titleHeight =
      MediaQuery.textScalerOf(context).scale(style.fontSize!) *
      style.height! *
      2;
  final metadataHeight = math.max(
    titleHeight,
    NoraCatalogLayoutTokens.playlistMenuSize,
  );
  return width +
      metadataHeight.ceilToDouble() +
      NoraCatalogLayoutTokens.playlistMetadataInsets(tokens).vertical +
      tokens.space.xs;
}
