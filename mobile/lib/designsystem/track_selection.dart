import 'package:flutter/material.dart';
import 'package:noramusic/designsystem/nora_theme.dart';

/// 多选模式下置于歌曲列表上方的选择栏（in-flow，不悬浮）。
/// 提供全选、已选计数、批量下载与退出多选。
class TrackSelectionBar extends StatelessWidget {
  const TrackSelectionBar({
    super.key,
    required this.selectedCount,
    required this.allSelected,
    required this.onToggleAll,
    required this.onDownload,
    required this.onCancel,
    this.downloadLabel = '下载',
  });

  final int selectedCount;
  final bool allSelected;
  final VoidCallback onToggleAll;
  final VoidCallback onDownload;
  final VoidCallback onCancel;
  final String downloadLabel;

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    final canDownload = selectedCount > 0;
    return Container(
      margin: const EdgeInsets.only(bottom: NoraSpacing.s12),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: ext.surfaceVariant,
        borderRadius: NoraRadii.medium,
        border: Border.all(color: ext.border),
      ),
      child: Row(
        children: [
          InkWell(
            onTap: onToggleAll,
            borderRadius: NoraRadii.small,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
              child: Row(
                children: [
                  Icon(
                    allSelected
                        ? Icons.check_circle
                        : Icons.radio_button_unchecked,
                    size: 22,
                    color: allSelected
                        ? ext.accent
                        : ext.textSecondary.withValues(alpha: 0.6),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '全选',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: ext.textPrimary,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              '已选 $selectedCount 首',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 13, color: ext.textSecondary),
            ),
          ),
          TextButton.icon(
            onPressed: canDownload ? onDownload : null,
            icon: const Icon(Icons.download_outlined, size: 18),
            label: Text(downloadLabel),
            style: TextButton.styleFrom(
              foregroundColor: ext.accent,
              disabledForegroundColor: ext.textSecondary.withValues(alpha: 0.4),
            ),
          ),
          IconButton(
            tooltip: '退出多选',
            onPressed: onCancel,
            icon: Icon(Icons.close, size: 20, color: ext.textSecondary),
          ),
        ],
      ),
    );
  }
}
