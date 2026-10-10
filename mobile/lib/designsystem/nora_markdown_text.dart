import 'package:flutter/material.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// 轻量 Markdown 文本渲染
///
/// 面向 LLM/用户生成的短文本，只支持行内语法：
/// `**加粗**`、`*斜体*`、`` `行内代码` ``、`~~删除线~~`
///
/// 不支持块级语法（标题、列表、表格等）；未闭合的标记按原文显示。
/// 所有需要展示模型输出文本的位置统一使用该组件。
class NoraMarkdownText extends StatelessWidget {
  /// 创建轻量 Markdown 文本。
  const NoraMarkdownText(
    this.text, {
    super.key,
    this.style,
    this.maxLines,
    this.overflow,
    this.textAlign,
  });

  /// 待渲染的原始文本。
  final String text;
  /// 基础文字样式，缺省继承 DefaultTextStyle。
  final TextStyle? style;
  /// 最大行数。
  final int? maxLines;
  /// 溢出处理方式。
  final TextOverflow? overflow;
  /// 对齐方式。
  final TextAlign? textAlign;

  // 顺序敏感：** 必须先于 * 匹配
  static final _pattern = RegExp(
    r'(\*\*.+?\*\*|\*[^*\n]+?\*|`[^`\n]+?`|~~.+?~~)',
  );

  /// 将行内 Markdown 语法解析为富文本 span 列表。
  static List<InlineSpan> parse(String text, TextStyle base, NoraTokens tokens) {
    final spans = <InlineSpan>[];
    var cursor = 0;
    for (final match in _pattern.allMatches(text)) {
      if (match.start > cursor) {
        spans.add(TextSpan(text: text.substring(cursor, match.start)));
      }
      final raw = match.group(0)!;
      if (raw.startsWith('**')) {
        spans.add(TextSpan(
          text: raw.substring(2, raw.length - 2),
          style: base.copyWith(fontWeight: FontWeight.w700),
        ));
      } else if (raw.startsWith('~~')) {
        spans.add(TextSpan(
          text: raw.substring(2, raw.length - 2),
          style: base.copyWith(decoration: TextDecoration.lineThrough),
        ));
      } else if (raw.startsWith('`')) {
        spans.add(TextSpan(
          text: raw.substring(1, raw.length - 1),
          style: base.copyWith(
            fontFamily: 'monospace',
            fontSize: (base.fontSize ?? 14) - 1,
            color: tokens.colors.accent,
          ),
        ));
      } else {
        spans.add(TextSpan(
          text: raw.substring(1, raw.length - 1),
          style: base.copyWith(fontStyle: FontStyle.italic),
        ));
      }
      cursor = match.end;
    }
    if (cursor < text.length) {
      spans.add(TextSpan(text: text.substring(cursor)));
    }
    return spans;
  }

  /// 用解析结果渲染富文本。
  @override
  Widget build(BuildContext context) {
    final tokens = NoraTokens.of(context);
    final base = style ?? DefaultTextStyle.of(context).style;
    return Text.rich(
      TextSpan(style: base, children: parse(text, base, tokens)),
      maxLines: maxLines,
      overflow: overflow,
      textAlign: textAlign,
    );
  }
}
