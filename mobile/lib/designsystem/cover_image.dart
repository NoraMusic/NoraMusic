import 'package:flutter/material.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';
import 'package:noramusic/designsystem/fallback_image.dart';

class CoverImage extends StatelessWidget {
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
  });

  final String semanticLabel;
  final double size;
  final ImageProvider? image;
  final ImageProvider? fallbackImage;
  final Widget? placeholder;
  final List<Color>? gradientColors;
  final String? title;
  final BorderRadius? borderRadius;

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
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _GradientPlaceholder extends StatelessWidget {
  const _GradientPlaceholder({
    required this.size,
    required this.colors,
    required this.title,
  });

  final double size;
  final List<Color> colors;
  final String title;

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
