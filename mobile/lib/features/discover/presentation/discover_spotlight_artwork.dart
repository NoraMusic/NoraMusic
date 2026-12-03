import 'dart:math' as math;
import 'dart:ui' show ImageFilter, TileMode;

import 'package:flutter/material.dart';
import 'package:noramusic/designsystem/cover_image.dart';
import 'package:noramusic/designsystem/fallback_image.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// 精选歌单使用同一封面作为氛围背景和右侧独立封面。
class DiscoverSpotlightArtwork extends StatelessWidget {
  const DiscoverSpotlightArtwork({
    super.key,
    required this.image,
    required this.padding,
    required this.leading,
    this.onTap,
  });

  static const preferredCoverSize = 112.0;

  final ImageProvider? image;
  final EdgeInsetsGeometry padding;
  final Widget leading;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraThemeTokens.of(context);
    final content = Padding(
      padding: padding,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final coverSize = math.min(
            preferredCoverSize,
            constraints.maxWidth * 0.4,
          );
          final radius = BorderRadius.circular(
            tokens.shape.sm + tokens.space.xxs,
          );
          return Row(
            spacing: tokens.space.lg,
            children: [
              Expanded(child: leading),
              ExcludeSemantics(
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: radius,
                    boxShadow: tokens.elevation.raised,
                  ),
                  foregroundDecoration: BoxDecoration(
                    borderRadius: radius,
                    border: Border.all(
                      color: tokens.colors.textOnAccent.withValues(alpha: 0.18),
                    ),
                  ),
                  child: CoverImage(
                    semanticLabel: '',
                    size: coverSize,
                    image: image,
                    borderRadius: radius,
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
    return Stack(
      fit: StackFit.expand,
      children: [
        IgnorePointer(
          child: ExcludeSemantics(
            child: RepaintBoundary(child: _SpotlightBackdrop(image: image)),
          ),
        ),
        if (onTap == null)
          content
        else
          Semantics(
            container: true,
            button: true,
            child: Material(
              type: MaterialType.transparency,
              child: InkWell(onTap: onTap, child: content),
            ),
          ),
      ],
    );
  }
}

class _SpotlightBackdrop extends StatelessWidget {
  const _SpotlightBackdrop({required this.image});

  final ImageProvider? image;

  static const _saturation = 1.4;
  static const _brightness = 0.62;
  static const _saturated = _saturation * _brightness;
  static const _red = 0.213 * (1 - _saturation) * _brightness;
  static const _green = 0.715 * (1 - _saturation) * _brightness;
  static const _blue = 0.072 * (1 - _saturation) * _brightness;

  // 增强饱和度并压低亮度，保留透明封面的透明通道。
  static const _colorFilter = ColorFilter.matrix([
    _red + _saturated, _green, _blue, 0, 0, // R
    _red, _green + _saturated, _blue, 0, 0, // G
    _red, _green, _blue + _saturated, 0, 0, // B
    0, 0, 0, 1, 0, // A
  ]);
  static final _blur = ImageFilter.blur(
    sigmaX: 28,
    sigmaY: 28,
    tileMode: TileMode.clamp,
  );

  @override
  Widget build(BuildContext context) {
    final colors = NoraThemeTokens.of(context).colors;
    final dark = colors.scrim.withValues(alpha: 1);
    return ClipRect(
      child: Stack(
        fit: StackFit.expand,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: AlignmentDirectional.topStart,
                end: AlignmentDirectional.bottomEnd,
                colors: [
                  Color.lerp(dark, colors.accent, 0.44)!,
                  Color.lerp(dark, colors.textSecondary, 0.40)!,
                ],
              ),
            ),
          ),
          if (image != null)
            ImageFiltered(
              imageFilter: _blur,
              child: ColorFiltered(
                colorFilter: _colorFilter,
                child: Transform.scale(
                  scale: 1.25,
                  child: FallbackImage(
                    image: image,
                    placeholder: const SizedBox.shrink(),
                  ),
                ),
              ),
            ),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: AlignmentDirectional.centerStart,
                end: AlignmentDirectional.centerEnd,
                colors: [
                  dark.withValues(alpha: 0.45),
                  dark.withValues(alpha: 0.18),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
