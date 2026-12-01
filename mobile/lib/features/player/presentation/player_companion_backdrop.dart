import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:liquid_glass_easy/liquid_glass_easy.dart';
import 'package:noramusic/designsystem/ambient_blobs.dart';
import 'package:noramusic/designsystem/animations/nora_motion.dart';
import 'package:noramusic/designsystem/glass/nora_liquid_glass.dart';
import 'package:noramusic/features/player/presentation/player_artwork.dart';
import 'package:noramusic/features/player/presentation/player_backdrop.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';
import 'package:noramusic/theme/tokens/player_scene_tokens.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// 播放器伴生页（当前歌曲音效 / 驾驶模式 / 歌曲信息）的动态封面流光背景。
///
/// 复用当前曲目（或传入的指定曲目）封面取色与高斯模糊背景舞台，
/// 让前景真液态玻璃面板具备清晰的色彩透射与折射层次。
class PlayerCompanionBackdrop extends ConsumerWidget {
  const PlayerCompanionBackdrop({
    super.key,
    required this.child,
    this.overrideImage,
    this.overrideGradientColors,
  });

  final Widget child;
  final ImageProvider? overrideImage;
  final List<Color>? overrideGradientColors;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = NoraTokens.of(context);
    final isDark = tokens.brightness == Brightness.dark;
    final state = ref.watch(
      playerProvider.select(
        (state) => (
          catalogTrack: state.catalogTrack,
          resourceTrack: state.resourceTrack,
          currentTrack: state.currentTrack,
          isPlaying: state.isPlaying,
        ),
      ),
    );
    final artwork = playerArtwork(
      ref,
      original: state.catalogTrack,
      resource: state.resourceTrack,
    );
    final coverImage = overrideImage ?? artwork.image;
    final fallbackGradient =
        overrideGradientColors ??
        state.currentTrack?.coverGradient ??
        [tokens.colors.accent, tokens.colors.accentPress];
    final palette = playerPalette(ref, coverImage, fallbackGradient);
    final vibrant = vibrantPlayerPalette(
      palette,
      tokens.colors.accent,
      isDark: isDark,
    );

    final hasThemeImage = tokens.backgroundImage != null;
    final spec = hasThemeImage
        ? PlayerBackgroundSpec(
            mode: PlayerBackgroundMode.image,
            backgroundImage: tokens.backgroundImage,
            imageBlur: math.max(tokens.backgroundImageBlur, 24.0),
          )
        : coverImage != null
        ? const PlayerBackgroundSpec(
            mode: PlayerBackgroundMode.coverBlur,
          )
        : PlayerBackgroundSpec(
            mode: PlayerBackgroundMode.coverGradient,
            flow: true,
            colors: [for (final color in vibrant) color.toARGB32()],
          );

    final baseColor = isDark
        ? Color(tokens.player.darkBackgroundBase)
        : tokens.colors.canvas;
    final overlay = RadialGradient(
      center: const Alignment(0, -0.22),
      radius: 1.32,
      stops: const [0.0, 0.56, 1.0],
      colors: isDark
          ? [
              Color.lerp(
                baseColor,
                vibrant.first,
                0.42,
              )!.withValues(alpha: 0.64),
              baseColor.withValues(alpha: 0.74),
              baseColor.withValues(alpha: 0.82),
            ]
          : [
              Color.lerp(
                baseColor,
                vibrant.first,
                0.38,
              )!.withValues(alpha: 0.56),
              baseColor.withValues(alpha: 0.68),
              baseColor.withValues(alpha: 0.76),
            ],
    );

    return ColoredBox(
      color: baseColor,
      child: Stack(
        fit: StackFit.expand,
        children: [
          PlayerBackdrop(
            spec: spec,
            colors: vibrant,
            overlay: overlay,
            blur: 36.0,
            imageOpacity: tokens.backgroundImageOpacity,
            image: coverImage,
            fallbackImage: artwork.fallback,
            animate: state.isPlaying,
          ),
          AmbientBlobs(
            opacityScale: isDark ? 0.36 : 0.44,
            animate: state.isPlaying && noraAllowsMotion(context, ref),
          ),
          ScrollConfiguration(
            behavior: ScrollConfiguration.of(context).copyWith(overscroll: false),
            child: LiquidGlassBatch(
              enabled: NoraGlassEffectsScope.enabledOf(context),
              child: child,
            ),
          ),
        ],
      ),
    );
  }
}

/// 播放器伴生页专用的真液态玻璃卡片/胶囊，开启实时折射、模糊与双径向珠光微晕。
class PlayerGlassPanel extends StatelessWidget {
  const PlayerGlassPanel({
    super.key,
    required this.child,
    this.padding,
    this.margin,
    this.borderRadius,
    this.border,
    this.tint,
    this.isPill = false,
    this.floatingShadow = false,
    this.width,
    this.height,
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final BorderRadius? borderRadius;
  final BoxBorder? border;
  final Color? tint;
  final bool isPill;
  final bool floatingShadow;
  final double? width;
  final double? height;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraTokens.of(context);
    final isDark = tokens.brightness == Brightness.dark;
    final accent = tokens.colors.accent;
    final shifted = HSLColor.fromColor(accent)
        .withHue((HSLColor.fromColor(accent).hue + 28) % 360)
        .toColor();
    final effectiveRadius = isPill
        ? tokens.shape.rPill
        : (borderRadius ?? BorderRadius.circular(22));
    final effectiveTint =
        tint ?? (isDark ? const Color(0x66161A26) : const Color(0x5EFFFFFF));

    final content = Stack(
      fit: StackFit.passthrough,
      children: [
        Positioned.fill(
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: const Alignment(0.85, -0.85),
                  radius: 1.15,
                  colors: [
                    accent.withValues(alpha: isDark ? 0.10 : 0.07),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),
        ),
        Positioned.fill(
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: const Alignment(-0.85, 0.80),
                  radius: 1.25,
                  colors: [
                    shifted.withValues(alpha: isDark ? 0.08 : 0.055),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),
        ),
        if (padding != null) Padding(padding: padding!, child: child) else child,
      ],
    );

    final surface = NoraLiquidGlassSurface(
      intensity: GlassIntensity.medium,
      borderRadius: effectiveRadius,
      isPill: isPill,
      margin: margin,
      border: border,
      padding: EdgeInsets.zero,
      tint: effectiveTint,
      lite: false,
      enableBlur: true,
      refractionBoost: 0.02,
      floatingShadow: floatingShadow,
      interactiveTouch: onTap != null,
      width: width,
      height: height,
      child: content,
    );

    if (onTap != null) {
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: surface,
      );
    }
    return surface;
  }
}
