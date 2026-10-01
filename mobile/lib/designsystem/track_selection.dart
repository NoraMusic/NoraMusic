import 'package:flutter/material.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// 多选模式下置于歌曲列表上方的选择栏（in-flow，不悬浮）。
/// 提供全选、已选计数、批量操作与退出多选。
class TrackSelectionBar extends StatelessWidget {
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

  final int selectedCount;
  final int? totalCount;
  final bool allSelected;
  final VoidCallback onToggleAll;
  final VoidCallback onDownload;
  final VoidCallback? onAddToPlaylist;
  final VoidCallback? onDelete;
  final VoidCallback onCancel;
  final String downloadLabel;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final hasSelection = selectedCount > 0;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: tokens.colors.surface,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: tokens.colors.hairline.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          // 全选图标
          InkWell(
            onTap: onToggleAll,
            borderRadius: BorderRadius.circular(20),
            child: Icon(
              allSelected
                  ? Icons.check_circle
                  : Icons.radio_button_unchecked,
              size: 26,
              color: allSelected ? tokens.colors.accent : tokens.colors.textSecondary.withValues(alpha: 0.4),
            ),
          ),

          const SizedBox(width: 12),

          // 全选文字
          InkWell(
            onTap: onToggleAll,
            borderRadius: BorderRadius.circular(tokens.shape.sm),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
              child: Text(
                '全选',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: tokens.colors.textPrimary,
                ),
              ),
            ),
          ),

          const SizedBox(width: 16),

          // 已选数量徽章
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            decoration: BoxDecoration(
              color: tokens.colors.accent.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              '已选 $selectedCount 首',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: tokens.colors.accent,
              ),
            ),
          ),

          if (hasSelection && onAddToPlaylist != null) ...[
            const Spacer(),
            _BarAction(
              icon: Icons.playlist_add,
              label: '加入歌单',
              color: tokens.colors.textPrimary,
              background: tokens.colors.surfaceVariant.withValues(alpha: 0.5),
              onTap: onAddToPlaylist!,
            ),
          ],

          const Spacer(),

          // 下载按钮
          if (hasSelection) ...[
            _BarAction(
              icon: Icons.download_outlined,
              label: downloadLabel,
              color: tokens.colors.accent,
              background: tokens.colors.accent.withValues(alpha: 0.1),
              onTap: onDownload,
            ),
            const SizedBox(width: 12),
            if (onDelete != null) ...[
              _BarAction(
                icon: Icons.delete_outline,
                label: '移除',
                color: tokens.colors.danger,
                background: tokens.colors.danger.withValues(alpha: 0.1),
                onTap: onDelete!,
              ),
              const SizedBox(width: 12),
            ],
          ],

          // 取消按钮
          _BarAction(
            icon: Icons.close,
            label: '取消',
            color: tokens.colors.textSecondary,
            background: tokens.colors.surfaceVariant.withValues(alpha: 0.5),
            onTap: onCancel,
          ),
        ],
      ),
    );
  }
}

/// 操作栏内的「图标在上、文字在下」竖排操作按钮。
class _BarAction extends StatelessWidget {
  const _BarAction({
    required this.icon,
    required this.label,
    required this.color,
    required this.background,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color color;
  final Color background;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(24),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(24),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 22, color: color),
            const SizedBox(height: 2),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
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

