import 'package:flutter/animation.dart';

/// Nora 统一动画配置 —— 持续时间、缓动曲线、偏移量。
///
/// 确保全局动画风格一致，易于调整。
abstract final class NoraAnimations {
  /// 快速动画 —— 按钮按压、小元素反馈
  static const Duration fast = Duration(milliseconds: 150);

  /// 标准动画 —— 悬浮效果、卡片动画、开关切换
  static const Duration standard = Duration(milliseconds: 200);

  /// 慢速动画 —— 页面切换、弹窗淡入
  static const Duration slow = Duration(milliseconds: 300);

  /// 反向动画通常稍快
  static const Duration reverseStandard = Duration(milliseconds: 180);
  /// 标准动画的反向时长。
  static const Duration reverseSlow = Duration(milliseconds: 250);

  /// 标准缓动曲线
  static const Curve easeOut = Curves.easeOut;
  /// 三次缓出曲线。
  static const Curve easeOutCubic = Curves.easeOutCubic;
  /// 带回弹的缓出曲线。
  static const Curve easeOutBack = Curves.easeOutBack;

  /// 悬浮上浮偏移量
  static const double hoverLiftSmall = -1.0; // 小按钮
  static const double hoverLiftMedium = -2.0; // 卡片
  static const double hoverLiftLarge = -4.0; // 大卡片

  /// 悬浮右移偏移量
  static const double hoverSlideRight = 4.0; // 列表项

  /// 按压下沉偏移量
  static const double pressDownOffset = 1.0; // 按钮按压

  /// 页面切换上浮比例（相对于屏幕高度）
  static const double pageTransitionOffsetY = -0.015; // -1.5%
}
