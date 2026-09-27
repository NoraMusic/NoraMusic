import 'package:flutter/material.dart';
import 'package:noramusic/designsystem/nora_theme.dart';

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
    final ext = NoraThemeExtension.of(context);
    final hasSelection = selectedCount > 0;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: ext.surface,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: ext.border.withValues(alpha: 0.3)),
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
              color: allSelected ? ext.accent : ext.textSecondary.withValues(alpha: 0.4),
            ),
          ),

          const SizedBox(width: 12),

          // 全选文字
          InkWell(
            onTap: onToggleAll,
            borderRadius: NoraRadii.small,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
              child: Text(
                '全选',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: ext.textPrimary,
                ),
              ),
            ),
          ),

          const SizedBox(width: 16),

          // 已选数量徽章
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            decoration: BoxDecoration(
              color: ext.accent.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              '已选 $selectedCount 首',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: ext.accent,
              ),
            ),
          ),

          const Spacer(),

          // 下载按钮
          if (hasSelection) ...[
            InkWell(
              onTap: onDownload,
              borderRadius: BorderRadius.circular(24),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                decoration: BoxDecoration(
                  color: ext.accent.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(24),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.download_outlined,
                      size: 22,
                      color: ext.accent,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '下载',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: ext.accent,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 12),
          ],

          // 取消按钮
          InkWell(
            onTap: onCancel,
            borderRadius: BorderRadius.circular(24),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: BoxDecoration(
                color: ext.surfaceVariant.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(24),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.close,
                    size: 22,
                    color: ext.textSecondary,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '取消',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: ext.textSecondary,
                    ),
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

/// 紧凑的图标按钮 - 支持禁用状态
class _CompactIconButton extends StatelessWidget {
  const _CompactIconButton({
    required this.icon,
    required this.color,
    required this.enabled,
    this.onPressed,
  });

  final IconData icon;
  final Color color;
  final bool enabled;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    final displayColor = enabled ? color : ext.textSecondary.withValues(alpha: 0.3);

    return InkWell(
      onTap: onPressed,
      borderRadius: BorderRadius.circular(18),
      child: Container(
        width: 32,
        height: 32,
        decoration: BoxDecoration(
          color: enabled
            ? color.withValues(alpha: 0.12)
            : ext.surfaceVariant.withValues(alpha: 0.5),
          shape: BoxShape.circle,
        ),
        child: Icon(
          icon,
          size: 18,
          color: displayColor,
        ),
      ),
    );
  }
}
