import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

/// 玻璃态效果 token。
///
/// 统一管理玻璃卡片、玻璃导航栏等组件的模糊、透明度、边框和阴影参数。
@immutable
class NoraGlassTokens {
  /// 构造玻璃参数;全部可省略,省略即取默认值。
  const NoraGlassTokens({
    this.lightBlur = 10.0,
    this.mediumBlur = 20.0,
    this.heavyBlur = 30.0,
    this.lightOpacityDark = 0.65,
    this.lightOpacityLight = 0.7,
    this.mediumOpacityDark = 0.75,
    this.mediumOpacityLight = 0.85,
    this.heavyOpacityDark = 0.8,
    this.heavyOpacityLight = 0.9,
    this.borderOpacityDark = 0.1,
    this.borderOpacityLight = 0.5,
    this.borderWidth = 0.5,
    this.shadowBlur = 24.0,
    this.shadowOffset = const Offset(0, 8),
    this.shadowOpacityDark = 0.3,
    this.shadowOpacityLight = 0.08,
    this.pressScale = 0.96,
    this.refractionIndex = 1.045,
    this.refractionWidth = 16.0,
    this.dispersion = 0.65,
    this.saturation = 1.12,
  });

  /// 轻度模糊强度。
  final double lightBlur;

  /// 中度模糊强度。
  final double mediumBlur;

  /// 重度模糊强度。
  final double heavyBlur;

  /// 轻度玻璃在暗色模式下的不透明度。
  final double lightOpacityDark;

  /// 轻度玻璃在浅色模式下的不透明度。
  final double lightOpacityLight;

  /// 中度玻璃在暗色模式下的不透明度。
  final double mediumOpacityDark;

  /// 中度玻璃在浅色模式下的不透明度。
  final double mediumOpacityLight;

  /// 重度玻璃在暗色模式下的不透明度。
  final double heavyOpacityDark;

  /// 重度玻璃在浅色模式下的不透明度。
  final double heavyOpacityLight;

  /// 边框在暗色模式下的不透明度。
  final double borderOpacityDark;

  /// 边框在浅色模式下的不透明度。
  final double borderOpacityLight;

  /// 边框宽度。
  final double borderWidth;

  /// 阴影模糊半径。
  final double shadowBlur;

  /// 阴影偏移。
  final Offset shadowOffset;

  /// 阴影在暗色模式下的不透明度。
  final double shadowOpacityDark;

  /// 阴影在浅色模式下的不透明度。
  final double shadowOpacityLight;

  /// 玻璃按钮按下时的缩放比例。
  final double pressScale;

  /// 液态玻璃边缘折射率（1.0 为无折射）。
  final double refractionIndex;

  /// 液态玻璃边缘折射倒角宽度（逻辑像素）。
  final double refractionWidth;

  /// 液态玻璃边缘微棱镜色散强度。
  final double dispersion;

  /// 液态玻璃透射背景色彩饱和度。
  final double saturation;

  /// 标准玻璃参数。
  static const NoraGlassTokens standard = NoraGlassTokens();

  /// 复制并覆写部分玻璃参数。
  NoraGlassTokens copyWith({
    double? lightBlur,
    double? mediumBlur,
    double? heavyBlur,
    double? lightOpacityDark,
    double? lightOpacityLight,
    double? mediumOpacityDark,
    double? mediumOpacityLight,
    double? heavyOpacityDark,
    double? heavyOpacityLight,
    double? borderOpacityDark,
    double? borderOpacityLight,
    double? borderWidth,
    double? shadowBlur,
    Offset? shadowOffset,
    double? shadowOpacityDark,
    double? shadowOpacityLight,
    double? pressScale,
    double? refractionIndex,
    double? refractionWidth,
    double? dispersion,
    double? saturation,
  }) => NoraGlassTokens(
    lightBlur: lightBlur ?? this.lightBlur,
    mediumBlur: mediumBlur ?? this.mediumBlur,
    heavyBlur: heavyBlur ?? this.heavyBlur,
    lightOpacityDark: lightOpacityDark ?? this.lightOpacityDark,
    lightOpacityLight: lightOpacityLight ?? this.lightOpacityLight,
    mediumOpacityDark: mediumOpacityDark ?? this.mediumOpacityDark,
    mediumOpacityLight: mediumOpacityLight ?? this.mediumOpacityLight,
    heavyOpacityDark: heavyOpacityDark ?? this.heavyOpacityDark,
    heavyOpacityLight: heavyOpacityLight ?? this.heavyOpacityLight,
    borderOpacityDark: borderOpacityDark ?? this.borderOpacityDark,
    borderOpacityLight: borderOpacityLight ?? this.borderOpacityLight,
    borderWidth: borderWidth ?? this.borderWidth,
    shadowBlur: shadowBlur ?? this.shadowBlur,
    shadowOffset: shadowOffset ?? this.shadowOffset,
    shadowOpacityDark: shadowOpacityDark ?? this.shadowOpacityDark,
    shadowOpacityLight: shadowOpacityLight ?? this.shadowOpacityLight,
    pressScale: pressScale ?? this.pressScale,
    refractionIndex: refractionIndex ?? this.refractionIndex,
    refractionWidth: refractionWidth ?? this.refractionWidth,
    dispersion: dispersion ?? this.dispersion,
    saturation: saturation ?? this.saturation,
  );

  /// 序列化为主题包用的映射(偏移拆分为 x/y 两个数值)。
  Map<String, dynamic> toJson() => {
        'lightBlur': lightBlur,
        'mediumBlur': mediumBlur,
        'heavyBlur': heavyBlur,
        'lightOpacityDark': lightOpacityDark,
        'lightOpacityLight': lightOpacityLight,
        'mediumOpacityDark': mediumOpacityDark,
        'mediumOpacityLight': mediumOpacityLight,
        'heavyOpacityDark': heavyOpacityDark,
        'heavyOpacityLight': heavyOpacityLight,
        'borderOpacityDark': borderOpacityDark,
        'borderOpacityLight': borderOpacityLight,
        'borderWidth': borderWidth,
        'shadowBlur': shadowBlur,
        'shadowOffsetX': shadowOffset.dx,
        'shadowOffsetY': shadowOffset.dy,
        'shadowOpacityDark': shadowOpacityDark,
        'shadowOpacityLight': shadowOpacityLight,
        'pressScale': pressScale,
        'refractionIndex': refractionIndex,
        'refractionWidth': refractionWidth,
        'dispersion': dispersion,
        'saturation': saturation,
      };

  /// 从映射构造,缺失字段使用与 [standard] 相同的默认值。
  factory NoraGlassTokens.fromJson(Map<String, dynamic> json) => NoraGlassTokens(
        lightBlur: (json['lightBlur'] as num?)?.toDouble() ?? 10.0,
        mediumBlur: (json['mediumBlur'] as num?)?.toDouble() ?? 20.0,
        heavyBlur: (json['heavyBlur'] as num?)?.toDouble() ?? 30.0,
        lightOpacityDark: (json['lightOpacityDark'] as num?)?.toDouble() ?? 0.65,
        lightOpacityLight: (json['lightOpacityLight'] as num?)?.toDouble() ?? 0.7,
        mediumOpacityDark: (json['mediumOpacityDark'] as num?)?.toDouble() ?? 0.75,
        mediumOpacityLight: (json['mediumOpacityLight'] as num?)?.toDouble() ?? 0.85,
        heavyOpacityDark: (json['heavyOpacityDark'] as num?)?.toDouble() ?? 0.8,
        heavyOpacityLight: (json['heavyOpacityLight'] as num?)?.toDouble() ?? 0.9,
        borderOpacityDark: (json['borderOpacityDark'] as num?)?.toDouble() ?? 0.1,
        borderOpacityLight: (json['borderOpacityLight'] as num?)?.toDouble() ?? 0.5,
        borderWidth: (json['borderWidth'] as num?)?.toDouble() ?? 0.5,
        shadowBlur: (json['shadowBlur'] as num?)?.toDouble() ?? 24.0,
        shadowOffset: Offset(
          (json['shadowOffsetX'] as num?)?.toDouble() ?? 0,
          (json['shadowOffsetY'] as num?)?.toDouble() ?? 8,
        ),
        shadowOpacityDark: (json['shadowOpacityDark'] as num?)?.toDouble() ?? 0.3,
        shadowOpacityLight: (json['shadowOpacityLight'] as num?)?.toDouble() ?? 0.08,
        pressScale: (json['pressScale'] as num?)?.toDouble() ?? 0.96,
        refractionIndex: (json['refractionIndex'] as num?)?.toDouble() ?? 1.045,
        refractionWidth: (json['refractionWidth'] as num?)?.toDouble() ?? 16.0,
        dispersion: (json['dispersion'] as num?)?.toDouble() ?? 0.65,
        saturation: (json['saturation'] as num?)?.toDouble() ?? 1.12,
      );
}
