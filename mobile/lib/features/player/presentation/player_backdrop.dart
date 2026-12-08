import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/designsystem/animations/nora_motion.dart';
import 'package:noramusic/designsystem/fallback_image.dart';
import 'package:noramusic/theme/tokens/player_scene_tokens.dart';

/// 提升封面取色在播放页/歌词页背景中的饱和度与明度层次，
/// 避免灰暗封面直接压出死板的“水泥灰”底色。
List<Color> vibrantPlayerPalette(
  List<Color> palette,
  Color accent, {
  required bool isDark,
}) {
  if (palette.isEmpty) return [accent, accent];
  return palette.map((c) {
    var hsl = HSLColor.fromColor(c);
    if (hsl.saturation < 0.14) {
      hsl = HSLColor.fromColor(Color.lerp(c, accent, 0.26)!);
    }
    final sat = (hsl.saturation * 1.32).clamp(0.20, 0.78);
    final light = isDark
        ? hsl.lightness.clamp(0.16, 0.42)
        : hsl.lightness.clamp(0.52, 0.80);
    return hsl.withSaturation(sat).withLightness(light).toColor();
  }).toList();
}

/// 播放页与歌词页共用的背景层,按 [PlayerBackgroundSpec.mode] 渲染。
///
/// [colors] 是封面取色(取色失败时由调用方回退到曲目的占位渐变);
/// [overlay] 是叠在最上面的遮罩渐变(线性/径向由调用方决定),两个页面
/// 各自用自己的 token 决定。
class PlayerBackdrop extends ConsumerWidget {
  /// 创建背景舞台;[spec] 决定渲染模式,[colors]/[blur]/[image] 等为该模式的参数。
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
    this.darkBackdrop,
  });

  /// 背景舞台配置(模式、主题色、流光与图片参数),来自主题 token。
  final PlayerBackgroundSpec spec;
  /// 封面取色结果,作为渐变/光斑的配色来源。
  final List<Color> colors;
  /// 压在背景最上层的遮罩渐变,保证前景文字可读。
  final Gradient overlay;
  /// 封面模糊模式的模糊强度。
  final double blur;
  /// 当前曲目封面图,供模糊/清晰类背景模式使用。
  final ImageProvider? image;
  /// 封面加载失败时的兜底图。
  final ImageProvider? fallbackImage;

  /// 是否允许漂移动画。暂停播放或系统关闭动画时为 false。
  final bool animate;

  /// 主题/个性化背景图的不透明度;封面背景模式不受此值影响。
  final double imageOpacity;

  /// 是否使用深色遮罩（用于 `foreground: light` 的浅色主题跳过浅色雾霾光晕）。
  final bool? darkBackdrop;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final effectiveDarkBackdrop = darkBackdrop ?? isDark;
    final gradient = _SoftGradient(colors: colors);
    final themeColors = spec.colors.map(Color.new).toList();
    final staticBackground = switch (spec.mode) {
      PlayerBackgroundMode.coverBlur => true,
      PlayerBackgroundMode.coverGradient ||
      PlayerBackgroundMode.themeGradient => !spec.flow,
      _ => false,
    };
    final rasterize = theme.platform == TargetPlatform.iOS && staticBackground;
    final Widget base = switch (spec.mode) {
      PlayerBackgroundMode.coverBlur => _blurredCover(
        gradient,
        rasterize: rasterize,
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
        animate: animate && spec.flow && noraAllowsMotion(context, ref),
        isDark: isDark,
      ),
      PlayerBackgroundMode.themeGradient => _FlowGradient(
        colors: themeColors.isEmpty ? colors : themeColors,
        flow: spec.flow,
        period: Duration(milliseconds: spec.flowDuration),
        animate: animate && spec.flow && noraAllowsMotion(context, ref),
        isDark: isDark,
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
    final backdrop = Stack(
      fit: StackFit.expand,
      children: [
        base,
        DecoratedBox(decoration: BoxDecoration(gradient: overlay)),
        if (!effectiveDarkBackdrop &&
            spec.mode != PlayerBackgroundMode.coverFocus &&
            spec.mode != PlayerBackgroundMode.coverOnly &&
            spec.mode != PlayerBackgroundMode.image)
          const IgnorePointer(child: _MistyBlueAmbientGlow()),
      ],
    );
    return rasterize
        ? _RasterizedPlayerBackdrop(child: backdrop)
        : RepaintBoundary(child: backdrop);
  }

  Widget _blurredCover(Widget placeholder, {required bool rasterize}) {
    final filter = ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur);
    final cover = Transform.scale(
      scale: 1.16,
      child: FallbackImage(
        image: image,
        fallbackImage: fallbackImage,
        placeholder: placeholder,
      ),
    );
    return rasterize
        ? _BackdropImageFilter(filter: filter, child: cover)
        : ImageFiltered(imageFilter: filter, child: cover);
  }
}

/// Keeps cover changes inside the backdrop's repaint boundary.
class _BackdropImageFilter extends SingleChildRenderObjectWidget {
  const _BackdropImageFilter({required this.filter, required super.child});

  final ui.ImageFilter filter;

  @override
  _RenderBackdropImageFilter createRenderObject(BuildContext context) =>
      _RenderBackdropImageFilter(filter);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderBackdropImageFilter renderObject,
  ) => renderObject.filter = filter;
}

class _RenderBackdropImageFilter extends RenderProxyBox {
  _RenderBackdropImageFilter(this._filter);

  ui.ImageFilter _filter;

  set filter(ui.ImageFilter value) {
    if (_filter == value) return;
    _filter = value;
    markNeedsPaint();
  }

  @override
  bool get alwaysNeedsCompositing => child != null;

  @override
  void paint(PaintingContext context, Offset offset) {
    if (child == null) {
      layer = null;
      return;
    }
    final filterLayer = (layer as ImageFilterLayer?) ?? ImageFilterLayer();
    filterLayer.imageFilter = _filter;
    context.pushLayer(filterLayer, super.paint, offset);
    layer = filterLayer;
  }
}

class _RasterizedPlayerBackdrop extends SingleChildRenderObjectWidget {
  const _RasterizedPlayerBackdrop({required super.child});

  @override
  RenderRepaintBoundary createRenderObject(BuildContext context) =>
      _RenderRasterizedPlayerBackdrop();
}

/// Stores the already painted background as one texture until its content changes.
class _RenderRasterizedPlayerBackdrop extends RenderRepaintBoundary {
  static const _settleDelay = Duration(milliseconds: 150);
  static const _maxTextureSide = 1200.0;

  ui.Image? _snapshot;
  Timer? _captureTimer;
  int _paintVersion = 0;
  int? _attemptedVersion;

  @override
  void markNeedsPaint() {
    _invalidate();
    super.markNeedsPaint();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final image = _snapshot;
    if (image != null) {
      paintImage(
        canvas: context.canvas,
        rect: offset & size,
        image: image,
        fit: BoxFit.fill,
        filterQuality: FilterQuality.low,
      );
      return;
    }

    super.paint(context, offset);
    if (size.isEmpty ||
        _captureTimer != null ||
        _attemptedVersion == _paintVersion) {
      return;
    }
    final version = _paintVersion;
    // Let the first image frame and theme transitions settle before capturing.
    _captureTimer = Timer(_settleDelay, () {
      _captureTimer = null;
      if (attached && layer != null && version == _paintVersion) {
        _attemptedVersion = version;
        unawaited(_capture(version));
      }
    });
  }

  Future<void> _capture(int version) async {
    final double pixelRatio = math.min(1.0, _maxTextureSide / size.longestSide);
    final ui.Image image;
    try {
      image = await toImage(pixelRatio: pixelRatio);
    } catch (_) {
      // The live background can remain visible if the engine cannot capture it.
      return;
    }
    if (!attached || version != _paintVersion) {
      image.dispose();
      return;
    }
    _snapshot = image;
    super.markNeedsPaint();
  }

  void _invalidate() {
    _paintVersion++;
    _captureTimer?.cancel();
    _captureTimer = null;
    _snapshot?.dispose();
    _snapshot = null;
  }

  @override
  void dispose() {
    _invalidate();
    super.dispose();
  }
}

/// 浅色播放页柔和弥散光晕，叠加在雾霾蓝与封面融合底色上，消除生硬纯色感。
class _MistyBlueAmbientGlow extends StatelessWidget {
  const _MistyBlueAmbientGlow();

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: RadialGradient(
              center: const Alignment(-0.64, -0.76),
              radius: 0.95,
              colors: [
                const Color(0xFFE2EAF8).withValues(alpha: 0.48),
                const Color(0xFFE2EAF8).withValues(alpha: 0.0),
              ],
            ),
          ),
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: RadialGradient(
              center: const Alignment(0.72, -0.44),
              radius: 0.92,
              colors: [
                const Color(0xFFCAC4E0).withValues(alpha: 0.28),
                const Color(0xFFCAC4E0).withValues(alpha: 0.0),
              ],
            ),
          ),
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: RadialGradient(
              center: const Alignment(-0.56, 0.64),
              radius: 1.05,
              colors: [
                const Color(0xFFB6C2D8).withValues(alpha: 0.34),
                const Color(0xFFB6C2D8).withValues(alpha: 0.0),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// 由封面取色构成的对角柔和渐变,用作各背景模式的兜底占位。
class _SoftGradient extends StatelessWidget {
  /// 创建柔和渐变;[colors] 不足两色时会自动重复首色。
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
  /// 创建中心清晰背景;[placeholder] 用于封面缺失时的渐变占位。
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
          imageFilter: ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur),
          child: Transform.scale(scale: 1.25, child: cover()),
        ),
        // 遮罩挂在封面方块(而非全屏)上:渐隐带相对封面自身定位,
        // 封面边缘处不透明度恰好归零,与底层之间不会产生切割线。
        Align(
          alignment: const Alignment(0, -0.32),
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
                stops: [0.0, 0.06, 0.74, 1.0],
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
  /// 创建光斑背景;[period] 是漂移一圈的时长,[animate] 为 false 时静止显示。
  const _FlowGradient({
    required this.colors,
    required this.flow,
    required this.period,
    required this.animate,
    required this.isDark,
  });

  final List<Color> colors;
  final bool flow;
  final Duration period;
  final bool animate;
  final bool isDark;

  @override
  State<_FlowGradient> createState() => _FlowGradientState();
}

/// [PlayerBackdrop] 流光光斑背景的驱动状态:按 flow/animate 启停漂移动画。
class _FlowGradientState extends State<_FlowGradient>
    with SingleTickerProviderStateMixin {
  /// 漂移进度控制器,周期来自组件传入的 period。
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
    if (oldWidget.period != widget.period) {
      _controller.duration = widget.period;
      _controller.stop();
    }
    _sync();
  }

  /// 同步动画运行状态:仅当开启流光且允许动画时循环播放,否则停住当前帧。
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
    painter: _FlowPainter(
      colors: widget.colors,
      progress: _controller,
      isDark: widget.isDark,
    ),
    child: const SizedBox.expand(),
  );
}

/// 绘制深/浅底 + 若干随时间漂移的径向光斑,颜色取自封面取色或主题色。
class _FlowPainter extends CustomPainter {
  /// 创建光斑画笔;[progress] 同时作为重绘信号。
  _FlowPainter({
    required this.colors,
    required this.progress,
    required this.isDark,
  }) : super(repaint: progress);

  final List<Color> colors;
  final Animation<double> progress;
  final bool isDark;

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
      Paint()
        ..color = isDark
            ? Color.lerp(base, const Color(0xFF080A10), 0.45)!
            : Color.lerp(base, Colors.white, 0.74)!,
    );
    final t = progress.value * 2 * math.pi;
    final radius = size.longestSide * 0.7;
    final blobAlpha = isDark ? 0.78 : 0.55;
    // 每团光斑相位错开,沿椭圆轨迹缓慢漂移,颜色按索引循环取色。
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
            colors: [
              color.withValues(alpha: blobAlpha),
              color.withValues(alpha: 0),
            ],
          ).createShader(Rect.fromCircle(center: center, radius: radius)),
      );
    }
  }

  /// 仅配色或明暗变化时才重建画笔;漂移本身由 progress 触发的 repaint 驱动。
  @override
  bool shouldRepaint(_FlowPainter oldDelegate) =>
      !listEquals(oldDelegate.colors, colors) || oldDelegate.isDark != isDark;
}

/// 主题包里的播放页背景图。安装后路径为 `file://` 绝对路径。
class _ThemeImage extends StatelessWidget {
  /// 创建主题背景图;[blur] 与 [opacity] 非正值时按原图/不透明渲染。
  const _ThemeImage({
    required this.path,
    required this.blur,
    required this.opacity,
    required this.placeholder,
  });

  /// 背景图路径(http/https/file/asset);为空时直接显示占位组件。
  final String? path;
  /// 模糊半径,0 或负值表示不模糊。
  final double blur;
  /// 背景图不透明度,超范围值会被夹到 0~1。
  final double opacity;
  /// 无背景图或加载失败时的占位(封面取色渐变)。
  final Widget placeholder;

  @override
  Widget build(BuildContext context) {
    final value = path;
    if (value == null) return placeholder;
    // 按前缀区分图片来源:http(s) 用网络图,file:// 用已安装的主题文件,其余按资源名。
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
            imageFilter: ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur),
            child: image,
          );
    return Opacity(opacity: opacity.clamp(0.0, 1.0), child: filtered);
  }
}
