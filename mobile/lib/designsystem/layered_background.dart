import 'package:flutter/material.dart';
import 'dart:ui';

/// 多层背景组件
class LayeredBackground extends StatelessWidget {
  const LayeredBackground({
    super.key,
    required this.layers,
    this.scrollOffset = 0.0,
  });

  final List<BackgroundLayerWidget> layers;
  final double scrollOffset;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        for (final layer in layers)
          Transform.translate(
            offset: Offset(scrollOffset * layer.parallaxSpeed, 0),
            child: layer.blur > 0
                ? ImageFiltered(
                    imageFilter: ImageFilter.blur(
                      sigmaX: layer.blur,
                      sigmaY: layer.blur,
                    ),
                    child: _buildLayerImage(layer),
                  )
                : _buildLayerImage(layer),
          ),
      ],
    );
  }

  Widget _buildLayerImage(BackgroundLayerWidget layer) {
    return Opacity(
      opacity: layer.opacity,
      child: Image(
        image: layer.imageProvider,
        fit: BoxFit.cover,
        errorBuilder: (context, error, stackTrace) {
          return Container(color: Colors.transparent);
        },
      ),
    );
  }
}

/// 背景图层组件
class BackgroundLayerWidget {
  const BackgroundLayerWidget({
    required this.imageProvider,
    this.parallaxSpeed = 1.0,
    this.opacity = 1.0,
    this.blur = 0.0,
  });

  final ImageProvider imageProvider;
  final double parallaxSpeed;
  final double opacity;
  final double blur;
}

/// 纹理叠加组件
class TextureOverlay extends StatelessWidget {
  const TextureOverlay({
    super.key,
    required this.imageProvider,
    this.opacity = 0.3,
    this.blendMode = BlendMode.overlay,
  });

  final ImageProvider imageProvider;
  final double opacity;
  final BlendMode blendMode;

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: Opacity(
        opacity: opacity,
        child: Image(
          image: imageProvider,
          fit: BoxFit.cover,
          color: Colors.white,
          colorBlendMode: blendMode,
          errorBuilder: (context, error, stackTrace) {
            return const SizedBox.shrink();
          },
        ),
      ),
    );
  }
}
