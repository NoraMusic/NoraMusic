import 'package:flutter/material.dart';
import 'package:noramusic/designsystem/nora_theme.dart';

class CoverImage extends StatelessWidget {
  const CoverImage({
    super.key,
    required this.semanticLabel,
    required this.size,
    this.image,
    this.placeholder,
  });

  final String semanticLabel;
  final double size;
  final ImageProvider? image;
  final Widget? placeholder;

  @override
  Widget build(BuildContext context) {
    final colors = NoraThemeExtension.of(context);
    final fallback = Center(
      child:
          placeholder ??
          Icon(
            Icons.music_note,
            color: colors.textSecondary,
            size: size * 0.38,
          ),
    );
    return Semantics(
      label: semanticLabel,
      image: true,
      child: ExcludeSemantics(
        child: SizedBox.square(
          dimension: size,
          child: ClipRRect(
            borderRadius: NoraRadii.small,
            child: ColoredBox(
              color: colors.surfaceVariant,
              child: image == null
                  ? fallback
                  : Image(
                      image: image!,
                      width: size,
                      height: size,
                      fit: BoxFit.cover,
                      frameBuilder:
                          (context, child, frame, loadedSynchronously) =>
                              frame != null || loadedSynchronously
                              ? child
                              : fallback,
                      errorBuilder: (context, error, stack) => fallback,
                    ),
            ),
          ),
        ),
      ),
    );
  }
}
