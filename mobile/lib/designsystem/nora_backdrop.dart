import 'dart:io';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:liquid_glass_easy/liquid_glass_easy.dart';
import 'package:noramusic/designsystem/glass/nora_liquid_glass.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// 页面统一背景：主题底色与可选的主题壁纸。
class NoraPageBackdrop extends StatelessWidget {
  /// 创建页面统一背景。
  const NoraPageBackdrop({super.key, required this.child});

  /// 页面内容。
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraTokens.of(context);
    final backgroundImage = tokens.backgroundImage;

    return ColoredBox(
      color: tokens.colors.canvas,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (backgroundImage != null)
            _BackgroundImage(
              imageUrl: backgroundImage,
              opacity: tokens.backgroundImageOpacity,
              blur: tokens.backgroundImageBlur,
            ),
          ScrollConfiguration(
            behavior: ScrollConfiguration.of(context)
                .copyWith(overscroll: false),
            child: LiquidGlassBatch(
              enabled: NoraGlassEffectsScope.enabledOf(context),
              child: child,
            ),
          ),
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
