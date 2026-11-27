import 'package:flutter/material.dart';

/// NoraMusic 动画系统
///
/// 统一的动画曲线、时长和转场定义

/// 动画曲线
abstract final class NoraCurves {
  /// 弹性曲线 - 用于交互反馈（无回弹过冲）
  static const spring = Curves.easeOutCubic;

  /// 平滑曲线 - 用于页面转场（Apple 减速曲线）
  static const smooth = Cubic(0.32, 0.72, 0.0, 1.0);

  /// 强调曲线 - 干脆的阻尼减速，避免橡皮筋回弹
  static const emphasize = Cubic(0.2, 0.9, 0.2, 1.0);

  /// 快速进入 - 用于展开与列表入场动画
  static const fastIn = Cubic(0.22, 1.0, 0.36, 1.0);

  /// 快速退出 - 用于收起与退场动画
  static const fastOut = Curves.easeInCubic;
}

/// 动画时长
abstract final class NoraDurations {
  /// 快速 - 130ms - 用于按钮反馈
  static const fast = Duration(milliseconds: 130);

  /// 标准 - 200ms - 用于常规动画
  static const normal = Duration(milliseconds: 200);

  /// 慢速 - 280ms - 用于复杂转场
  static const slow = Duration(milliseconds: 280);

  /// 极快 - 90ms - 用于微交互
  static const ultraFast = Duration(milliseconds: 90);

  /// 页面转场 - 260ms
  static const pageTransition = Duration(milliseconds: 260);
}

/// 页面转场动画
class NoraPageTransition {
  /// 纯 GPU 合成层滑入组合（无 SaveLayer 透明穿透与闪烁）
  static Widget slideTransition({
    required Animation<double> animation,
    required Widget child,
    SlideDirection direction = SlideDirection.fromRight,
  }) {
    final offsetTween = _getOffsetTween(direction);

    return RepaintBoundary(
      child: SlideTransition(
        position: offsetTween.animate(
          CurvedAnimation(
            parent: animation,
            curve: NoraCurves.smooth,
            reverseCurve: NoraCurves.fastOut,
          ),
        ),
        child: child,
      ),
    );
  }

  /// 克制缩放 + 淡入组合（用于非玻璃模态弹窗）
  static Widget scaleTransition({
    required Animation<double> animation,
    required Widget child,
    double scaleBegin = 0.96,
  }) {
    return RepaintBoundary(
      child: ScaleTransition(
        scale: Tween<double>(begin: scaleBegin, end: 1.0).animate(
          CurvedAnimation(
            parent: animation,
            curve: NoraCurves.fastIn,
            reverseCurve: NoraCurves.fastOut,
          ),
        ),
        child: FadeTransition(
          opacity: CurvedAnimation(
            parent: animation,
            curve: const Interval(0.0, 0.65, curve: Curves.easeOut),
          ),
          child: child,
        ),
      ),
    );
  }

  /// 单纯的淡入淡出
  static Widget fadeTransition({
    required Animation<double> animation,
    required Widget child,
  }) {
    return FadeTransition(
      opacity: animation,
      child: child,
    );
  }

  /// 按滑动方向返回克制的位移补间。
  static Tween<Offset> _getOffsetTween(SlideDirection direction) {
    switch (direction) {
      case SlideDirection.fromRight:
        return Tween<Offset>(
          begin: const Offset(0.08, 0.0),
          end: Offset.zero,
        );
      case SlideDirection.fromLeft:
        return Tween<Offset>(
          begin: const Offset(-0.08, 0.0),
          end: Offset.zero,
        );
      case SlideDirection.fromBottom:
        return Tween<Offset>(
          begin: const Offset(0.0, 0.06),
          end: Offset.zero,
        );
      case SlideDirection.fromTop:
        return Tween<Offset>(
          begin: const Offset(0.0, -0.06),
          end: Offset.zero,
        );
    }
  }
}

/// 滑动方向
enum SlideDirection {
  fromRight,
  fromLeft,
  fromBottom,
  fromTop,
}

/// 用于 go_router 的页面转场构建器
class NoraPageTransitionsBuilder extends PageTransitionsBuilder {
  /// 创建统一页面转场构建器。
  const NoraPageTransitionsBuilder();

  /// 模态页用缩放转场，普通页面用滑入 + 淡入。
  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    // 判断是否为模态页（fullscreenDialog）
    if (route.fullscreenDialog) {
      return NoraPageTransition.scaleTransition(
        animation: animation,
        child: child,
      );
    }

    // 普通页面使用 Slide + Fade
    return NoraPageTransition.slideTransition(
      animation: animation,
      child: child,
    );
  }
}

/// Stagger 动画控制器
class StaggerAnimationController {
  /// 创建交错动画控制器。
  StaggerAnimationController({
    required this.itemCount,
    required this.staggerDelay,
    this.initialDelay = Duration.zero,
  });

  /// 参与交错的元素总数。
  final int itemCount;
  /// 相邻元素之间的延迟。
  final Duration staggerDelay;
  /// 整体起始延迟。
  final Duration initialDelay;

  /// 获取指定索引的延迟时间
  Duration getDelay(int index) {
    return initialDelay + (staggerDelay * index);
  }

  /// 获取总动画时长
  Duration get totalDuration {
    return initialDelay + (staggerDelay * itemCount);
  }
}
