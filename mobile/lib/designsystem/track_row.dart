import 'package:flutter/material.dart';
import 'package:noramusic/designsystem/cover_image.dart';
import 'package:noramusic/designsystem/track_selection.dart';
import 'package:noramusic/theme/tokens/playlist_detail_tokens.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

enum TrackRowLayout { standard, catalogPlaylist, libraryPlaylist }

/// 标准歌曲列表行：封面、标题/歌手、来源与时长等元信息。
class TrackRow extends StatelessWidget {
  /// 创建歌曲行。
  const TrackRow({
    super.key,
    required this.title,
    required this.artist,
    this.album,
    this.source,
    this.sourceTagSuccess = false,
    this.reserveSourceSpace = false,
    this.quality,
    this.cover,
    this.shimmerCoverWhileLoading = false,
    this.gradientColors,
    this.isPlaying = false,
    this.isDownloaded = false,
    this.rank,
    this.duration,
    this.onTap,
    this.onMore,
    this.onMoreWithContext,
    this.coverSize = 52,
    this.coverRadius = 10,
    this.verticalPadding = 8.0,
    this.selectMode = false,
    this.selected = false,
    this.onLongPress,
    this.onSelectToggle,
    this.layout = TrackRowLayout.standard,
  });

  /// 歌曲标题。
  final String title;
  /// 歌手名。
  final String artist;
  /// 专辑名，可选。
  final String? album;
  /// 来源平台代码。
  final String? source;

  /// 为来源标签启用成功色。
  final bool sourceTagSuccess;

  /// 优先显示「已下载」「缓存」等固定短标签。
  final bool reserveSourceSpace;

  /// 音质标签文案。
  final String? quality;

  /// 封面图数据源。
  final ImageProvider? cover;

  /// 未解码的远程封面使用扫光占位。
  final bool shimmerCoverWhileLoading;

  /// 缺图时渐变占位使用的颜色。
  final List<Color>? gradientColors;

  /// 是否正在播放。
  final bool isPlaying;
  /// 是否已下载。
  final bool isDownloaded;
  /// 排行榜名次，非空时行首渲染名次。
  final int? rank;
  /// 时长文案。
  final String? duration;
  /// 点击播放回调。
  final VoidCallback? onTap;
  /// 尾部更多操作回调，非空时显示更多按钮。
  final VoidCallback? onMore;

  /// 带触发按钮上下文的尾部更多操作回调，便于就近锚点弹出菜单。
  final ValueChanged<BuildContext>? onMoreWithContext;
  /// 封面边长。
  final double coverSize;
  /// 封面圆角半径。
  final double coverRadius;
  /// 行的上下内边距。
  final double verticalPadding;

  /// 名次、勾选框及更多操作的布局规格。
  final TrackRowLayout layout;

  /// 多选模式：为 true 时行首显示复选框，点击整行切换选中而非播放。
  final bool selectMode;

  /// 多选模式下当前行是否被选中。
  final bool selected;

  /// 长按进入多选模式的回调；非多选模式下也生效。
  final VoidCallback? onLongPress;

  /// 多选模式下点击行的选中切换回调。
  final VoidCallback? onSelectToggle;

  /// 组装复选框/名次、封面、歌曲信息与尾部操作。
  @override
  Widget build(BuildContext context) {
    final tokens = NoraTokens.of(context);
    final playlistLayout = layout != TrackRowLayout.standard;
    final libraryLayout = layout == TrackRowLayout.libraryPlaylist;
    final leadingGap = switch (layout) {
      TrackRowLayout.standard => 8.0,
      TrackRowLayout.catalogPlaylist => NoraPlaylistDetailTokens.gap,
      TrackRowLayout.libraryPlaylist => NoraPlaylistDetailTokens.libraryRankGap,
    };
    final usesSelectionCircle =
        layout == TrackRowLayout.catalogPlaylist && selectMode;
    final sourceTag = source?.isNotEmpty == true
        ? _SourceTag(source: source!, success: sourceTagSuccess)
        : null;
    Widget? rankLabel;
    if (rank != null && !selectMode) {
      rankLabel = isPlaying
          ? Icon(Icons.graphic_eq, color: tokens.colors.accent, size: 18)
          : Text(
              '$rank',
              textAlign: libraryLayout ? TextAlign.left : TextAlign.center,
              style: libraryLayout
                  ? tokens.typo.numeric
                        .merge(NoraPlaylistDetailTokens.libraryRankStyle)
                        .copyWith(
                          color: tokens.brightness == Brightness.dark
                              ? tokens.colors.textTertiary
                              : NoraPlaylistDetailTokens.libraryRankLight,
                        )
                  : tokens.typo.numeric.copyWith(
                      color: switch (rank) {
                        1 => tokens.colors.rankFirst,
                        2 => tokens.colors.rankSecond,
                        3 => tokens.colors.rankThird,
                        _ => tokens.colors.textTertiary,
                      },
                    ),
            );
    }

    final row = Semantics(
      container: true,
      checked: usesSelectionCircle ? selected : null,
      selected: usesSelectionCircle
          ? null
          : (selectMode ? selected : isPlaying),
      child: Padding(
        padding: playlistLayout
            ? EdgeInsets.only(
                left: usesSelectionCircle
                    ? NoraPlaylistDetailTokens.selectionInset
                    : 0,
              )
            : EdgeInsets.symmetric(horizontal: tokens.space.xs),
        child: Row(
          children: [
            Expanded(
              child: InkWell(
                onTap: selectMode ? onSelectToggle : onTap,
                onLongPress: onLongPress,
                borderRadius: BorderRadius.circular(tokens.shape.sm),
                child: Container(
                  constraints: libraryLayout
                      ? const BoxConstraints.tightFor(
                          height: NoraPlaylistDetailTokens.libraryTrackHeight,
                        )
                      : null,
                  padding: libraryLayout
                      ? EdgeInsetsDirectional.only(
                          start: selectMode
                              ? NoraPlaylistDetailTokens.librarySelectionInset
                              : 0,
                        )
                      : EdgeInsets.symmetric(vertical: verticalPadding),
                  child: Row(
                    children: [
                      if (selectMode) ...[
                        if (usesSelectionCircle)
                          TrackSelectionCircle(selected: selected)
                        else
                          SizedBox(
                            width: libraryLayout
                                ? NoraPlaylistDetailTokens.trackRankWidth
                                : 28,
                            child: Center(
                              child: Icon(
                                selected
                                    ? Icons.check_circle_rounded
                                    : Icons.radio_button_unchecked_rounded,
                                size: NoraPlaylistDetailTokens
                                    .trackCheckboxIconSize,
                                color: selected
                                    ? tokens.colors.accent
                                    : tokens.colors.textTertiary.withValues(
                                        alpha: 0.75,
                                      ),
                              ),
                            ),
                          ),
                        SizedBox(width: leadingGap),
                      ] else if (rankLabel != null) ...[
                        SizedBox(
                          width: playlistLayout
                              ? NoraPlaylistDetailTokens.trackRankWidth
                              : 28,
                          child: Align(
                            alignment: libraryLayout
                                ? Alignment.centerLeft
                                : Alignment.center,
                            child: playlistLayout
                                ? FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: rankLabel,
                                  )
                                : rankLabel,
                          ),
                        ),
                        SizedBox(width: leadingGap),
                      ],
                      CoverImage(
                        semanticLabel: '$title 封面',
                        size: coverSize,
                        image: cover,
                        shimmerWhileLoading: shimmerCoverWhileLoading,
                        gradientColors: gradientColors,
                        title: title,
                        borderRadius: BorderRadius.circular(coverRadius),
                      ),
                      SizedBox(
                        width: playlistLayout
                            ? NoraPlaylistDetailTokens.gap
                            : tokens.space.md,
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style:
                                  (isPlaying
                                          ? tokens.typo.bodyStrong
                                          : tokens.typo.body)
                                      .copyWith(
                                        color: isPlaying
                                            ? tokens.colors.accent
                                            : tokens.colors.textPrimary,
                                      ),
                            ),
                            const SizedBox(height: 3),
                            Row(
                              children: [
                                Flexible(
                                  flex: libraryLayout ? 3 : 1,
                                  child: Text(
                                    artist,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: tokens.typo.caption.copyWith(
                                      color: tokens.colors.textSecondary,
                                    ),
                                  ),
                                ),
                                if (sourceTag != null) ...[
                                  const SizedBox(width: 6),
                                  if (libraryLayout && !reserveSourceSpace)
                                    Flexible(child: sourceTag)
                                  else
                                    sourceTag,
                                ],
                              ],
                            ),
                          ],
                        ),
                      ),
                      if (duration != null) ...[
                        SizedBox(width: tokens.space.xs),
                        Text(
                          duration!,
                          style: tokens.typo.numeric.copyWith(
                            color: tokens.colors.textSecondary,
                          ),
                        ),
                      ],
                      if (isPlaying && rank == null) ...[
                        SizedBox(width: tokens.space.xs),
                        Icon(
                          Icons.graphic_eq,
                          color: tokens.colors.accent,
                          size: 20,
                        ),
                      ],
                      if (isDownloaded) ...[
                        SizedBox(width: tokens.space.xs),
                        const DownloadedMark(),
                      ],
                    ],
                  ),
                ),
              ),
            ),
            if ((onMore != null || onMoreWithContext != null) &&
                !selectMode &&
                playlistLayout)
              Builder(
                builder: (moreContext) => _TrackMoreButton(
                  label: '$title 更多操作',
                  onTap: () {
                    if (onMoreWithContext != null) {
                      onMoreWithContext!(moreContext);
                    } else {
                      onMore?.call();
                    }
                  },
                  centered: libraryLayout,
                ),
              )
            else if ((onMore != null || onMoreWithContext != null) &&
                !selectMode)
              Builder(
                builder: (moreContext) => Tooltip(
                  message: '$title 更多操作',
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      if (onMoreWithContext != null) {
                        onMoreWithContext!(moreContext);
                      } else {
                        onMore?.call();
                      }
                    },
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        minWidth: 44,
                        minHeight: 44,
                      ),
                      child: Center(
                        child: Icon(
                          Icons.more_vert,
                          size: 18,
                          color: tokens.colors.textSecondary,
                        ),
                      ),
                    ),
                  ),
                ),
              )
            else if (libraryLayout && !selectMode)
              const SizedBox(width: NoraPlaylistDetailTokens.libraryActionSize),
          ],
        ),
      ),
    );
    return libraryLayout
        ? MediaQuery.withClampedTextScaling(
            maxScaleFactor: NoraPlaylistDetailTokens.libraryTrackTextScale,
            child: row,
          )
        : row;
  }
}

class _TrackMoreButton extends StatelessWidget {
  const _TrackMoreButton({
    required this.label,
    required this.onTap,
    required this.centered,
  });

  final String label;
  final VoidCallback onTap;
  final bool centered;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraTokens.of(context);
    final isDark = tokens.brightness == Brightness.dark;
    final icon = Icon(
      Icons.more_vert_rounded,
      size: NoraPlaylistDetailTokens.moreIconSize,
      color: isDark
          ? tokens.colors.textSecondary
          : NoraPlaylistDetailTokens.moreIconLight,
    );
    return Tooltip(
      message: label,
      child: SizedBox.square(
        dimension: centered
            ? NoraPlaylistDetailTokens.libraryActionSize
            : kMinInteractiveDimension,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onTap,
            borderRadius: tokens.shape.rPill,
            child: centered
                ? Center(child: icon)
                : Align(
                    alignment: Alignment.centerRight,
                    child: Ink(
                      width: NoraPlaylistDetailTokens.compactControlSize,
                      height: NoraPlaylistDetailTokens.compactControlSize,
                      decoration: BoxDecoration(
                        color: isDark
                            ? NoraPlaylistDetailTokens.moreFillDark
                            : NoraPlaylistDetailTokens.moreFillLight,
                        shape: BoxShape.circle,
                      ),
                      child: icon,
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}

/// 已完成下载歌曲的状态标记，尺寸与配色由主题控制。
///
/// 刻意与操作按钮保持视觉区别：只表达状态，
/// 不与尾部更多菜单争夺注意力。
class DownloadedMark extends StatelessWidget {
  /// 创建已下载标记。
  const DownloadedMark({super.key, this.size = 24});

  /// 标记边长。
  final double size;

  /// 渲染成功色描边方块与下载完成图标。
  @override
  Widget build(BuildContext context) {
    final tokens = NoraThemeTokens.of(context);
    return Semantics(
      label: '已下载',
      child: Tooltip(
        message: '已下载',
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: tokens.colors.successSubtle,
            borderRadius: BorderRadius.circular(tokens.shape.sm),
            border: Border.all(
              color: tokens.colors.success.withValues(alpha: 0.45),
            ),
          ),
          alignment: Alignment.center,
          child: Icon(
            Icons.download_done_rounded,
            size: size * 0.58,
            color: tokens.colors.success,
          ),
        ),
      ),
    );
  }
}

/// 行内平台来源小标签。
class _SourceTag extends StatelessWidget {
  /// 创建来源标签。
  const _SourceTag({required this.source, required this.success});

  /// 来源平台代码。
  final String source;
  final bool success;

  /// 平台代码转中文显示名。
  static String _nameOf(String code) {
    return switch (code) {
      'kw' => '酷我',
      'kg' => '酷狗',
      'tx' => 'QQ',
      'wy' => '网易',
      'mg' => '咪咕',
      'qs' => '汽水',
      _ => code,
    };
  }

  /// 渲染平台名小标签。
  @override
  Widget build(BuildContext context) {
    final tokens = NoraTokens.of(context);
    final colors = tokens.colors;
    // 浅色主题的成功色略微加深，便于阅读小字号标签。
    final foreground = !success
        ? colors.textSecondary
        : tokens.brightness == Brightness.dark
        ? colors.success
        : Color.alphaBlend(
            colors.textPrimary.withValues(alpha: 0.25),
            colors.success,
          );
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        color: success
            ? Color.alphaBlend(colors.successSubtle, colors.surface)
            : colors.surfaceVariant,
        borderRadius: BorderRadius.circular(tokens.shape.sm),
        border: Border.all(
          color: success ? colors.successSubtle : colors.hairline,
          width: 0.6,
        ),
      ),
      child: Text(
        _nameOf(source),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: tokens.typo.label.copyWith(color: foreground),
      ),
    );
  }
}
