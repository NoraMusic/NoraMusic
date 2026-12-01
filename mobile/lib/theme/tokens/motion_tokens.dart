import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// 全局统一动效时长规范。
abstract final class MotionDurations {
  /// 微交互：按钮按压回弹、开关切换、小图标状态反馈（160ms）。
  static const Duration micro = Duration(milliseconds: 160);

  /// 内容淡入与轻量切换（200ms）。
  static const Duration contentFade = Duration(milliseconds: 200);

  /// 骨架屏扫光的完整周期。
  static const Duration shimmerSweep = Duration(milliseconds: 1500);

  /// 标准页面退出 / 返回的最长时长（200ms）。
  static const Duration pageExit = Durations.short4;

  /// 模态页 / 底部弹层 / 弹窗关闭（260ms）。
  static const Duration modalExit = Duration(milliseconds: 260);

  /// 底部主导航 Tab 切换（150ms）。
  static const Duration tabSwitch = Durations.short3;

  /// 标准页面进入 / 推入（300ms）。
  static const Duration pageEnter = Duration(milliseconds: 300);

  /// 模态页 / 底部弹层 / 弹窗打开（320ms）。
  static const Duration modalEnter = Duration(milliseconds: 320);

  /// 全屏播放器展开（250ms）。
  static const Duration playerEnter = Durations.medium1;

  /// 播放选项面板的弹簧入场时长（约 380ms）。
  static const Duration playerOptionsEnter = Duration(milliseconds: 380);

  /// 播放选项与同容器子页之间的高度、景深和内容转场。
  static const Duration playerOptionsTransition = Duration(milliseconds: 360);

  /// 从播放选项打开歌单选择弹窗。
  static const Duration playerPlaylistDialog = Duration(milliseconds: 280);

  /// 播放选项后的音效和歌曲信息页。
  static const Duration playerMenuPush = Duration(milliseconds: 350);

  /// 播放选项后的驾驶模式。
  static const Duration playerDriveTransition = Duration(milliseconds: 380);

  /// 播放器内唱片与歌词的点击切换（350ms）。
  static const Duration playerContentSwitch = Duration(milliseconds: 350);

  /// 全屏播放器收起或下拉取消后的复位（200ms）。
  static const Duration playerExit = Durations.short4;

  /// 列表与网格交错入场间隔（20ms）。
  static const Duration stagger = Duration(milliseconds: 20);

  /// 尊重系统「减弱动态效果」：开启时自动收敛为 [reduced]（默认零时长）。
  static Duration resolve(
    BuildContext context,
    Duration normal, {
    Duration reduced = Duration.zero,
  }) =>
      MediaQuery.disableAnimationsOf(context) ? reduced : normal;
}

/// 基于 [SpringSimulation] 的物理弹簧曲线（0.0 -> 1.0 精确归一化，无夸张回弹）。
class MotionSpringCurve extends Curve {
  /// 使用阻尼比 [dampingRatio] 与刚度 [stiffness] 构造弹簧曲线。
  const MotionSpringCurve({
    this.mass = 1.0,
    required this.stiffness,
    required this.dampingRatio,
    this.initialVelocity = 0.0,
  });

  /// 质量（默认 1.0）。
  final double mass;

  /// 刚度系数，决定响应速度。
  final double stiffness;

  /// 阻尼比（接近 1.0 为临界阻尼，避免橡胶感过度回弹）。
  final double dampingRatio;

  /// 初始速度。
  final double initialVelocity;

  @override
  double transformInternal(double t) {
    final spring = SpringDescription.withDampingRatio(
      mass: mass,
      stiffness: stiffness,
      ratio: dampingRatio,
    );
    final simulation = SpringSimulation(spring, 0.0, 1.0, initialVelocity);
    final endVal = simulation.x(1.0);
    if (endVal.abs() < 1e-6) return t;
    return (simulation.x(t) / endVal).clamp(0.0, 1.02);
  }
}

/// 全局物理弹簧预设：按交互语义区分阻尼与响应，拒绝统一夸张回弹。
abstract final class MotionSpring {
  /// 交互控件（按钮回弹、FAB 吸附、按压释放）：干脆贴手。
  static final SpringDescription interactive = SpringDescription.withDampingRatio(
    mass: 1.0,
    stiffness: 520.0,
    ratio: 0.94,
  );

  /// 导航转场与共享元素落位：近临界阻尼，稳定无过冲。
  static final SpringDescription navigation = SpringDescription.withDampingRatio(
    mass: 1.0,
    stiffness: 380.0,
    ratio: 0.98,
  );

  /// 底部弹层与全屏播放器展开/收起：顺滑有质量感。
  static final SpringDescription sheet = SpringDescription.withDampingRatio(
    mass: 1.0,
    stiffness: 420.0,
    ratio: 0.96,
  );

  /// 弹窗与温和入场：完全临界阻尼，零回弹。
  static final SpringDescription gentle = SpringDescription.withDampingRatio(
    mass: 1.0,
    stiffness: 320.0,
    ratio: 1.0,
  );

  /// 交互弹簧对应的 [Curve]。
  static const Curve interactiveCurve = MotionSpringCurve(
    stiffness: 520.0,
    dampingRatio: 0.94,
  );

  /// 导航弹簧对应的 [Curve]。
  static const Curve navigationCurve = MotionSpringCurve(
    stiffness: 380.0,
    dampingRatio: 0.98,
  );

  /// 弹层弹簧对应的 [Curve]。
  static const Curve sheetCurve = MotionSpringCurve(
    stiffness: 420.0,
    dampingRatio: 0.96,
  );

  /// 温和临界阻尼弹簧对应的 [Curve]。
  static const Curve gentleCurve = MotionSpringCurve(
    stiffness: 320.0,
    dampingRatio: 1.0,
  );
}

/// 全局统一缓动曲线规范。
abstract final class MotionCurves {
  /// 标准页面推入减速曲线（Apple 空间推入质感）。
  static const Curve pageEnter = Cubic(0.25, 1.0, 0.30, 1.0);

  /// 标准页面退出曲线。
  static const Curve pageExit = Cubic(0.36, 0.0, 0.66, 1.0);

  /// Modal / Sheet / Dialog 展开曲线。
  static const Curve modalEnter = Cubic(0.22, 1.0, 0.28, 1.0);

  /// Modal / Sheet / Dialog 收起曲线。
  static const Curve modalExit = Curves.easeInCubic;

  /// Tab 淡化与内容入场曲线。
  static const Curve fadeThrough = Cubic(0.22, 1.0, 0.36, 1.0);

  /// 普通页面与全屏播放器进入、返回时的过渡曲线。
  static const Curve routeTransition = Easing.standard;

  /// 内容淡入与组件切换。
  static const Curve contentFade = Curves.easeOutCubic;

  /// 光带在屏幕边缘缓入缓出。
  static const Curve shimmerSweep = Curves.easeInOutSine;

  /// 微交互按压/释放。
  static const Curve micro = Curves.easeOutCubic;
}

/// 聚合全局 Motion Design System 的只读令牌集合。
@immutable
class MotionTokens {
  const MotionTokens({
    this.pageEnterDuration = MotionDurations.pageEnter,
    this.pageExitDuration = MotionDurations.pageExit,
    this.modalEnterDuration = MotionDurations.modalEnter,
    this.modalExitDuration = MotionDurations.modalExit,
    this.tabSwitchDuration = MotionDurations.tabSwitch,
    this.contentFadeDuration = MotionDurations.contentFade,
    this.microDuration = MotionDurations.micro,
    this.staggerDuration = MotionDurations.stagger,
    this.pressScale = 0.98,
    this.iconPressScale = 0.94,
    this.modalScaleBegin = 0.94,
    this.pageSlideFraction = 0.06,
    this.playerScrimAlpha = 0.12,
  });

  /// 标准默认动效令牌。
  static const MotionTokens standard = MotionTokens();

  final Duration pageEnterDuration;
  final Duration pageExitDuration;
  final Duration modalEnterDuration;
  final Duration modalExitDuration;
  final Duration tabSwitchDuration;
  final Duration contentFadeDuration;
  final Duration microDuration;
  final Duration staggerDuration;

  /// 常规按钮/卡片按下缩放比例。
  final double pressScale;

  /// 圆形图标按钮按下缩放比例。
  final double iconPressScale;

  /// 模态弹窗初始缩放比例。
  final double modalScaleBegin;

  /// 普通页面进出时的水平位移占页面宽度的比例。
  final double pageSlideFraction;

  /// 播放器展开时背景遮罩的最大不透明度。
  final double playerScrimAlpha;

  /// 从最近的 [NoraThemeTokens] 读取主题动效配置（缺省回退至 [standard]）。
  static MotionTokens of(BuildContext context) {
    final themeMotion = NoraThemeTokens.of(context).motion;
    return MotionTokens(
      pageEnterDuration: themeMotion.pageTransition,
      contentFadeDuration: themeMotion.normal,
      microDuration: themeMotion.fast,
      staggerDuration: themeMotion.stagger,
      pressScale: themeMotion.pressScale,
    );
  }
}
