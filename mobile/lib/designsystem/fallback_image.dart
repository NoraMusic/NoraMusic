import 'package:flutter/material.dart';

/// 在替换图片解码完成前保持原图可见，避免切图时闪白。
class FallbackImage extends StatelessWidget {
  /// 创建带兜底链的图片组件。
  const FallbackImage({
    super.key,
    this.image,
    this.fallbackImage,
    required this.placeholder,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
  });

  /// 主图数据源，为空时直接渲染兜底。
  final ImageProvider? image;
  /// 主图失效或解码中时展示的兜底图。
  final ImageProvider? fallbackImage;
  /// 无图可用时的占位组件。
  final Widget placeholder;
  /// 渲染宽度。
  final double? width;
  /// 渲染高度。
  final double? height;
  /// 图片裁剪方式。
  final BoxFit fit;

  /// 渲染"主图→兜底图→占位"回退链，解码未完成时先显示下一级。
  @override
  Widget build(BuildContext context) {
    // 渲染单张图片；帧未产出或加载失败时回退到给定兜底。
    Widget render(ImageProvider provider, Widget fallback) => Image(
      key: ValueKey(provider),
      image: provider,
      width: width,
      height: height,
      fit: fit,
      frameBuilder: (_, child, frame, synchronous) =>
          frame != null || synchronous ? child : fallback,
      errorBuilder: (_, _, _) => fallback,
    );
    final fallback = fallbackImage != null && fallbackImage != image
        ? render(fallbackImage!, placeholder)
        : placeholder;
    return image == null ? fallback : render(image!, fallback);
  }
}
