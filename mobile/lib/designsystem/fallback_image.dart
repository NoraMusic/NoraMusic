import 'package:flutter/material.dart';

/// Keep the original artwork visible until its replacement has decoded.
class FallbackImage extends StatelessWidget {
  const FallbackImage({
    super.key,
    this.image,
    this.fallbackImage,
    required this.placeholder,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
  });

  final ImageProvider? image;
  final ImageProvider? fallbackImage;
  final Widget placeholder;
  final double? width;
  final double? height;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) {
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
