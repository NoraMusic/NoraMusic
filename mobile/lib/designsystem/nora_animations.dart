import 'package:flutter/animation.dart';

/// Nora 统一动画配置 —— 持续时间、缓动曲线、偏移量。
///
/// 确保全局动画风格一致，易于调整。
abstract final class NoraAnimations {
  /// 快速动画 —— 按钮按压、小元素反馈
  static const Duration fast = Duration(milliseconds: 120);

  /// 标准动画 —— 悬浮效果、卡片动画、开关切换
  static const Duration standard = Duration(milliseconds: 180);

  /// 慢速动画 —— 页面切换、弹窗淡入
  static const Duration slow = Duration(milliseconds: 260);

  /// 反向动画通常稍快
  static const Duration reverseStandard = Duration(milliseconds: 150);
  /// 标准动画的反向时长。
  static const Duration reverseSlow = Duration(milliseconds: 210);

  /// 标准缓动曲线
  static const Curve easeOut = Curves.easeOut;
  /// 三次缓出曲线。
  static const Curve easeOutCubic = Curves.easeOutCubic;
  /// 阻尼减速曲线（替代大幅回弹）。
  static const Curve easeOutBack = Cubic(0.2, 0.9, 0.2, 1.0);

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
