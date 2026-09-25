import 'package:flutter/material.dart';
import 'package:noramusic/designsystem/nora_theme.dart';

/// 全局底部弹层容器,与原型 showAppSheet 一致:
/// 抓手 + 可选标题 + 可滚动内容,覆盖悬浮导航条,主题感知背景。
Future<void> showNoraSheet(
  BuildContext context, {
  String? title,
  required Widget child,
}) {
  final ext = NoraThemeExtension.of(context);
  final isDark = Theme.of(context).brightness == Brightness.dark;
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: isDark ? NoraColors.glassDark : NoraColors.surfaceLight,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (sheetContext) => SafeArea(
      top: false,
      child: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: ext.textSecondary.withValues(alpha: 0.35),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              if (title != null) ...[
                const SizedBox(height: 14),
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: ext.textPrimary,
                  ),
                ),
                const SizedBox(height: 6),
              ] else
                const SizedBox(height: 12),
              child,
            ],
          ),
        ),
      ),
    ),
  );
}
