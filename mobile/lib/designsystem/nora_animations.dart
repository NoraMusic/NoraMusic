import 'package:flutter/animation.dart';
import 'package:noramusic/theme/tokens/motion_tokens.dart';

/// Nora 统一动画配置 —— 持续时间、缓动曲线、偏移量（与 [MotionDurations]/[MotionCurves] 保持同源）。
abstract final class NoraAnimations {
  /// 快速动画 —— 按钮按压、小元素反馈
  static const Duration fast = MotionDurations.micro;

  /// 标准动画 —— 悬浮效果、卡片动画、开关切换
  static const Duration standard = MotionDurations.contentFade;

  /// 慢速动画 —— 页面切换、弹窗淡入
  static const Duration slow = MotionDurations.modalEnter;

  /// 反向动画通常稍快
  static const Duration reverseStandard = MotionDurations.pageExit;
  /// 标准动画的反向时长。
  static const Duration reverseSlow = MotionDurations.modalExit;

  /// 标准缓动曲线
  static const Curve easeOut = MotionCurves.micro;
  /// 三次缓出曲线。
  static const Curve easeOutCubic = MotionCurves.contentFade;
  /// 阻尼减速曲线（替代大幅回弹）。
  static const Curve easeOutBack = MotionCurves.modalEnter;

  /// 悬浮上浮偏移量
  static const double hoverLiftSmall = -1.0; // 小按钮
  static const double hoverLiftMedium = -1.5; // 卡片
  static const double hoverLiftLarge = -2.5; // 大卡片

  /// 悬浮右移偏移量
  static const double hoverSlideRight = 2.0; // 列表项

  /// 按压下沉偏移量
  static const double pressDownOffset = 1.0; // 按钮按压

  /// 页面切换上浮比例（相对于屏幕高度）
  static const double pageTransitionOffsetY = -0.015; // -1.5%
}
