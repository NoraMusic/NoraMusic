import 'dart:io';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:noramusic/designsystem/fallback_image.dart';
import 'package:noramusic/theme/tokens/player_scene_tokens.dart';

/// 播放页与歌词页共用的背景层,按 [PlayerBackgroundSpec.mode] 渲染。
///
/// [colors] 是封面取色(取色失败时由调用方回退到曲目的占位渐变);
/// [overlay] 是叠在最上面的遮罩渐变(线性/径向由调用方决定),两个页面
/// 各自用自己的 token 决定。
class PlayerBackdrop extends StatelessWidget {
  const PlayerBackdrop({
    super.key,
    required this.spec,
    required this.colors,
    required this.overlay,
    required this.blur,
    this.image,
    this.fallbackImage,
    this.animate = true,
    this.imageOpacity = 1,
  });

  final PlayerBackgroundSpec spec;
  final List<Color> colors;
  final Gradient overlay;
  final double blur;
  final ImageProvider? image;
  final ImageProvider? fallbackImage;

  /// 是否允许漂移动画。暂停播放或系统关闭动画时为 false。
  final bool animate;

  /// 主题/个性化背景图的不透明度;封面背景模式不受此值影响。
  final double imageOpacity;

  @override
  Widget build(BuildContext context) {
    final gradient = _SoftGradient(colors: colors);
    final themeColors = spec.colors.map(Color.new).toList();
    final Widget base = switch (spec.mode) {
      PlayerBackgroundMode.coverBlur => ImageFiltered(
        imageFilter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
        child: FallbackImage(
          image: image,
          fallbackImage: fallbackImage,
          placeholder: gradient,
        ),
      ),
      PlayerBackgroundMode.coverFocus => _FocusCover(
        image: image,
        fallbackImage: fallbackImage,
        placeholder: gradient,
        blur: blur,
      ),
      PlayerBackgroundMode.coverOnly => FallbackImage(
        image: image,
        fallbackImage: fallbackImage,
        placeholder: gradient,
      ),
      PlayerBackgroundMode.coverGradient => _FlowGradient(
        colors: colors,
        flow: spec.flow,
        period: Duration(milliseconds: spec.flowDuration),
        animate: animate,
      ),
      PlayerBackgroundMode.themeGradient => _FlowGradient(
        colors: themeColors.isEmpty ? colors : themeColors,
        flow: spec.flow,
        period: Duration(milliseconds: spec.flowDuration),
        animate: animate,
      ),
      PlayerBackgroundMode.image => _ThemeImage(
        path: spec.backgroundImage,
        blur: spec.imageBlur,
        opacity: imageOpacity,
        placeholder: gradient,
      ),
      PlayerBackgroundMode.solid => ColoredBox(
        color: themeColors.isNotEmpty
            ? themeColors.first
            : Color.lerp(colors.first, Colors.white, 0.82)!,
      ),
    };
    return RepaintBoundary(
      child: Stack(
        fit: StackFit.expand,
        children: [
          base,
          DecoratedBox(
            decoration: BoxDecoration(gradient: overlay),
          ),
        ],
      ),
    );
  }
}

class _SoftGradient extends StatelessWidget {
  const _SoftGradient({required this.colors});

  final List<Color> colors;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: colors.length < 2 ? [colors.first, colors.first] : colors,
      ),
    ),
  );
}

/// 封面中心清晰、向边缘渐隐模糊的背景(类 Apple Music 全屏播放页)。
///
/// 底层是略微放大的高斯模糊封面(放大避免模糊后边缘露出底色),上层按宽度
/// 完整铺一张清晰方形封面(fitWidth 不裁切),渐隐遮罩直接套在封面方块上,
/// 让它的上下边缘柔和融进底层。[blur] 控制边缘模糊强度,
/// 取播放页的 `backgroundBlurIntensity`。
class _FocusCover extends StatelessWidget {
  const _FocusCover({
    required this.image,
    required this.fallbackImage,
    required this.placeholder,
    required this.blur,
  });

  final ImageProvider? image;
  final ImageProvider? fallbackImage;
  final Widget placeholder;
  final double blur;

  @override
  Widget build(BuildContext context) {
    Widget cover({BoxFit fit = BoxFit.cover}) => FallbackImage(
      image: image,
      fallbackImage: fallbackImage,
      placeholder: placeholder,
      fit: fit,
    );
    return Stack(
      fit: StackFit.expand,
      children: [
        ImageFiltered(
          imageFilter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
          child: Transform.scale(scale: 1.25, child: cover()),
        ),
        // 遮罩挂在封面方块(而非全屏)上:渐隐带相对封面自身定位,
        // 封面边缘处不透明度恰好归零,与底层之间不会产生切割线。
        Align(
          child: AspectRatio(
            aspectRatio: 1,
            child: ShaderMask(
              blendMode: BlendMode.dstIn,
              shaderCallback: (rect) => const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Colors.transparent,
                  Colors.white,
                  Colors.white,
                  Colors.transparent,
                ],
                stops: [0.0, 0.18, 0.7, 1.0],
              ).createShader(rect),
              child: cover(fit: BoxFit.fitWidth),
            ),
          ),
        ),
      ],
    );
  }
}

/// 封面色组成的几团径向光斑;[flow] 为 true 时缓慢漂移。
class _FlowGradient extends StatefulWidget {
  const _FlowGradient({
    required this.colors,
    required this.flow,
    required this.period,
    required this.animate,
  });

  final List<Color> colors;
  final bool flow;
  final Duration period;
  final bool animate;

  @override
  State<_FlowGradient> createState() => _FlowGradientState();
}

class _FlowGradientState extends State<_FlowGradient>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: widget.period,
  );

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(_FlowGradient oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.period != widget.period) _controller.duration = widget.period;
    _sync();
  }

  void _sync() {
    final run = widget.flow && widget.animate;
    if (run && !_controller.isAnimating) {
      _controller.repeat();
    } else if (!run && _controller.isAnimating) {
      _controller.stop();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _FlowPainter(colors: widget.colors, progress: _controller),
    child: const SizedBox.expand(),
  );
}

class _FlowPainter extends CustomPainter {
  _FlowPainter({required this.colors, required this.progress})
    : super(repaint: progress);

  final List<Color> colors;
  final Animation<double> progress;

  // 每团光斑的基准位置(相对坐标)与漂移半径。
  static const _anchors = [
    (0.2, 0.18, 0.12),
    (0.85, 0.4, 0.1),
    (0.35, 0.85, 0.14),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final base = colors.first;
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = Color.lerp(base, Colors.black, 0.35)!,
    );
    final t = progress.value * 2 * math.pi;
    final radius = size.longestSide * 0.7;
    for (var i = 0; i < _anchors.length; i++) {
      final (x, y, drift) = _anchors[i];
      final phase = t + i * 2.1;
      final center = Offset(
        size.width * (x + drift * math.cos(phase)),
        size.height * (y + drift * math.sin(phase * 0.8)),
      );
      final color = colors[i % colors.length];
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..shader = RadialGradient(
            colors: [color.withValues(alpha: 0.85), color.withValues(alpha: 0)],
          ).createShader(Rect.fromCircle(center: center, radius: radius)),
      );
    }
  }

  @override
  bool shouldRepaint(_FlowPainter oldDelegate) => oldDelegate.colors != colors;
}

/// 主题包里的播放页背景图。安装后路径为 `file://` 绝对路径。
class _ThemeImage extends StatelessWidget {
  const _ThemeImage({
    required this.path,
    required this.blur,
    required this.opacity,
    required this.placeholder,
  });

  final String? path;
  final double blur;
  final double opacity;
  final Widget placeholder;

  @override
  Widget build(BuildContext context) {
    final value = path;
    if (value == null) return placeholder;
    final ImageProvider provider = value.startsWith('http://') ||
            value.startsWith('https://')
        ? NetworkImage(value)
        : value.startsWith('file://')
        ? FileImage(File(value.substring(7)))
        : AssetImage(value);
    final image = Image(
      image: provider,
      fit: BoxFit.cover,
      errorBuilder: (_, _, _) => placeholder,
    );
    final filtered = blur <= 0
        ? image
        : ImageFiltered(
            imageFilter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
            child: image,
          );
    return Opacity(opacity: opacity.clamp(0.0, 1.0), child: filtered);
  }
}
