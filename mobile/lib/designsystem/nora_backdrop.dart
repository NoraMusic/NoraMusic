import 'dart:io';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:liquid_glass_easy/liquid_glass_easy.dart';
import 'package:noramusic/designsystem/ambient_blobs.dart';
import 'package:noramusic/designsystem/animations/nora_motion.dart';
import 'package:noramusic/designsystem/glass/nora_liquid_glass.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// 外层路由遮住嵌套导航器时，暂停其中页面的氛围光斑。
class NoraAmbientMotionScope extends InheritedWidget {
  const NoraAmbientMotionScope({
    super.key,
    required this.enabled,
    required super.child,
  });

  final bool enabled;

  static bool enabledOf(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<NoraAmbientMotionScope>()
          ?.enabled ??
      true;

  @override
  bool updateShouldNotify(NoraAmbientMotionScope oldWidget) =>
      enabled != oldWidget.enabled;
}

/// 页面统一背景：主题底色、可选背景图片，以及默认开启的径向渐变和氛围光斑。
/// 替代各页散写的 Container + LinearGradient(backgroundGradient)。
class NoraPageBackdrop extends StatelessWidget {
  /// 创建页面统一背景。
  const NoraPageBackdrop({
    super.key,
    required this.child,
    this.showGlow = true,
  });

  /// 页面内容。
  final Widget child;

  /// 是否叠加径向渐变和氛围光斑。
  final bool showGlow;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraTokens.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final canvas = tokens.colors.canvas;

    return ColoredBox(
      color: canvas,
      child: Stack(
        fit: StackFit.expand,
        children: [
          // 柔和径向渐变从顶部中心扩散，为液态玻璃提供透射层次
          if (showGlow)
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: Alignment.topCenter,
                  radius: 1.45,
                  colors: [
                    canvas,
                    isDark
                        ? Color.lerp(canvas, tokens.colors.surface, 0.35)!
                        : Color.lerp(
                            canvas,
                            tokens.colors.surfaceVariant,
                            0.45,
                          )!,
                  ],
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
          // 氛围光斑：无壁纸纯色主题提高光斑透明度，直接传给 AmbientBlobs 避免全屏 Opacity SaveLayer
          if (showGlow)
            Consumer(
              builder: (context, ref, _) => AmbientBlobs(
                animate:
                    NoraAmbientMotionScope.enabledOf(context) &&
                    noraAllowsMotion(context, ref) &&
                    ref.watch(
                      playerProvider.select((state) => state.isPlaying),
                    ),
                opacityScale: tokens.backgroundImage == null
                    ? (isDark ? 0.48 : 0.58)
                    : (isDark ? 0.18 : 0.22),
              ),
            ),
          ScrollConfiguration(
            behavior: ScrollConfiguration.of(context).copyWith(overscroll: false),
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
