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
    Widget render(ImageProvider provider, Widget fallback, {Widget? loading}) =>
        _GaplessImage(
          provider: provider,
          fallback: fallback,
          loading: loading,
          width: width,
          height: height,
          fit: fit,
          alignment: alignment,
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

/// 配合 `Image(gaplessPlayback: true)` 保持已解码帧：
/// 当 `TickerMode` 恢复或 `ImageStream` 重新解析时，`Image` 会把 `frame` 重置为 `null`，
/// 但底层 `RawImage` 仍持有上一帧的 `ImageInfo`；此处在曾出过帧后继续返回 `child`，
/// 避免切 Tab 或更新图片源时闪回占位图/骨架屏。
class _GaplessImage extends StatefulWidget {
  const _GaplessImage({
    required this.provider,
    required this.fallback,
    this.loading,
    this.width,
    this.height,
    required this.fit,
    required this.alignment,
  });

  final ImageProvider provider;
  final Widget fallback;
  final Widget? loading;
  final double? width;
  final double? height;
  final BoxFit fit;
  final AlignmentGeometry alignment;

  @override
  State<_GaplessImage> createState() => _GaplessImageState();
}

class _GaplessImageState extends State<_GaplessImage> {
  bool _hasRenderedFrame = false;

  @override
  Widget build(BuildContext context) {
    return Image(
      image: widget.provider,
      width: widget.width,
      height: widget.height,
      fit: widget.fit,
      alignment: widget.alignment,
      gaplessPlayback: true,
      filterQuality: FilterQuality.medium,
      frameBuilder: (_, child, frame, synchronous) {
        if (frame != null || synchronous) {
          _hasRenderedFrame = true;
          return child;
        }
        if (_hasRenderedFrame) return child;
        return widget.loading ?? widget.fallback;
      },
      errorBuilder: (_, _, _) => widget.fallback,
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
