import 'package:flutter/material.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// 多选模式下置于歌曲列表上方的选择栏（in-flow，不悬浮）。
/// 提供全选、已选计数、批量操作与退出多选。
class TrackSelectionBar extends StatelessWidget {
  /// 创建多选选择栏。
  const TrackSelectionBar({
    super.key,
    required this.selectedCount,
    required this.allSelected,
    required this.onToggleAll,
    required this.onDownload,
    required this.onCancel,
    this.downloadLabel = '下载',
    this.totalCount,
    this.onAddToPlaylist,
    this.onDelete,
  });

  /// 已选中的歌曲数量。
  final int selectedCount;
  /// 可选：列表总数，供调用方展示。
  final int? totalCount;
  /// 是否已全选。
  final bool allSelected;
  /// 切换全选回调。
  final VoidCallback onToggleAll;
  /// 批量下载回调。
  final VoidCallback onDownload;
  /// 可选：批量加入歌单回调。
  final VoidCallback? onAddToPlaylist;
  /// 可选：批量移除回调。
  final VoidCallback? onDelete;
  /// 退出多选模式回调。
  final VoidCallback onCancel;
  /// 下载按钮文案。
  final String downloadLabel;

  /// 渲染全选控件、已选数量徽章与批量操作按钮。
  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final hasSelection = selectedCount > 0;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: tokens.colors.canvasElevated,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: tokens.colors.hairlineStrong.withValues(alpha: 0.08),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: tokens.colors.shadow.withValues(alpha: 0.06),
            blurRadius: 12,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          // 全选图标
          InkWell(
            onTap: onToggleAll,
            borderRadius: BorderRadius.circular(20),
            child: Padding(
              padding: const EdgeInsets.all(3),
              child: Icon(
                allSelected
                    ? Icons.check_circle
                    : Icons.radio_button_unchecked,
                size: 22,
                color: allSelected
                    ? tokens.colors.accent
                    : tokens.colors.textSecondary.withValues(alpha: 0.5),
              ),
            ),
          ),

          const SizedBox(width: 6),

          // 全选文字
          InkWell(
            onTap: onToggleAll,
            borderRadius: BorderRadius.circular(tokens.shape.xs),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
              child: Text(
                '全选',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: tokens.colors.textPrimary,
                ),
              ),
            ),
          ),

          const SizedBox(width: 8),

          // 已选数量徽章
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: tokens.colors.accent.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              '已选 $selectedCount 首',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: tokens.colors.accent,
              ),
            ),
          ),

          const Spacer(),

          // 操作按钮组
          if (hasSelection)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _BarAction(
                  icon: Icons.download_outlined,
                  label: downloadLabel,
                  color: tokens.colors.accent,
                  background: tokens.colors.accent.withValues(alpha: 0.12),
                  onTap: onDownload,
                ),
                if (onDelete != null) ...[
                  const SizedBox(width: 6),
                  _BarAction(
                    icon: Icons.delete_outline,
                    label: '移除',
                    color: tokens.colors.danger,
                    background: tokens.colors.danger.withValues(alpha: 0.1),
                    onTap: onDelete!,
                  ),
                ],
              ],
            ),
        ],
      ),
    );
  }
}

/// 操作栏内的横排操作按钮（图标 + 文字）。
class _BarAction extends StatelessWidget {
  /// 创建操作按钮。
  const _BarAction({
    required this.icon,
    required this.label,
    required this.color,
    required this.background,
    required this.onTap,
  });

  /// 图标。
  final IconData icon;
  /// 文案。
  final String label;
  /// 前景色。
  final Color color;
  /// 背景色。
  final Color background;
  /// 点击回调。
  final VoidCallback onTap;

  /// 渲染图标 + 文字的胶囊按钮。
  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: color),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

