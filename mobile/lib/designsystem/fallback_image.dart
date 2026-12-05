import 'package:flutter/material.dart';
import 'package:noramusic/designsystem/skeleton/skeleton_shimmer.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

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
    this.alignment = Alignment.center,
    this.shimmerWhileLoading = false,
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

  /// 图片在容器内的对齐方式。
  final AlignmentGeometry alignment;

  /// 远程主图等待首帧期间，在还没有可展示图片时显示骨架。
  final bool shimmerWhileLoading;

  /// 渲染"主图→兜底图→占位"回退链，解码未完成时先显示下一级。
  @override
  Widget build(BuildContext context) {
    // 渲染单张图片；帧未产出或加载失败时回退到给定兜底。
    Widget render(ImageProvider provider, Widget fallback, {Widget? loading}) =>
        Image(
          key: ValueKey(provider),
          image: provider,
          width: width,
          height: height,
          fit: fit,
          alignment: alignment,
          filterQuality: FilterQuality.medium,
          frameBuilder: (_, child, frame, synchronous) =>
              frame != null || synchronous ? child : loading ?? fallback,
          errorBuilder: (_, _, _) => fallback,
        );
    final alternate = fallbackImage != image ? fallbackImage : null;
    final fallback = alternate != null
        ? render(alternate, placeholder)
        : placeholder;
    if (image == null) return fallback;
    final pending = shimmerWhileLoading
        ? _ImageLoadingSkeleton(width: width, height: height)
        : null;
    return render(
      image!,
      fallback,
      loading: pending != null && alternate != null
          ? render(alternate, pending)
          : pending,
    );
  }
}

class _ImageLoadingSkeleton extends StatelessWidget {
  const _ImageLoadingSkeleton({this.width, this.height});

  final double? width;
  final double? height;

  @override
  Widget build(BuildContext context) {
    final size = NoraThemeTokens.of(context).heights.rowCompact;
    return NoraSkeletonGroup(
      label: null,
      child: LayoutBuilder(
        builder: (context, constraints) => NoraSkeletonBox(
          width: width?.isFinite == true
              ? width
              : constraints.hasBoundedWidth
              ? constraints.maxWidth
              : size,
          height: height?.isFinite == true
              ? height
              : constraints.hasBoundedHeight
              ? constraints.maxHeight
              : size,
          borderRadius: BorderRadius.zero,
        ),
      ),
    );
  }
}
