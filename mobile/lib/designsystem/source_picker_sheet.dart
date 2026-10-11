import 'package:flutter/material.dart';
import 'package:noramusic/designsystem/nora_sheet.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';
import 'package:noramusic/designsystem/source_chip.dart';

/// 「选择音源」底部弹层,与原型 sheetSrcPick 一致:
/// 平台圆形 logo 行,选中项右侧 accent 对勾。
Future<void> showSourcePickerSheet(
  BuildContext context, {
  required List<(String, String)> sources,
  required String current,
  required ValueChanged<String> onSelect,
}) {
  var isSelecting = false;
  return showNoraSheet(
    context,
    title: '选择音源',
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final s in sources)
          _SourceRow(
            code: s.$1,
            name: s.$2,
            selected: current == s.$1,
            onTap: () {
              if (isSelecting) return;
              isSelecting = true;
              onSelect(s.$1);
              Navigator.of(context, rootNavigator: true).pop();
            },
          ),
      ],
    ),
  );
}

/// 弹层内的单个音源行。
class _SourceRow extends StatelessWidget {
  /// 创建音源行。
  const _SourceRow({
    required this.code,
    required this.name,
    required this.selected,
    required this.onTap,
  });

  /// 平台代码。
  final String code;
  /// 显示名称。
  final String name;
  /// 是否为当前选中项。
  final bool selected;
  /// 点击选择回调。
  final VoidCallback onTap;

  /// 渲染 Logo、名称与选中对勾。
  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 13),
        child: Row(
          children: [
            SourceLogo(code: code),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                name,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                  color: tokens.colors.textPrimary,
                ),
              ),
            ),
            if (selected)
              Icon(Icons.check_rounded, size: 20, color: tokens.colors.accent),
          ],
        ),
      ),
    );
  }
}
