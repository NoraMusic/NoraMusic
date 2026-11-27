import 'package:flutter/material.dart';

/// 共享元素转场包装器（Shared Element Transition）：
/// - 在卡片封面与详情页封面之间平滑过渡位置、尺寸与圆角
/// - 飞行期间使用透明 Material + 动态圆角裁剪，避免字体/轮廓闪烁
/// - 开启系统「减弱动态效果」或 [enabled] 为 false 时自动跳过 Hero
class NoraHero extends StatelessWidget {
  /// 创建共享元素包装器。
  const NoraHero({
    super.key,
    required this.tag,
    required this.child,
    this.borderRadius,
    this.enabled = true,
  });

  /// 跨页面唯一标识。
  final Object tag;

  /// 共享元素内容（通常为封面图或图标）。
  final Widget child;

  /// 当前位置对应的圆角半径，飞行过程中会自动向目标圆角插值。
  final BorderRadius? borderRadius;

  /// 是否启用 Hero 转场；列表出现重复数据时可按需关闭。
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    if (!enabled || MediaQuery.disableAnimationsOf(context)) {
      return child;
    }

    return Hero(
      tag: tag,
      createRectTween: (begin, end) => MaterialRectArcTween(begin: begin, end: end),
      flightShuttleBuilder: (
        flightContext,
        animation,
        flightDirection,
        fromHeroContext,
        toHeroContext,
      ) {
        final fromHero = fromHeroContext.widget as Hero;
        final toHero = toHeroContext.widget as Hero;
        final fromRadius = _extractBorderRadius(fromHeroContext) ?? borderRadius ?? BorderRadius.zero;
        final toRadius = _extractBorderRadius(toHeroContext) ?? borderRadius ?? BorderRadius.zero;
        final radiusTween = BorderRadiusTween(begin: fromRadius, end: toRadius);
        final targetChild = flightDirection == HeroFlightDirection.push
            ? toHero.child
            : fromHero.child;

        return AnimatedBuilder(
          animation: animation,
          builder: (context, inner) {
            final radius = radiusTween.evaluate(animation) ?? BorderRadius.zero;
            return Material(
              type: MaterialType.transparency,
              child: ClipRRect(
                borderRadius: radius,
                child: inner,
              ),
            );
          },
          child: targetChild,
        );
      },
      child: child,
    );
  }

  static BorderRadius? _extractBorderRadius(BuildContext heroContext) {
    final ancestor = heroContext.findAncestorWidgetOfExactType<NoraHero>();
    return ancestor?.borderRadius;
  }
}
