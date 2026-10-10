import 'package:flutter/material.dart';

/// NoraMusic 动画系统
///
/// 统一的动画曲线、时长和转场定义

/// 动画曲线
abstract final class NoraCurves {
  /// 弹性曲线 - 用于交互反馈
  static const spring = Curves.easeOutCubic;

  /// 平滑曲线 - 用于页面转场
  static const smooth = Curves.easeInOutCubic;

  /// 强调曲线 - 用于重要元素出现
  static const emphasize = Curves.easeOutBack;

  /// 快速进入 - 用于展开动画
  static const fastIn = Curves.easeOutQuart;

  /// 快速退出 - 用于收起动画
  static const fastOut = Curves.easeInQuart;
}

/// 动画时长
abstract final class NoraDurations {
  /// 快速 - 150ms - 用于按钮反馈
  static const fast = Duration(milliseconds: 150);

  /// 标准 - 250ms - 用于常规动画
  static const normal = Duration(milliseconds: 250);

  /// 慢速 - 400ms - 用于复杂转场
  static const slow = Duration(milliseconds: 400);

  /// 极快 - 100ms - 用于微交互
  static const ultraFast = Duration(milliseconds: 100);

  /// 页面转场 - 300ms
  static const pageTransition = Duration(milliseconds: 300);
}

/// 页面转场动画
class NoraPageTransition {
  /// Fade + Slide 组合（用于导航页）
  static Widget slideTransition({
    required Animation<double> animation,
    required Widget child,
    SlideDirection direction = SlideDirection.fromRight,
  }) {
    final offsetTween = _getOffsetTween(direction);

    return SlideTransition(
      position: offsetTween.animate(
        CurvedAnimation(
          parent: animation,
          curve: NoraCurves.smooth,
        ),
      ),
      child: FadeTransition(
        opacity: animation,
        child: child,
      ),
    );
  }

  /// Fade + Scale 组合（用于模态页）
  static Widget scaleTransition({
    required Animation<double> animation,
    required Widget child,
    double scaleBegin = 0.9,
  }) {
    return ScaleTransition(
      scale: Tween<double>(begin: scaleBegin, end: 1.0).animate(
        CurvedAnimation(
          parent: animation,
          curve: NoraCurves.emphasize,
        ),
      ),
      child: FadeTransition(
        opacity: animation,
        child: child,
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

  /// 按滑动方向返回位移补间。
  static Tween<Offset> _getOffsetTween(SlideDirection direction) {
    switch (direction) {
      case SlideDirection.fromRight:
        return Tween<Offset>(
          begin: const Offset(0.3, 0.0),
          end: Offset.zero,
        );
      case SlideDirection.fromLeft:
        return Tween<Offset>(
          begin: const Offset(-0.3, 0.0),
          end: Offset.zero,
        );
      case SlideDirection.fromBottom:
        return Tween<Offset>(
          begin: const Offset(0.0, 0.3),
          end: Offset.zero,
        );
      case SlideDirection.fromTop:
        return Tween<Offset>(
          begin: const Offset(0.0, -0.3),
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
