import 'package:flutter/material.dart';
import 'package:noramusic/designsystem/ambient_blobs.dart';
import 'package:noramusic/designsystem/nora_theme.dart';

/// 页面统一背景:近中性线性渐变底 + 蓝/青氛围光斑(对齐原型 ambient 层)。
/// 替代各页散写的 Container + LinearGradient(backgroundGradient)。
class NoraPageBackdrop extends StatelessWidget {
  const NoraPageBackdrop({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    return ColoredBox(
      color: ext.backgroundGradient.first,
      child: Stack(
        fit: StackFit.expand,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: ext.backgroundGradient,
              ),
            ),
          ),
          const AmbientBlobs(),
          child,
        ],
      ),
    );
  }
}
