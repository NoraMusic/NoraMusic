import 'package:flutter/cupertino.dart' show CupertinoPageTransition;
import 'package:flutter/material.dart';
import 'package:noramusic/theme/tokens/motion_tokens.dart';

/// NoraMusic 动画系统
///
/// 统一复用 [MotionCurves] 与 [MotionDurations]，保持全站转场与交互节奏一致。

/// 动画曲线（委托至 [MotionCurves]）。
abstract final class NoraCurves {
  /// 弹性曲线 - 用于交互反馈（无回弹过冲）
  static const spring = MotionCurves.micro;

  /// 平滑曲线 - 用于页面转场（Apple 减速曲线）
  static const smooth = MotionCurves.pageEnter;

  /// 强调曲线 - 干脆的阻尼减速，避免橡皮筋回弹
  static const emphasize = MotionCurves.modalEnter;

  /// 快速进入 - 用于展开与列表入场动画
  static const fastIn = MotionCurves.fadeThrough;

  /// 快速退出 - 用于收起与退场动画
  static const fastOut = MotionCurves.pageExit;
}

/// 动画时长（委托至 [MotionDurations]）。
abstract final class NoraDurations {
  /// 快速 - 160ms - 用于微交互与按钮反馈
  static const fast = MotionDurations.micro;

  /// 标准 - 200ms - 用于常规内容淡入与切换
  static const normal = MotionDurations.contentFade;

  /// 慢速 - 320ms - 用于模态展开
  static const slow = MotionDurations.modalEnter;

  /// 极快 - 90ms - 用于轻量按压高亮
  static const ultraFast = Duration(milliseconds: 90);

  /// 页面转场 - 300ms
  static const pageTransition = MotionDurations.pageEnter;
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

    return SlideTransition(
      position: offsetTween.animate(
        CurvedAnimation(
          parent: animation,
          curve: NoraCurves.smooth,
          reverseCurve: NoraCurves.fastOut,
        ),
      ),
      child: RepaintBoundary(child: child),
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

  /// 模态页使用无 SaveLayer 的顺滑上推，普通页面使用原生 Cupertino 联动视差推入。
  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (MediaQuery.disableAnimationsOf(context)) {
      return child;
    }

    // 判断是否为模态页（fullscreenDialog）
    if (route.fullscreenDialog) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: const Cubic(0.28, 0.92, 0.22, 1.0),
        reverseCurve: NoraCurves.fastOut,
      );
      return SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0.0, 1.0),
          end: Offset.zero,
        ).animate(curved),
        child: RepaintBoundary(child: child),
      );
    }

    return CupertinoPageTransition(
      primaryRouteAnimation: animation,
      secondaryRouteAnimation: secondaryAnimation,
      linearTransition: false,
      child: RepaintBoundary(child: child),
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
