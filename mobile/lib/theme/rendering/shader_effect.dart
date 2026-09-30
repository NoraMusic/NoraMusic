import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Shader 效果
///
/// 封装 Fragment Shader 的加载、配置和渲染
class ShaderEffect {
  ShaderEffect();

  ui.FragmentProgram? _program;
  ui.FragmentShader? _shader;
  bool _isInitialized = false;

  /// 是否已初始化
  bool get isInitialized => _isInitialized;

  /// 初始化 Shader
  ///
  /// [assetPath] Shader 文件路径（相对于 assets）
  Future<void> init(String assetPath) async {
    try {
      _program = await ui.FragmentProgram.fromAsset(assetPath);
      _shader = _program!.fragmentShader();
      _isInitialized = true;
    } catch (e) {
      debugPrint('Failed to load shader from $assetPath: $e');
      _isInitialized = false;
    }
  }

  /// 设置浮点数 uniform
  ///
  /// [index] uniform 索引（从 0 开始）
  /// [value] 浮点数值
  void setFloat(int index, double value) {
    if (!_isInitialized || _shader == null) return;
    _shader!.setFloat(index, value);
  }

  /// 设置 vec2 uniform
  void setVec2(int index, double x, double y) {
    if (!_isInitialized || _shader == null) return;
    _shader!.setFloat(index, x);
    _shader!.setFloat(index + 1, y);
  }

  /// 设置 vec3 uniform
  void setVec3(int index, double x, double y, double z) {
    if (!_isInitialized || _shader == null) return;
    _shader!.setFloat(index, x);
    _shader!.setFloat(index + 1, y);
    _shader!.setFloat(index + 2, z);
  }

  /// 设置 vec4 uniform
  void setVec4(int index, double x, double y, double z, double w) {
    if (!_isInitialized || _shader == null) return;
    _shader!.setFloat(index, x);
    _shader!.setFloat(index + 1, y);
    _shader!.setFloat(index + 2, z);
    _shader!.setFloat(index + 3, w);
  }

  /// 设置 Color uniform（作为 vec4）
  void setColor(int index, Color color) {
    if (!_isInitialized || _shader == null) return;
    _shader!.setFloat(index, color.red / 255.0);
    _shader!.setFloat(index + 1, color.green / 255.0);
    _shader!.setFloat(index + 2, color.blue / 255.0);
    _shader!.setFloat(index + 3, color.opacity);
  }

  /// 设置图片采样器
  void setImageSampler(int index, ui.Image image) {
    if (!_isInitialized || _shader == null) return;
    _shader!.setImageSampler(index, image);
  }

  /// 应用 Shader 到 Canvas
  ///
  /// [canvas] Canvas 对象
  /// [size] 渲染区域大小
  void apply(Canvas canvas, Size size) {
    if (!_isInitialized || _shader == null) return;

    final paint = Paint()..shader = _shader;
    canvas.drawRect(
      Offset.zero & size,
      paint,
    );
  }

  /// 获取原始 Shader 对象（用于高级用法）
  ui.FragmentShader? get shader => _shader;

  /// 释放资源
  void dispose() {
    _shader?.dispose();
    _shader = null;
    _program = null;
    _isInitialized = false;
  }
}

/// Shader 效果组件
///
/// 自动处理 Shader 的生命周期和重绘
class ShaderEffectWidget extends StatefulWidget {
  const ShaderEffectWidget({
    super.key,
    required this.shaderEffect,
    this.onUpdate,
  });

  /// Shader 效果实例
  final ShaderEffect shaderEffect;

  /// 每帧更新回调
  ///
  /// 可用于更新 uniform 参数
  /// [time] 应用启动以来的时间（秒）
  final void Function(ShaderEffect effect, double time)? onUpdate;

  @override
  State<ShaderEffectWidget> createState() => _ShaderEffectWidgetState();
}

class _ShaderEffectWidgetState extends State<ShaderEffectWidget>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  final DateTime _startTime = DateTime.now();

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(days: 365), // 无限循环
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.shaderEffect.isInitialized) {
      return const SizedBox.shrink();
    }

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        // 计算经过的时间
        final elapsed = DateTime.now().difference(_startTime).inMilliseconds / 1000.0;

        // 更新 uniform 参数
        if (widget.onUpdate != null) {
          widget.onUpdate!(widget.shaderEffect, elapsed);
        }

        return CustomPaint(
          painter: _ShaderEffectPainter(widget.shaderEffect),
          size: Size.infinite,
        );
      },
    );
  }
}

/// Shader 效果绘制器
class _ShaderEffectPainter extends CustomPainter {
  const _ShaderEffectPainter(this.shaderEffect);

  final ShaderEffect shaderEffect;

  @override
  void paint(Canvas canvas, Size size) {
    shaderEffect.apply(canvas, size);
  }

  @override
  bool shouldRepaint(_ShaderEffectPainter oldDelegate) {
    return true; // 每帧都需要重绘
  }
}

/// 常见的 Shader uniform 索引约定
///
/// 建议遵循此约定以提高主题的兼容性
class ShaderUniformIndex {
  /// 分辨率（vec2）
  static const int resolution = 0; // [0] = width, [1] = height

  /// 时间（float）
  static const int time = 2;

  /// 鼠标/触摸位置（vec2）
  static const int mouse = 3; // [3] = x, [4] = y

  /// 主颜色（vec4）
  static const int color1 = 5; // [5,6,7,8] = r,g,b,a

  /// 次颜色（vec4）
  static const int color2 = 9; // [9,10,11,12] = r,g,b,a

  /// 强度/混合因子（float）
  static const int intensity = 13;

  /// 自定义参数 1（float）
  static const int custom1 = 14;

  /// 自定义参数 2（float）
  static const int custom2 = 15;

  /// 图片采样器 0
  static const int sampler0 = 0;

  /// 图片采样器 1
  static const int sampler1 = 1;
}

/// Shader 辅助工具
class ShaderUtils {
  /// 从颜色创建 vec4 值列表
  static List<double> colorToVec4(Color color) {
    return [
      color.red / 255.0,
      color.green / 255.0,
      color.blue / 255.0,
      color.opacity,
    ];
  }

  /// 从 Size 创建 vec2 值列表
  static List<double> sizeToVec2(Size size) {
    return [size.width, size.height];
  }

  /// 从 Offset 创建 vec2 值列表
  static List<double> offsetToVec2(Offset offset) {
    return [offset.dx, offset.dy];
  }
}
