import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:noramusic/designsystem/cover_image.dart';
import 'package:noramusic/theme/tokens/component_tokens.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// 播放页封面区:光晕 + 封面(圆角/方形/圆形/黑胶) + 呼吸 / 旋转动画。
///
/// 动画只在 [playing] 且 [animate] 时运行;[animate] 由调用方根据
/// `MediaQuery.disableAnimations` 决定。
class PlayerCoverStage extends StatefulWidget {
  /// 创建封面舞台；[animate] 为 false 时不运行任何周期动画。
  const PlayerCoverStage({
    super.key,
    required this.tokens,
    required this.colors,
    required this.playing,
    required this.animate,
    required this.title,
    required this.placeholderColors,
    this.image,
    this.fallbackImage,
    this.onTap,
  });

  /// 播放场景 token，决定封面形状、尺寸、光晕与动画开关。
  final NoraPlayerTokens tokens;

  /// 光晕颜色,通常来自封面取色。
  final List<Color> colors;
  /// 是否正在播放，驱动各动画运转与唱针落位。
  final bool playing;
  /// 是否允许动画，由调用方结合无障碍设置决定。
  final bool animate;
  /// 歌曲标题，用于封面语义标签。
  final String title;

  /// 没有封面时占位渐变的颜色。
  final List<Color> placeholderColors;
  /// 封面图片源。
  final ImageProvider? image;
  /// 封面加载失败时的备用图片源。
  final ImageProvider? fallbackImage;
  /// 点击封面的回调，通常用于切换播放页视图。
  final VoidCallback? onTap;

  /// 创建封面舞台的状态。
  @override
  State<PlayerCoverStage> createState() => _PlayerCoverStageState();
}

/// 封面舞台状态：持有光晕、呼吸、旋转、唱针四个动画控制器。
class _PlayerCoverStageState extends State<PlayerCoverStage>
    with TickerProviderStateMixin {
  late final AnimationController _halo = AnimationController(vsync: this);
  late final AnimationController _breath = AnimationController(vsync: this);
  late final AnimationController _spin = AnimationController(vsync: this);
  late final AnimationController _needle = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 460),
  );

  /// 初始化后立即按当前状态同步一次动画。
  @override
  void initState() {
    super.initState();
    _sync();
  }

  /// 主题 token 或播放状态变化时重新同步动画。
  @override
  void didUpdateWidget(PlayerCoverStage oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  /// 当前主题定义的封面舞台规格（形状、旋转、唱针等）。
  PlayerCoverSpec get _cover => widget.tokens.scene.cover;

  /// 实际生效的光晕样式：主题关闭光晕时视为无光晕。
  PlayerHaloStyle get _haloStyle =>
      widget.tokens.haloEnabled ? _cover.halo : PlayerHaloStyle.none;

  /// 依据播放状态、动画开关与主题 token 同步各控制器的启停。
  void _sync() {
    final t = widget.tokens;
    final run = widget.playing && widget.animate;
    _drive(
      _halo,
      Duration(milliseconds: t.haloDuration),
      run && _haloStyle == PlayerHaloStyle.sweep,
    );
    _drive(
      _breath,
      Duration(milliseconds: t.breathDuration),
      run && t.breathEnabled,
      reverse: true,
    );
    _drive(
      _spin,
      Duration(milliseconds: _cover.spinDuration),
      run && _cover.spin,
    );
    if (_cover.shape == PlayerCoverShape.vinyl && widget.animate) {
      if (widget.playing) {
        _needle.forward();
      } else {
        _needle.reverse();
      }
    } else {
      _needle.value = widget.playing ? 1 : 0;
    }
  }

  /// 按需启停,周期变化时从当前进度继续。停止时保持在当前帧,
  /// 黑胶暂停后停在原角度。
  void _drive(
    AnimationController controller,
    Duration period,
    bool run, {
    bool reverse = false,
  }) {
    final periodChanged = controller.duration != period;
    controller.duration = period;
    if (run && (!controller.isAnimating || periodChanged)) {
      controller.repeat(reverse: reverse);
    } else if (!run && controller.isAnimating) {
      controller.stop();
    }
  }

  /// 释放全部动画控制器。
  @override
  void dispose() {
    _halo.dispose();
    _breath.dispose();
    _spin.dispose();
    _needle.dispose();
    super.dispose();
  }

  /// 组装封面舞台：光晕在下、封面在上，按需套旋转与呼吸缩放动画。
  @override
  Widget build(BuildContext context) {
    final t = widget.tokens;
    final size = t.coverSize;
    Widget cover = _buildCover(context);
    if (_cover.spin && _cover.shape != PlayerCoverShape.vinyl) {
      cover = RotationTransition(turns: _spin, child: cover);
    }
    if (t.breathEnabled) {
      cover = ScaleTransition(
        scale: _breath.drive(
          Tween(
            begin: 1.0,
            end: t.breathScale,
          ).chain(CurveTween(curve: Curves.easeInOut)),
        ),
        child: cover,
      );
    }
    return Center(
      child: GestureDetector(
        onTap: widget.onTap,
        child: SizedBox.square(
          dimension: size,
          child: Stack(
            alignment: Alignment.center,
            clipBehavior: Clip.none,
            children: [
              if (_haloStyle != PlayerHaloStyle.none)
                RepaintBoundary(child: _buildHalo(context)),
              RepaintBoundary(child: cover),
            ],
          ),
        ),
      ),
    );
  }

  /// 光晕基础透明度：深色模式与播放中更高，再按主题 haloOpacity 相对基准 0.3 缩放。
  double get _haloAlpha {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final playing = widget.playing;
    final base = isDark ? (playing ? 0.55 : 0.2) : (playing ? 0.32 : 0.12);
    return (base * widget.tokens.haloOpacity / 0.3).clamp(0.0, 1.0);
  }

  /// 按当前光晕样式构建 glow 静态径向光或 sweep 旋转模糊光带。
  Widget _buildHalo(BuildContext context) {
    final t = widget.tokens;
    final colors = widget.colors;
    final alpha = _haloAlpha;
    final extent = t.coverSize * t.haloSize;
    final shape = _cover.isRound
        ? const CircleBorder()
        : RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(t.coverBorderRadius),
          );
    if (_haloStyle == PlayerHaloStyle.glow) {
      // 静态径向光,不需要额外模糊,也没有常驻动画。
      return IgnorePointer(
        child: OverflowBox(
          maxWidth: extent,
          maxHeight: extent,
          child: DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                colors: [
                  colors.first.withValues(alpha: alpha),
                  colors[1 % colors.length].withValues(alpha: alpha * 0.5),
                  colors.first.withValues(alpha: 0),
                ],
                stops: const [0.3, 0.6, 1],
              ),
            ),
            child: SizedBox.square(dimension: extent),
          ),
        ),
      );
    }
    // sweep 保持旧实现的布局:受 Stack 宽松约束,尺寸不超过封面,
    // 已有主题渲染不变。
    return IgnorePointer(
      child: RotationTransition(
        turns: _halo,
        child: ImageFiltered(
          imageFilter: ImageFilter.blur(sigmaX: t.haloBlur, sigmaY: t.haloBlur),
          child: Container(
            width: extent,
            height: extent,
            decoration: ShapeDecoration(
              shape: shape,
              gradient: SweepGradient(
                colors: [
                  colors.first.withValues(alpha: alpha),
                  colors[1 % colors.length].withValues(alpha: alpha),
                  colors.first.withValues(alpha: alpha),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// 按封面形状构建封面；黑胶形态缩小盘面并叠加旋转唱片与唱针臂。
  Widget _buildCover(BuildContext context) {
    final t = widget.tokens;
    final size = t.coverSize;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final themeTokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final shadow = BoxShadow(
      color: (isDark ? Colors.black : themeTokens.colors.surfaceSunken)
          .withValues(alpha: t.coverShadowOpacity),
      blurRadius: t.coverShadowBlur,
      offset: Offset(0, t.coverShadowBlur * 0.3),
    );

    if (_cover.shape == PlayerCoverShape.vinyl) {
      // 给唱针和歌曲信息留出空间，黑胶使用舞台尺寸的 70%。
      final vinylSize = size * 0.70;
      final label = vinylSize * 0.62;
      final disc = Container(
        key: const ValueKey('player-cover-vinyl'),
        width: vinylSize,
        height: vinylSize,
        decoration: BoxDecoration(shape: BoxShape.circle, boxShadow: [shadow]),
        child: CustomPaint(
          painter: const _VinylPainter(),
          child: Center(
            child: ClipOval(child: _image(label, BorderRadius.zero)),
          ),
        ),
      );
      return Stack(
        alignment: Alignment.center,
        clipBehavior: Clip.none,
        children: [
          RotationTransition(turns: _spin, child: disc),
          Positioned.fill(
            child: AnimatedBuilder(
              animation: _needle,
              builder: (context, child) => CustomPaint(
                painter: _TonearmPainter(
                  progress: _needle.value,
                  vinylSize: vinylSize,
                ),
              ),
            ),
          ),
        ],
      );
    }

    final radius = switch (_cover.shape) {
      PlayerCoverShape.square => BorderRadius.zero,
      PlayerCoverShape.circle => BorderRadius.circular(size / 2),
      _ => BorderRadius.circular(t.coverBorderRadius),
    };
    return Container(
      key: ValueKey('player-cover-${_cover.shape.name}'),
      width: size,
      height: size,
      decoration: BoxDecoration(borderRadius: radius, boxShadow: [shadow]),
      clipBehavior: Clip.antiAlias,
      child: _image(size, BorderRadius.zero),
    );
  }

  /// 统一的封面图片组件，无封面时按歌名渐变占位。
  Widget _image(double size, BorderRadius radius) {
    return CoverImage(
      semanticLabel: '${widget.title} 封面',
      size: size,
      image: widget.image,
      fallbackImage: widget.fallbackImage,
      gradientColors: widget.placeholderColors,
      title: widget.title,
      borderRadius: radius,
    );
  }
}

/// 唱针臂只随播放状态抬落，不随黑胶唱片旋转。
class _TonearmPainter extends CustomPainter {
  /// [progress] 为唱针落位进度：0 抬起停靠、1 落到沟槽。
  const _TonearmPainter({required this.progress, required this.vinylSize});

  final double progress;
  final double vinylSize;

  /// 绘制臂杆、支点与唱头；唱针位置由抬起点向落点插值。
  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = vinylSize / 2;
    final pivot = center + Offset(radius * 0.97, -radius * 1.00);
    // 抬起时停在唱片外；落下时压在黑胶外圈沟槽，避开中间封面。
    final lifted = center + Offset(radius * 0.82, -radius * 1.12);
    final landed = center + Offset(radius * 0.75, -radius * 0.50);
    final head = Offset.lerp(lifted, landed, progress)!;

    final arm = Paint()
      ..color = const Color(0xFFE5E7EB)
      ..strokeWidth = size.width * 0.018
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    canvas.drawLine(pivot, head, arm);

    final pivotPaint = Paint()..color = const Color(0xFF69717C);
    canvas.drawCircle(pivot, size.width * 0.035, pivotPaint);
    canvas.drawCircle(
      pivot,
      size.width * 0.014,
      Paint()..color = const Color(0xFF1F2937),
    );

    final headPaint = Paint()..color = const Color(0xFF4B5563);
    canvas.drawCircle(head, size.width * 0.027, headPaint);
    canvas.drawCircle(
      head,
      size.width * 0.010,
      Paint()..color = const Color(0xFF111827),
    );
  }

  /// 落位进度或唱片尺寸变化时才重绘。
  @override
  bool shouldRepaint(_TonearmPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.vinylSize != vinylSize;
}

/// 黑胶唱片:深色盘面 + 细纹路 + 一道反光。
class _VinylPainter extends CustomPainter {
  /// 盘面外观固定，无外部参数。
  const _VinylPainter();

  /// 绘制深色盘面、同心沟槽与扫掠反光。
  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide / 2;
    canvas.drawCircle(center, radius, Paint()..color = const Color(0xFF111114));

    final groove = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.6
      ..color = const Color(0x22FFFFFF);
    for (var r = radius * 0.66; r < radius * 0.97; r += radius * 0.035) {
      canvas.drawCircle(center, r, groove);
    }

    final rect = Rect.fromCircle(center: center, radius: radius);
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..shader = const SweepGradient(
          colors: [
            Color(0x00FFFFFF),
            Color(0x18FFFFFF),
            Color(0x00FFFFFF),
            Color(0x00FFFFFF),
            Color(0x18FFFFFF),
            Color(0x00FFFFFF),
          ],
          stops: [0, 0.12, 0.25, 0.5, 0.62, 0.75],
        ).createShader(rect),
    );
  }

  /// 外观固定，永不重绘。
  @override
  bool shouldRepaint(_VinylPainter oldDelegate) => false;
}
