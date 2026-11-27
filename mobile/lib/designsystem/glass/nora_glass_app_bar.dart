import 'dart:io' show Platform;
import 'dart:ui';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// 滚动感知液态玻璃顶栏容器（Apple iOS Scroll-Edge Frosted App Bar）：
/// - 静止在顶部（scrollOffset <= 0）时完全透明且不挂载 `BackdropFilter`，零空闲 GPU 开销
/// - 向下滚动时通过 `ValueNotifier<double>` 局部平滑过渡磨砂模糊、半透明底色与底部发丝线，
///   不触发整页 `setState` 重建
class NoraScrollGlassScope extends StatefulWidget {
  /// 创建带滚动感知液态玻璃顶栏的页面容器。
  const NoraScrollGlassScope({
    super.key,
    required this.header,
    required this.body,
    this.headerPadding = const EdgeInsets.fromLTRB(18, 8, 18, 0),
    this.fadeDistance = 24.0,
  });

  /// 固定在顶部的顶栏内容。
  final Widget header;

  /// 可滚动的页面主体（需包含垂直 Scrollable）。
  final Widget body;

  /// 顶栏内边距。
  final EdgeInsetsGeometry headerPadding;

  /// 从全透明过渡到完整磨砂材质所需的滚动距离（逻辑像素）。
  final double fadeDistance;

  @override
  State<NoraScrollGlassScope> createState() => _NoraScrollGlassScopeState();
}

class _NoraScrollGlassScopeState extends State<NoraScrollGlassScope> {
  final ValueNotifier<double> _fraction = ValueNotifier<double>(0.0);

  static final bool _isFlutterTest =
      !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');

  @override
  void dispose() {
    _fraction.dispose();
    super.dispose();
  }

  bool _onScrollNotification(ScrollNotification notification) {
    if (notification.depth != 0 || notification.metrics.axis != Axis.vertical) {
      return false;
    }
    final next = (notification.metrics.pixels / widget.fadeDistance)
        .clamp(0.0, 1.0)
        .toDouble();
    if ((next - _fraction.value).abs() > 0.01) {
      _fraction.value = next;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final tokens = NoraThemeTokens.of(context);
    final isDark = tokens.brightness == Brightness.dark;
    final topInset = MediaQuery.paddingOf(context).top;
    final effectiveHeaderPadding = widget.headerPadding.add(
      EdgeInsets.only(top: topInset),
    );

    return Column(
      children: [
        ValueListenableBuilder<double>(
          valueListenable: _fraction,
          builder: (context, fraction, child) {
            if (fraction <= 0.005) {
              return Padding(padding: effectiveHeaderPadding, child: child);
            }
            final tintColor = (isDark
                    ? const Color(0xFF141822)
                    : const Color(0xFFFFFFFF))
                .withValues(alpha: (isDark ? 0.62 : 0.72) * fraction);
            final borderColor = tokens.colors.hairline.withValues(
              alpha: tokens.colors.hairline.a * fraction,
            );
            final sigma = 16.0 * fraction;

            Widget bar = DecoratedBox(
              decoration: BoxDecoration(
                color: tintColor,
                border: Border(
                  bottom: BorderSide(color: borderColor, width: 0.6),
                ),
              ),
              child: Padding(padding: effectiveHeaderPadding, child: child),
            );

            if (!_isFlutterTest && sigma > 0.5) {
              bar = ClipRect(
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
                  child: bar,
                ),
              );
            }
            return bar;
          },
          child: widget.header,
        ),
        Expanded(
          child: NotificationListener<ScrollNotification>(
            onNotification: _onScrollNotification,
            child: widget.body,
          ),
        ),
      ],
    );
  }
}
