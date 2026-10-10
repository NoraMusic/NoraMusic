import 'dart:io';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:noramusic/designsystem/ambient_blobs.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// 页面统一背景:径向渐变底 + 可选背景图片 + 柔和氛围光斑(默认开启,低不透明度)。
/// 替代各页散写的 Container + LinearGradient(backgroundGradient)。
class NoraPageBackdrop extends StatelessWidget {
  /// 创建页面统一背景。
  const NoraPageBackdrop({super.key, required this.child});

  /// 页面内容。
  final Widget child;

  /// 叠放径向渐变底色、可选背景图与氛围光斑。
  @override
  Widget build(BuildContext context) {
    final tokens = NoraTokens.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    // 浅色模式:从 canvas 到略深的灰;深色模式:从深黑到略浅的黑
    final gradientColors = isDark
        ? [
            const Color(0xFF0A0A0A),
            const Color(0xFF1A1A1A),
          ]
        : [
            tokens.colors.canvas,
            Color.lerp(tokens.colors.canvas, Colors.black, 0.03)!,
          ];

    return ColoredBox(
      color: gradientColors.first,
      child: Stack(
        fit: StackFit.expand,
        children: [
          // 径向渐变从中心向边缘扩散,营造呼吸感
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: Alignment.topCenter,
                radius: 1.5,
                colors: gradientColors,
              ),
            ),
          ),
          // 背景图片层（如果主题指定了背景图片）
          if (tokens.backgroundImage != null)
            _BackgroundImage(
              imageUrl: tokens.backgroundImage!,
              opacity: tokens.backgroundImageOpacity,
              blur: tokens.backgroundImageBlur,
            ),
          // 氛围光斑默认开启,降低不透明度到 0.12
          Opacity(
            opacity: 0.12,
            child: const AmbientBlobs(),
          ),
          child,
        ],
      ),
    );
  }
}

/// 背景图片组件，支持网络图片、本地资源和模糊效果。
class _BackgroundImage extends StatelessWidget {
  /// 创建背景图层。
  const _BackgroundImage({
    required this.imageUrl,
    required this.opacity,
    required this.blur,
  });

  /// 图片地址（网络 URL、file:// 路径或资源名）。
  final String imageUrl;
  /// 图层不透明度。
  final double opacity;
  /// 模糊半径。
  final double blur;

  /// 按 URL 类型选择加载方式，并套用模糊与透明度。
  @override
  Widget build(BuildContext context) {
    Widget imageWidget;

    // 根据 URL 类型选择图片加载方式
    if (imageUrl.startsWith('http://') || imageUrl.startsWith('https://')) {
      // 网络图片
      imageWidget = Image.network(
        imageUrl,
        fit: BoxFit.cover,
        errorBuilder: (context, error, stackTrace) {
          debugPrint('Failed to load network image: $imageUrl, error: $error');
          return const SizedBox.shrink();
        },
      );
    } else if (imageUrl.startsWith('file://')) {
      // 本地文件系统图片（主题包中的图片）
      final filePath = imageUrl.substring(7); // 移除 'file://' 前缀
      imageWidget = Image.file(
        File(filePath),
        fit: BoxFit.cover,
        errorBuilder: (context, error, stackTrace) {
          debugPrint('Failed to load file image: $filePath, error: $error');
          return const SizedBox.shrink();
        },
      );
    } else if (imageUrl.startsWith('data:image')) {
      // Base64 图片（暂不支持，预留）
      imageWidget = const SizedBox.shrink();
    } else {
      // 本地资源（应用内 assets）
      imageWidget = Image.asset(
        imageUrl,
        fit: BoxFit.cover,
        errorBuilder: (context, error, stackTrace) {
          debugPrint('Failed to load asset image: $imageUrl, error: $error');
          return const SizedBox.shrink();
        },
      );
    }

    // 应用模糊效果
    if (blur > 0) {
      imageWidget = ImageFiltered(
        imageFilter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
        child: imageWidget,
      );
    }

    // 应用不透明度
    return Opacity(
      opacity: opacity.clamp(0.0, 1.0),
      child: imageWidget,
    );
  }
}
