import 'dart:math' as math;
import 'dart:ui' show ImageFilter, TileMode;

import 'package:flutter/material.dart';
import 'package:noramusic/designsystem/cover_image.dart';
import 'package:noramusic/designsystem/fallback_image.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// 精选歌单浅色柔和氛围横卡：
/// 左侧固定 1:1 清晰方图（低清封面不拉伸、不裁切人像），
/// 背景用极淡的封面模糊光晕融入浅/深色表面，右侧内容区与封面上下对齐。
class DiscoverSpotlightArtwork extends StatelessWidget {
  const DiscoverSpotlightArtwork({
    super.key,
    required this.image,
    required this.padding,
    required this.trailing,
    this.parallaxOffset = 0.0,
    this.onTap,
  });

  static const preferredCoverSize = 104.0;

  final ImageProvider? image;
  final EdgeInsetsGeometry padding;
  final Widget trailing;
  final double parallaxOffset;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraThemeTokens.of(context);
    final disableMotion = MediaQuery.disableAnimationsOf(context);
    final effectiveParallax = disableMotion ? 0.0 : parallaxOffset;
    final coverRadius = BorderRadius.circular(
      tokens.shape.sm + tokens.space.xxs,
    );

    final content = Padding(
      padding: padding,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final coverSize = math.min(
            preferredCoverSize,
            math.min(constraints.maxHeight, constraints.maxWidth * 0.36),
          );
          final cover = DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: coverRadius,
              boxShadow: tokens.elevation.raised,
            ),
            child: DecoratedBox(
              position: DecorationPosition.foreground,
              decoration: BoxDecoration(
                borderRadius: coverRadius,
                border: Border.all(color: tokens.colors.hairline),
              ),
              child: CoverImage(
                semanticLabel: '',
                size: coverSize,
                image: image,
                borderRadius: coverRadius,
              ),
            ),
          );
          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: tokens.space.md + tokens.space.xxs,
            children: [
              Center(
                child: ExcludeSemantics(
                  child: effectiveParallax == 0.0
                      ? cover
                      : Transform.translate(
                          offset: Offset(effectiveParallax, 0),
                          child: cover,
                        ),
                ),
              ),
              Expanded(child: trailing),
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
            child: RepaintBoundary(
              child: _SoftAmbientBackdrop(image: image),
            ),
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

class _SoftAmbientBackdrop extends StatelessWidget {
  const _SoftAmbientBackdrop({required this.image});

  final ImageProvider? image;

  static final _blur = ImageFilter.blur(
    sigmaX: 34,
    sigmaY: 34,
    tileMode: TileMode.clamp,
  );

  @override
  Widget build(BuildContext context) {
    final tokens = NoraThemeTokens.of(context);
    final colors = tokens.colors;
    final dark = tokens.brightness == Brightness.dark;
    final surface = colors.surface;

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
                  Color.lerp(surface, colors.accent, dark ? 0.14 : 0.06)!,
                  surface,
                ],
              ),
            ),
          ),
          if (image != null)
            Opacity(
              opacity: dark ? 0.24 : 0.15,
              child: ImageFiltered(
                imageFilter: _blur,
                child: Transform.scale(
                  scale: 1.35,
                  child: FallbackImage(
                    image: image,
                    fit: BoxFit.cover,
                    placeholder: const SizedBox.shrink(),
                  ),
                ),
              ),
            ),
          // 从左到右轻柔过渡到纯表面色，保证右侧深/浅文字高对比度与清透感。
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: AlignmentDirectional.centerStart,
                end: AlignmentDirectional.centerEnd,
                colors: [
                  surface.withValues(alpha: dark ? 0.42 : 0.52),
                  surface.withValues(alpha: dark ? 0.72 : 0.86),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
