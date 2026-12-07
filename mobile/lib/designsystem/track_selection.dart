import 'package:flutter/material.dart';
import 'package:noramusic/designsystem/glass/nora_liquid_glass.dart';
import 'package:noramusic/theme/tokens/playlist_detail_tokens.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// 歌单操作栏与歌曲行共用的圆形选中标记。
class TrackSelectionCircle extends StatelessWidget {
  const TrackSelectionCircle({super.key, required this.selected});

  final bool selected;

  @override
  Widget build(BuildContext context) {
    final colors = NoraTokens.of(context).colors;
    return SizedBox.square(
      dimension: NoraPlaylistDetailTokens.selectionSize,
      child: DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: selected ? NoraPlaylistDetailTokens.accent : colors.surface,
          border: selected
              ? null
              : Border.all(color: colors.textTertiary, width: 1.75),
        ),
        child: selected
            ? Icon(Icons.check_rounded, size: 12, color: colors.textOnAccent)
            : null,
      ),
    );
  }
}

/// 多选模式下置于歌曲列表上方的选择栏（in-flow，不悬浮）。
/// 提供全选、已选计数、批量操作与退出多选。
class TrackSelectionBar extends StatelessWidget {
  /// 创建多选选择栏。
  const TrackSelectionBar({
    super.key,
    required this.selectedCount,
    required this.allSelected,
    required this.onToggleAll,
    required this.onCancel,
    this.onDownload,
    this.onDownloadWithContext,
    this.downloadLabel = '下载',
    this.totalCount,
    this.onAddToPlaylist,
    this.onDelete,
    this.showCancel = true,
    this.margin = const EdgeInsets.only(bottom: 16),
    this.usePlaylistGrid = false,
  });

  /// 已选中的歌曲数量。
  final int selectedCount;
  /// 可选：列表总数，供调用方展示。
  final int? totalCount;
  /// 是否已全选。
  final bool allSelected;
  /// 切换全选回调。
  final VoidCallback onToggleAll;
  /// 可选：批量下载回调。
  final VoidCallback? onDownload;

  /// 可选：带下载按钮上下文的批量下载回调，用于就近弹出音质选择。
  final ValueChanged<BuildContext>? onDownloadWithContext;
  /// 可选：批量加入歌单回调。
  final VoidCallback? onAddToPlaylist;
  /// 可选：批量移除回调。
  final VoidCallback? onDelete;
  /// 退出多选模式回调。
  final VoidCallback onCancel;
  /// 下载按钮文案。
  final String downloadLabel;
  /// 是否显示尾部“取消”按钮（顶部导航已提供退出入口时可关闭）。
  final bool showCancel;
  /// 外边距。
  final EdgeInsetsGeometry margin;

  /// 在曲库歌单网格中使用紧凑的扁平操作栏。
  final bool usePlaylistGrid;

  /// 渲染全选控件、已选数量状态与批量操作按钮。
  @override
  Widget build(BuildContext context) {
    final tokens = NoraTokens.of(context);
    if (usePlaylistGrid) return _buildPlaylistBar(tokens);

    final hasSelection = selectedCount > 0;

    final selectAll = InkWell(
      onTap: onToggleAll,
      borderRadius: BorderRadius.circular(tokens.shape.sm),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 28,
              child: Center(
                child: Icon(
                  allSelected && hasSelection
                      ? Icons.check_circle_rounded
                      : Icons.radio_button_unchecked_rounded,
                  size: 22,
                  color: allSelected && hasSelection
                      ? tokens.colors.accent
                      : tokens.colors.textTertiary.withValues(alpha: 0.75),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '全选',
              style: tokens.typo.caption.copyWith(
                fontWeight: FontWeight.w600,
                color: tokens.colors.textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
    final divider = Container(
      width: 1,
      height: 12,
      margin: const EdgeInsets.symmetric(horizontal: 10),
      color: tokens.colors.hairlineStrong,
    );
    final selection = Text(
      hasSelection ? '已选 $selectedCount 首' : '未选择',
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: tokens.typo.caption.copyWith(
        fontWeight: hasSelection ? FontWeight.w600 : FontWeight.w400,
        color: hasSelection
            ? tokens.colors.textSecondary
            : tokens.colors.textTertiary,
      ),
    );
    const actionGap = 6.0;
    final actions = [
      if (onDownload != null || onDownloadWithContext != null)
        Builder(
          builder: (downloadContext) => _BarAction(
            icon: Icons.download_rounded,
            label: downloadLabel,
            color: hasSelection
                ? tokens.colors.textOnAccent
                : tokens.colors.textTertiary.withValues(alpha: 0.6),
            background: hasSelection
                ? tokens.colors.accent
                : tokens.colors.surfaceVariant,
            onTap: hasSelection
                ? () {
                    if (onDownloadWithContext != null) {
                      onDownloadWithContext!(downloadContext);
                    } else {
                      onDownload?.call();
                    }
                  }
                : null,
          ),
        ),
      if (onAddToPlaylist != null)
        _BarAction(
          icon: Icons.playlist_add_rounded,
          label: '加入歌单',
          color: hasSelection
              ? tokens.colors.textPrimary
              : tokens.colors.textTertiary.withValues(alpha: 0.6),
          background: tokens.colors.surfaceVariant.withValues(
            alpha: hasSelection ? 1.0 : 0.65,
          ),
          onTap: hasSelection ? onAddToPlaylist : null,
        ),
      if (onDelete != null)
        _BarAction(
          icon: Icons.delete_outline_rounded,
          label: '移除',
          color: hasSelection
              ? tokens.colors.danger
              : tokens.colors.textTertiary.withValues(alpha: 0.6),
          background: hasSelection
              ? tokens.colors.dangerSubtle
              : tokens.colors.surfaceVariant.withValues(alpha: 0.65),
          onTap: hasSelection ? onDelete : null,
        ),
      if (showCancel)
        _BarAction(
          label: '取消',
          color: tokens.colors.textSecondary,
          background: tokens.colors.surfaceVariant,
          onTap: onCancel,
        ),
    ];

    return NoraLiquidGlassSurface(
      intensity: GlassIntensity.medium,
      borderRadius: tokens.shape.rMd,
      margin: margin,
      constraints: const BoxConstraints(minHeight: 44),
      padding: EdgeInsets.fromLTRB(tokens.space.xs - 0.8, 6, 12, 6),
      child: Row(
        children: [
          selectAll,
          divider,
          Expanded(child: selection),
          const SizedBox(width: 8),
          Row(
            mainAxisSize: MainAxisSize.min,
            spacing: actionGap,
            children: actions,
          ),
        ],
      ),
    );
  }

  Widget _buildPlaylistBar(NoraTokens tokens) {
    final colors = tokens.colors;
    final hasSelection = selectedCount > 0;
    final isDark = tokens.brightness == Brightness.dark;
    final radius = tokens.shape.rMd;

    Widget actionPill({
      required String label,
      required IconData icon,
      required VoidCallback? onPressed,
      bool danger = false,
      bool primary = false,
    }) {
      final enabled = onPressed != null;
      final bg = !enabled
          ? colors.surfaceSunken.withValues(alpha: isDark ? 0.45 : 0.65)
          : danger
          ? colors.dangerSubtle
          : primary
          ? colors.accentSubtle
          : colors.surfaceSunken;
      final fg = !enabled
          ? colors.textTertiary.withValues(alpha: 0.65)
          : danger
          ? colors.danger
          : primary
          ? colors.accent
          : colors.textPrimary;

      return Material(
        color: bg,
        borderRadius: tokens.shape.rPill,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          child: SizedBox(
            height: 36,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon, size: 16, color: fg),
                  const SizedBox(width: 5),
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: tokens.typo.caption.copyWith(
                        fontWeight: FontWeight.w600,
                        color: fg,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final batchActions = <Widget>[
      if (onAddToPlaylist != null)
        Expanded(
          child: actionPill(
            label: '加入歌单',
            icon: Icons.playlist_add_rounded,
            primary: true,
            onPressed: hasSelection ? onAddToPlaylist : null,
          ),
        ),
      if (onDownload != null || onDownloadWithContext != null)
        Expanded(
          child: Builder(
            builder: (downloadContext) => actionPill(
              label: downloadLabel,
              icon: Icons.download_rounded,
              onPressed: hasSelection
                  ? () {
                      if (onDownloadWithContext != null) {
                        onDownloadWithContext!(downloadContext);
                      } else {
                        onDownload?.call();
                      }
                    }
                  : null,
            ),
          ),
        ),
      if (onDelete != null)
        Expanded(
          child: actionPill(
            label: '移除',
            icon: Icons.delete_outline_rounded,
            danger: true,
            onPressed: hasSelection ? onDelete : null,
          ),
        ),
    ];

    return Padding(
      padding: margin,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colors.surface.withValues(alpha: isDark ? 0.72 : 0.90),
          borderRadius: radius,
          border: Border.all(
            color: isDark
                ? colors.hairline
                : colors.surface.withValues(alpha: 0.95),
            width: 0.9,
          ),
          boxShadow: isDark
              ? null
              : const [NoraPlaylistDetailTokens.librarySelectionShadow],
        ),
        child: ClipRRect(
          borderRadius: radius,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Tooltip(
                      message: allSelected ? '取消全选' : '全选',
                      excludeFromSemantics: !hasSelection,
                      child: Semantics(
                        checked: allSelected,
                        button: true,
                        child: InkWell(
                          onTap: onToggleAll,
                          borderRadius: tokens.shape.rPill,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 4,
                              vertical: 4,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                TrackSelectionCircle(
                                  selected: allSelected && hasSelection,
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  allSelected && hasSelection ? '取消全选' : '全选',
                                  style: tokens.typo.caption.copyWith(
                                    fontWeight: FontWeight.w600,
                                    color: colors.textPrimary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        hasSelection ? '已选 $selectedCount 首' : '请选择歌曲',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: tokens.typo.caption.copyWith(
                          fontWeight: hasSelection
                              ? FontWeight.w600
                              : FontWeight.w400,
                          color: hasSelection
                              ? colors.accent
                              : colors.textTertiary,
                        ),
                      ),
                    ),
                    if (showCancel)
                      Material(
                        color: colors.surfaceSunken,
                        borderRadius: tokens.shape.rPill,
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: onCancel,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 5,
                            ),
                            child: Text(
                              '取消',
                              style: tokens.typo.caption.copyWith(
                                fontWeight: FontWeight.w600,
                                color: colors.textSecondary,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                if (batchActions.isNotEmpty) ...[
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Divider(height: 1, color: colors.hairline),
                  ),
                  Row(
                    children: [
                      for (var i = 0; i < batchActions.length; i++) ...[
                        if (i > 0) const SizedBox(width: 8),
                        batchActions[i],
                      ],
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 操作栏内的横排操作按钮（可选图标 + 文字）。
class _BarAction extends StatelessWidget {
  /// 创建操作按钮。
  const _BarAction({
    this.icon,
    required this.label,
    required this.color,
    required this.background,
    required this.onTap,
  });

  /// 可选图标。
  final IconData? icon;
  /// 文案。
  final String label;
  /// 前景色。
  final Color color;
  /// 背景色。
  final Color background;
  /// 点击回调；为 null 时处于禁用态。
  final VoidCallback? onTap;

  /// 渲染图标 + 文字的液态玻璃胶囊按钮。
  @override
  Widget build(BuildContext context) {
    final tokens = NoraThemeTokens.of(context);
    final enabled = onTap != null;
    return NoraLiquidGlassSurface(
      intensity: GlassIntensity.light,
      isPill: true,
      lite: !enabled,
      interactiveTouch: enabled,
      tint: background,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          borderRadius: tokens.shape.rPill,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 16, color: color),
                  const SizedBox(width: 4),
                ],
                Text(
                  label,
                  style: tokens.typo.label.copyWith(
                    fontWeight: FontWeight.w600,
                    color: color,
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

