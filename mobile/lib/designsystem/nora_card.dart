import 'package:flutter/material.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// 标准页面卡片组件，完全从主题系统读取样式参数。
///
/// 提供统一的卡片外观，支持自定义内边距、圆角和点击事件。
/// 所有视觉参数从 [NoraThemeTokens] 读取，确保主题一致性。
///
/// 使用示例：
/// ```dart
/// NoraCard(
///   child: Column(
///     children: [...],
///   ),
/// )
/// ```
class NoraCard extends StatelessWidget {
  const NoraCard({
    super.key,
    required this.child,
    this.padding,
    this.margin,
    this.onTap,
    this.color,
  });

  final Widget child;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final VoidCallback? onTap;

  /// 自定义背景色，null 则使用 tokens.colors.surface
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraThemeTokens.of(context);
    final cardTokens = tokens.components.card;

    final effectivePadding = padding ?? EdgeInsets.all(cardTokens.padding);
    final effectiveColor = color ?? tokens.colors.surface;

    Widget content = Container(
      margin: margin,
      padding: effectivePadding,
      decoration: BoxDecoration(
        color: effectiveColor,
        borderRadius: BorderRadius.circular(cardTokens.radius),
        border: Border.all(
          color: tokens.colors.hairline,
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: tokens.colors.shadow,
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: child,
    );

    if (onTap != null) {
      content = InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(cardTokens.radius),
        child: content,
      );
    }

    return content;
  }
}
