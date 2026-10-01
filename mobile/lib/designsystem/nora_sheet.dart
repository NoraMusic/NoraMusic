import 'package:flutter/material.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// 全局底部弹层容器,与原型 showAppSheet 一致:
/// 抓手 + 可选标题 + 可滚动内容,覆盖悬浮导航条,主题感知背景。
/// [heightFactor] 非空时弹层固定为屏高 × heightFactor,内容区自滚动;
/// 为空时按内容自适应高度。
Future<void> showNoraSheet(
  BuildContext context, {
  String? title,
  double? heightFactor,
  required Widget child,
}) {
  final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
  final isDark = tokens.brightness == Brightness.dark;
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: isDark ? tokens.colors.surface : tokens.colors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (sheetContext) {
      final handle = Center(
        child: Container(
          width: 40,
          height: 4,
          decoration: BoxDecoration(
            color: tokens.colors.textSecondary.withValues(alpha: 0.35),
            borderRadius: BorderRadius.circular(2),
          ),
        ),
      );
      final titleWidgets = [
        if (title != null) ...[
          const SizedBox(height: 14),
          Text(
            title,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: tokens.colors.textPrimary,
            ),
          ),
          const SizedBox(height: 6),
        ] else
          const SizedBox(height: 12),
      ];
      if (heightFactor != null) {
        return SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
            child: SizedBox(
              height: MediaQuery.sizeOf(sheetContext).height * heightFactor,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [handle, ...titleWidgets, Expanded(child: child)],
              ),
            ),
          ),
        );
      }
      return SafeArea(
        top: false,
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [handle, ...titleWidgets, child],
            ),
          ),
        ),
      );
    },
  );
}
