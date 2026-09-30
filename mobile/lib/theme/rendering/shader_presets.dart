import 'package:flutter/material.dart';
import 'shader_effect.dart';

/// Shader 预设库
///
/// 提供常用的 Shader 效果预设，方便主题快速使用
class ShaderPresets {
  ShaderPresets._();

  // ========== Shader 路径 ==========

  /// 渐变 Shader
  static const String gradient = 'shaders/gradient.frag';

  /// 音频响应 Shader
  static const String audioReactive = 'shaders/audio_reactive.frag';

  /// 涟漪效果 Shader
  static const String ripple = 'shaders/ripple.frag';

  /// 星云效果 Shader
  static const String nebula = 'shaders/nebula.frag';

  // ========== 预设配置 ==========

  /// 蓝色到紫色渐变配置
  static Map<String, dynamic> blueGradient({double angle = 0.0}) => {
        'uColor1': const Color(0xFF2196F3), // 蓝色
        'uColor2': const Color(0xFF9C27B0), // 紫色
        'uAngle': angle,
      };

  /// 日落渐变配置
  static Map<String, dynamic> sunsetGradient({double angle = 1.5708}) => {
        'uColor1': const Color(0xFFFF6B35), // 橙色
        'uColor2': const Color(0xFFE91E63), // 粉色
        'uAngle': angle, // 默认垂直
      };

  /// 夜空渐变配置
  static Map<String, dynamic> nightGradient({double angle = 0.0}) => {
        'uColor1': const Color(0xFF0A0A0A), // 深黑
        'uColor2': const Color(0xFF1A237E), // 深蓝
        'uAngle': angle,
      };

  /// 音频响应默认配置
  static Map<String, dynamic> audioReactiveConfig({
    Color baseColor = Colors.blue,
  }) =>
      {
        'uBaseColor': baseColor,
      };

  /// 涟漪效果配置
  static Map<String, dynamic> rippleConfig({
    Offset center = const Offset(0.5, 0.5),
    Color color = Colors.blue,
    double speed = 0.3,
    double frequency = 20.0,
    double amplitude = 0.5,
  }) =>
      {
        'uCenter': center,
        'uColor': color,
        'uSpeed': speed,
        'uFrequency': frequency,
        'uAmplitude': amplitude,
      };

  /// 星云效果配置
  static Map<String, dynamic> nebulaConfig({
    Color color1 = const Color(0xFF2196F3), // 蓝色
    Color color2 = const Color(0xFF9C27B0), // 紫色
    Color color3 = const Color(0xFFE91E63), // 粉色
    double density = 2.0,
    double speed = 1.0,
  }) =>
      {
        'uColor1': color1,
        'uColor2': color2,
        'uColor3': color3,
        'uDensity': density,
        'uSpeed': speed,
      };

  /// 宇宙星云配置（深空主题）
  static Map<String, dynamic> cosmicNebula() => nebulaConfig(
        color1: const Color(0xFF0D47A1), // 深蓝
        color2: const Color(0xFF4A148C), // 深紫
        color3: const Color(0xFF880E4F), // 深粉
        density: 3.0,
        speed: 0.5,
      );

  /// 火焰星云配置（热情主题）
  static Map<String, dynamic> fireNebula() => nebulaConfig(
        color1: const Color(0xFFFF6F00), // 深橙
        color2: const Color(0xFFE65100), // 红橙
        color3: const Color(0xFFFFD600), // 黄色
        density: 2.5,
        speed: 1.5,
      );

  /// 翡翠星云配置（自然主题）
  static Map<String, dynamic> emeraldNebula() => nebulaConfig(
        color1: const Color(0xFF004D40), // 深青
        color2: const Color(0xFF00695C), // 青绿
        color3: const Color(0xFF00897B), // 翡翠绿
        density: 2.0,
        speed: 0.8,
      );

  // ========== 辅助方法 ==========

  /// 应用配置到 Shader 效果
  static void applyConfig(ShaderEffect effect, Map<String, dynamic> config) {
    // 注意：由于 ShaderEffect 使用索引而不是名称，
    // 这个方法需要预定义的索引映射
    // 目前这是一个占位符实现
    debugPrint('⚠️ ShaderPresets.applyConfig: Index mapping not implemented');
  }

  /// 从预设名称获取 Shader 路径
  static String? getShaderPath(String presetName) {
    switch (presetName.toLowerCase()) {
      case 'gradient':
        return gradient;
      case 'audioreactive':
      case 'audio_reactive':
        return audioReactive;
      case 'ripple':
        return ripple;
      case 'nebula':
        return nebula;
      default:
        return null;
    }
  }

  /// 从预设名称获取默认配置
  static Map<String, dynamic>? getDefaultConfig(String presetName) {
    switch (presetName.toLowerCase()) {
      case 'gradient':
        return blueGradient();
      case 'audioreactive':
      case 'audio_reactive':
        return audioReactiveConfig();
      case 'ripple':
        return rippleConfig();
      case 'nebula':
        return nebulaConfig();
      default:
        return null;
    }
  }
}
