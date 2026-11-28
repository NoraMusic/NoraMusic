import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// 将透明标题栏固定在内容上方，整页共用背景。
class NoraFixedHeaderLayout extends StatelessWidget {
  const NoraFixedHeaderLayout({
    super.key,
    required this.header,
    required this.body,
    this.headerPadding = const EdgeInsets.fromLTRB(18, 8, 18, 0),
  });

  final Widget header;
  final Widget body;
  final EdgeInsetsGeometry headerPadding;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraTokens.of(context);
    final isDark = tokens.brightness == Brightness.dark;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarBrightness: tokens.brightness,
        statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
        systemStatusBarContrastEnforced: false,
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarContrastEnforced: false,
      ),
      child: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Padding(padding: headerPadding, child: header),
            Expanded(child: body),
          ],
        ),
      ),
    );
  }
}
