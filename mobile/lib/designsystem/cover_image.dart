import 'package:flutter/material.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';
import 'package:noramusic/designsystem/fallback_image.dart';

/// 通用封面图组件：固定方形尺寸 + 圆角裁剪，缺图时回退为渐变首字或音符占位。
class CoverImage extends StatelessWidget {
  /// 创建指定尺寸的封面图。
  const CoverImage({
    super.key,
    required this.semanticLabel,
    required this.size,
    this.image,
    this.fallbackImage,
    this.placeholder,
    this.gradientColors,
    this.title,
    this.borderRadius,
    this.shimmerWhileLoading = false,
  });

  /// 无障碍朗读标签。
  final String semanticLabel;
  /// 封面边长（逻辑像素）。
  final double size;
  /// 主图数据源，可为空。
  final ImageProvider? image;
  /// 主图失效时展示的兜底图。
  final ImageProvider? fallbackImage;
  /// 自定义占位组件，优先于默认占位。
  final Widget? placeholder;
  /// 渐变占位使用的颜色列表。
  final List<Color>? gradientColors;
  /// 用于渐变占位取首字的标题。
  final String? title;

  /// 封面圆角，缺省使用 shape.sm 令牌。
  final BorderRadius? borderRadius;

  /// 远程主图尚无首帧时显示骨架，保留封面原有的失败占位。
  final bool shimmerWhileLoading;

  /// 组装语义包装、圆角裁剪与回退链。
  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final iconSize = size.isFinite ? size * 0.38 : 24.0;
    final fallback = Center(
      child:
          placeholder ??
          (gradientColors != null && title != null
              ? _GradientPlaceholder(
                  size: size,
                  colors: gradientColors!,
                  title: title!,
                )
              : Icon(
                  Icons.music_note,
                  color: tokens.colors.textSecondary,
                  size: iconSize,
                )),
    );
    return Semantics(
      label: semanticLabel,
      image: true,
      child: ExcludeSemantics(
        child: SizedBox.square(
          dimension: size,
          child: ClipRRect(
            borderRadius: borderRadius ?? BorderRadius.circular(tokens.shape.sm),
            child: ColoredBox(
              color: tokens.colors.surfaceVariant,
              child: FallbackImage(
                image: image,
                fallbackImage: fallbackImage,
                width: size,
                height: size,
                placeholder: fallback,
                shimmerWhileLoading: shimmerWhileLoading,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 以标题首字渲染的渐变占位。
class _GradientPlaceholder extends StatelessWidget {
  /// 创建渐变首字占位。
  const _GradientPlaceholder({
    required this.size,
    required this.colors,
    required this.title,
  });

  /// 占位边长。
  final double size;
  /// 渐变颜色列表。
  final List<Color> colors;
  /// 取首字用的标题。
  final String title;

  /// 渲染渐变底色与居中的白色首字。
  @override
  Widget build(BuildContext context) {
    final fontSize = size.isFinite ? size * 0.35 : 32.0;
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: colors,
        ),
      ),
      alignment: Alignment.center,
      child: Text(
        title.characters.isEmpty ? '?' : title.characters.first,
        style: TextStyle(
          fontSize: fontSize,
          fontWeight: FontWeight.w700,
          color: Colors.white,
          shadows: const [
            Shadow(
              color: Color(0x40000000),
              blurRadius: 4,
              offset: Offset(0, 1),
            ),
          ],
        ),
      ),
    );
  }
}
