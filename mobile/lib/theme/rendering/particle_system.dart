import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// 粒子对象池
class ParticlePool {
  ParticlePool({this.maxSize = 1000});

  final int maxSize;
  final List<Particle> _pool = [];

  /// 获取一个粒子（复用或新建）
  Particle acquire({
    required Offset position,
    required Offset velocity,
    required double lifetime,
    required double size,
    required double opacity,
  }) {
    if (_pool.isNotEmpty) {
      final particle = _pool.removeLast();
      particle.reset(
        position: position,
        velocity: velocity,
        lifetime: lifetime,
        size: size,
        opacity: opacity,
      );
      return particle;
    }
    return Particle(
      position: position,
      velocity: velocity,
      lifetime: lifetime,
      size: size,
      opacity: opacity,
    );
  }

  /// 归还粒子到池中
  void release(Particle particle) {
    if (_pool.length < maxSize) {
      _pool.add(particle);
    }
  }

  /// 批量归还
  void releaseAll(List<Particle> particles) {
    for (final particle in particles) {
      release(particle);
    }
  }

  /// 清空对象池
  void clear() {
    _pool.clear();
  }
}

/// 粒子配置
class ParticleConfig {
  const ParticleConfig({
    this.texture,
    this.count = 100,
    this.lifetime = const Duration(seconds: 5),
    this.minSize = 2.0,
    this.maxSize = 5.0,
    this.minSpeed = 10.0,
    this.maxSpeed = 50.0,
    this.directionMin = 0.0,
    this.directionMax = 360.0,
    this.minOpacity = 0.3,
    this.maxOpacity = 1.0,
    this.gravity = Offset.zero,
    this.color = Colors.white,
    this.blendMode = BlendMode.srcOver,
    this.emitRate = 10.0,
  });

  /// 粒子纹理
  final ui.Image? texture;

  /// 最大粒子数量
  final int count;

  /// 粒子生命周期
  final Duration lifetime;

  /// 最小粒子大小
  final double minSize;

  /// 最大粒子大小
  final double maxSize;

  /// 最小速度（像素/秒）
  final double minSpeed;

  /// 最大速度（像素/秒）
  final double maxSpeed;

  /// 最小发射方向（度）
  final double directionMin;

  /// 最大发射方向（度）
  final double directionMax;

  /// 最小不透明度
  final double minOpacity;

  /// 最大不透明度
  final double maxOpacity;

  /// 重力加速度（像素/秒²）
  final Offset gravity;

  /// 粒子颜色
  final Color color;

  /// 混合模式
  final BlendMode blendMode;

  /// 发射速率（粒子/秒）
  final double emitRate;

  ParticleConfig copyWith({
    ui.Image? texture,
    int? count,
    Duration? lifetime,
    double? minSize,
    double? maxSize,
    double? minSpeed,
    double? maxSpeed,
    double? directionMin,
    double? directionMax,
    double? minOpacity,
    double? maxOpacity,
    Offset? gravity,
    Color? color,
    BlendMode? blendMode,
    double? emitRate,
  }) {
    return ParticleConfig(
      texture: texture ?? this.texture,
      count: count ?? this.count,
      lifetime: lifetime ?? this.lifetime,
      minSize: minSize ?? this.minSize,
      maxSize: maxSize ?? this.maxSize,
      minSpeed: minSpeed ?? this.minSpeed,
      maxSpeed: maxSpeed ?? this.maxSpeed,
      directionMin: directionMin ?? this.directionMin,
      directionMax: directionMax ?? this.directionMax,
      minOpacity: minOpacity ?? this.minOpacity,
      maxOpacity: maxOpacity ?? this.maxOpacity,
      gravity: gravity ?? this.gravity,
      color: color ?? this.color,
      blendMode: blendMode ?? this.blendMode,
      emitRate: emitRate ?? this.emitRate,
    );
  }
}

/// 单个粒子
class Particle {
  Particle({
    required this.position,
    required this.velocity,
    required this.lifetime,
    required this.size,
    required this.opacity,
  }) : age = 0.0;

  /// 位置
  Offset position;

  /// 速度（像素/秒）
  Offset velocity;

  /// 生命周期（秒）
  double lifetime;

  /// 当前年龄（秒）
  double age;

  /// 大小
  double size;

  /// 不透明度
  double opacity;

  /// 是否已死亡
  bool get isDead => age >= lifetime;

  /// 当前生命周期进度（0.0 - 1.0）
  double get lifeProgress => (age / lifetime).clamp(0.0, 1.0);

  /// 更新粒子状态
  void update(double dt, Offset gravity) {
    age += dt;
    velocity += gravity * dt;
    position += velocity * dt;
  }

  /// 重置粒子状态（用于对象池复用）
  void reset({
    required Offset position,
    required Offset velocity,
    required double lifetime,
    required double size,
    required double opacity,
  }) {
    this.position = position;
    this.velocity = velocity;
    this.lifetime = lifetime;
    this.size = size;
    this.opacity = opacity;
    age = 0.0;
  }
}

/// 粒子系统
class ParticleSystem {
  ParticleSystem({required this.config})
      : _particles = [],
        _random = Random(),
        _emitAccumulator = 0.0,
        _pool = ParticlePool();

  final ParticleConfig config;
  final List<Particle> _particles;
  final Random _random;
  final ParticlePool _pool;
  double _emitAccumulator;

  /// 发射位置
  Offset emitPosition = Offset.zero;

  /// 是否正在发射
  bool isEmitting = false;

  /// 纹理（可动态设置）
  ui.Image? texture;

  /// 当前粒子数量
  int get particleCount => _particles.length;

  /// 发射指定数量的粒子
  void emit({int count = 1}) {
    for (int i = 0; i < count && _particles.length < config.count; i++) {
      _particles.add(_createParticle());
    }
  }

  /// 开始持续发射
  void startEmitting() {
    isEmitting = true;
  }

  /// 停止发射
  void stopEmitting() {
    isEmitting = false;
  }

  /// 清除所有粒子
  void clear() {
    _pool.releaseAll(_particles);
    _particles.clear();
  }

  /// 加载纹理
  Future<void> loadTexture(String path) async {
    // 由外部提供纹理加载逻辑
    // ThemeContext 会调用此方法设置纹理
  }

  /// 设置纹理
  void setTexture(ui.Image? image) {
    texture = image;
  }

  /// 释放资源
  void dispose() {
    clear();
    _pool.clear();
    texture?.dispose();
  }

  /// 更新粒子系统
  void update(double dt) {
    // 持续发射
    if (isEmitting && _particles.length < config.count) {
      _emitAccumulator += dt * config.emitRate;
      final toEmit = _emitAccumulator.floor();
      if (toEmit > 0) {
        emit(count: toEmit);
        _emitAccumulator -= toEmit;
      }
    }

    // 更新所有粒子
    for (final particle in _particles) {
      particle.update(dt, config.gravity);
    }

    // 移除死亡的粒子并归还到对象池
    final deadParticles = <Particle>[];
    _particles.removeWhere((p) {
      if (p.isDead) {
        deadParticles.add(p);
        return true;
      }
      return false;
    });
    _pool.releaseAll(deadParticles);
  }

  /// 渲染粒子系统
  void render(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = config.color
      ..blendMode = config.blendMode;

    // 优先使用实例纹理，否则使用配置纹理
    final activeTexture = texture ?? config.texture;

    for (final particle in _particles) {
      // 计算淡入淡出效果
      final fadeIn = (particle.lifeProgress * 5).clamp(0.0, 1.0);
      final fadeOut = (1.0 - particle.lifeProgress * 2).clamp(0.0, 1.0);
      final fade = fadeIn * fadeOut;
      final opacity = particle.opacity * fade;

      paint.color = config.color.withOpacity(opacity);

      if (activeTexture != null) {
        // 绘制纹理
        canvas.save();
        canvas.translate(particle.position.dx, particle.position.dy);
        canvas.scale(particle.size / activeTexture.width);
        canvas.drawImage(activeTexture, Offset.zero, paint);
        canvas.restore();
      } else {
        // 绘制圆形
        canvas.drawCircle(
          particle.position,
          particle.size,
          paint,
        );
      }
    }
  }

  /// 创建新粒子
  Particle _createParticle() {
    // 随机方向（角度转弧度）
    final directionDeg = _randomRange(
      config.directionMin,
      config.directionMax,
    );
    final directionRad = directionDeg * pi / 180.0;

    // 随机速度
    final speed = _randomRange(config.minSpeed, config.maxSpeed);
    final velocity = Offset(
      cos(directionRad) * speed,
      sin(directionRad) * speed,
    );

    // 从对象池获取粒子
    return _pool.acquire(
      position: emitPosition,
      velocity: velocity,
      lifetime: config.lifetime.inMilliseconds / 1000.0,
      size: _randomRange(config.minSize, config.maxSize),
      opacity: _randomRange(config.minOpacity, config.maxOpacity),
    );
  }

  /// 生成范围内的随机数
  double _randomRange(double min, double max) {
    return min + _random.nextDouble() * (max - min);
  }
}

/// 粒子系统组件
class ParticleSystemWidget extends StatefulWidget {
  const ParticleSystemWidget({
    super.key,
    required this.particleSystem,
  });

  final ParticleSystem particleSystem;

  @override
  State<ParticleSystemWidget> createState() => _ParticleSystemWidgetState();
}

class _ParticleSystemWidgetState extends State<ParticleSystemWidget>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  DateTime _lastUpdateTime = DateTime.now();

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
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        // 计算时间增量
        final now = DateTime.now();
        final dt = now.difference(_lastUpdateTime).inMilliseconds / 1000.0;
        _lastUpdateTime = now;

        // 更新粒子系统
        widget.particleSystem.update(dt);

        return CustomPaint(
          painter: _ParticleSystemPainter(widget.particleSystem),
          size: Size.infinite,
        );
      },
    );
  }
}

/// 粒子系统绘制器
class _ParticleSystemPainter extends CustomPainter {
  const _ParticleSystemPainter(this.particleSystem);

  final ParticleSystem particleSystem;

  @override
  void paint(Canvas canvas, Size size) {
    particleSystem.render(canvas, size);
  }

  @override
  bool shouldRepaint(_ParticleSystemPainter oldDelegate) {
    return true; // 每帧都需要重绘
  }
}
