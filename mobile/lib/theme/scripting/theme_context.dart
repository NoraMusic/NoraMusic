import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'audio_data_provider.dart';
import 'playback_state_provider.dart';
import 'system_info_provider.dart';
import '../rendering/particle_system.dart';
import '../rendering/shader_effect.dart';
import '../rendering/audio_visualizer.dart';

/// 主题脚本的运行时上下文
///
/// 提供主题脚本访问应用状态、资源加载和渲染工具的能力。
/// 所有方法都是异步安全的，可以在脚本中调用。
abstract class ThemeContext {
  // ========== 资源加载 ==========

  /// 从主题包中加载图片
  ///
  /// [path] 相对于主题包根目录的路径，例如 'assets/images/star.png'
  /// 返回解码后的图片对象，可用于 Canvas 绘制
  Future<ui.Image> loadImage(String path);

  /// 从主题包中加载任意资源文件
  ///
  /// [path] 相对于主题包根目录的路径
  /// 返回原始字节数据
  Future<ByteData> loadAsset(String path);

  /// 从主题包中加载音频文件
  ///
  /// [path] 相对于主题包根目录的路径
  /// 返回音频字节数据（可用于音效播放）
  Future<ByteData> loadAudio(String path);

  // ========== 状态提供者 ==========

  /// 音频数据提供者
  ///
  /// 提供实时音频频谱、波形、能量等数据
  /// 可用于音频可视化和响应式效果
  AudioDataProvider get audio;

  /// 播放状态提供者
  ///
  /// 提供当前播放状态、曲目信息、进度等
  PlaybackStateProvider get playback;

  /// 系统信息提供者
  ///
  /// 提供系统时间、屏幕尺寸、设备信息等
  SystemInfoProvider get system;

  // ========== 渲染工具（Phase 3）==========

  /// 创建粒子系统
  ///
  /// [config] 粒子系统配置（纹理、数量、生命周期等）
  /// 返回可控制的粒子系统实例
  ParticleSystem createParticles(ParticleConfig config);

  /// 创建 Shader 效果
  ///
  /// [fragmentPath] Fragment Shader 文件路径（相对于主题包）
  /// 返回可配置的 Shader 效果实例
  Future<ShaderEffect> createShader(String fragmentPath);

  /// 创建音频可视化组件
  ///
  /// [style] 可视化样式：'bars', 'circle', 'wave'
  /// [options] 可选配置（颜色、大小等）
  /// 返回音频可视化 Widget
  Widget createVisualizer({
    required String style,
    Map<String, dynamic>? options,
  });

  // ========== 组件注册（Phase 4）==========

  /// 注册自定义 Widget
  ///
  /// [id] 组件 ID，例如 'player_page', 'now_playing_bar'
  /// [builder] Widget 构建器
  void registerWidget(String id, WidgetBuilder builder);

  /// 替换已存在的 Widget
  ///
  /// 与 registerWidget 类似，但用于覆盖已注册的组件
  void replaceWidget(String id, WidgetBuilder builder);

  // ========== 主题包信息 ==========

  /// 当前主题包的根目录路径
  String get themeDirectory;

  /// 当前主题的 ID
  String get themeId;

  /// 当前主题的版本
  String get themeVersion;
}

/// ThemeContext 的具体实现
///
/// 由主题加载器创建，连接到应用的各个服务
class ThemeContextImpl implements ThemeContext {
  ThemeContextImpl({
    required this.themeDirectory,
    required this.themeId,
    required this.themeVersion,
    required AudioDataProvider audioProvider,
    required PlaybackStateProvider playbackProvider,
    required SystemInfoProvider systemProvider,
  })  : _audioProvider = audioProvider,
        _playbackProvider = playbackProvider,
        _systemProvider = systemProvider;

  @override
  final String themeDirectory;

  @override
  final String themeId;

  @override
  final String themeVersion;

  final AudioDataProvider _audioProvider;
  final PlaybackStateProvider _playbackProvider;
  final SystemInfoProvider _systemProvider;

  // 组件注册表（Phase 4）
  final Map<String, WidgetBuilder> _customComponents = {};

  // 资源缓存
  final Map<String, ui.Image> _imageCache = {};
  final Map<String, ByteData> _assetCache = {};

  @override
  AudioDataProvider get audio => _audioProvider;

  @override
  PlaybackStateProvider get playback => _playbackProvider;

  @override
  SystemInfoProvider get system => _systemProvider;

  @override
  Future<ui.Image> loadImage(String path) async {
    // 检查缓存
    if (_imageCache.containsKey(path)) {
      return _imageCache[path]!;
    }

    // 加载图片
    final fullPath = '$themeDirectory/$path';
    final bytes = await _loadFile(fullPath);
    final codec = await ui.instantiateImageCodec(bytes.buffer.asUint8List());
    final frame = await codec.getNextFrame();

    // 缓存
    _imageCache[path] = frame.image;
    return frame.image;
  }

  @override
  Future<ByteData> loadAsset(String path) async {
    // 检查缓存
    if (_assetCache.containsKey(path)) {
      return _assetCache[path]!;
    }

    // 加载资源
    final fullPath = '$themeDirectory/$path';
    final bytes = await _loadFile(fullPath);

    // 缓存
    _assetCache[path] = bytes;
    return bytes;
  }

  @override
  Future<ByteData> loadAudio(String path) async {
    // 音频文件通常较大，不缓存
    final fullPath = '$themeDirectory/$path';
    return await _loadFile(fullPath);
  }

  Future<ByteData> _loadFile(String path) async {
    final file = File(path);
    if (!await file.exists()) {
      throw Exception('File not found: $path');
    }
    final bytes = await file.readAsBytes();
    return ByteData.sublistView(bytes);
  }

  @override
  ParticleSystem createParticles(ParticleConfig config) {
    return ParticleSystem(config: config);
  }

  /// 从配置 Map 创建粒子系统（用于 Lua）
  Future<ParticleSystem> createParticlesFromMap(
      Map<String, dynamic> options) async {
    // 解析纹理路径
    ui.Image? texture;
    if (options['texture'] is String) {
      texture = await loadImage(options['texture']);
    }

    // 解析颜色
    final color = _parseColor(options['color']) ?? Colors.white;

    // 解析重力
    final gravityX = (options['gravityX'] as num?)?.toDouble() ?? 0.0;
    final gravityY = (options['gravityY'] as num?)?.toDouble() ?? 0.0;
    final gravity = Offset(gravityX, gravityY);

    // 解析生命周期
    final lifetimeMs = (options['lifetime'] as num?)?.toDouble() ?? 5.0;
    final lifetime = Duration(milliseconds: (lifetimeMs * 1000).toInt());

    // 解析混合模式
    final blendModeStr = options['blendMode'] as String?;
    final blendMode = _parseBlendMode(blendModeStr) ?? BlendMode.srcOver;

    final config = ParticleConfig(
      texture: texture,
      count: (options['count'] as int?) ?? 100,
      lifetime: lifetime,
      minSize: (options['minSize'] as num?)?.toDouble() ?? 2.0,
      maxSize: (options['maxSize'] as num?)?.toDouble() ?? 5.0,
      minSpeed: (options['minSpeed'] as num?)?.toDouble() ?? 10.0,
      maxSpeed: (options['maxSpeed'] as num?)?.toDouble() ?? 50.0,
      directionMin: (options['directionMin'] as num?)?.toDouble() ?? 0.0,
      directionMax: (options['directionMax'] as num?)?.toDouble() ?? 360.0,
      minOpacity: (options['minOpacity'] as num?)?.toDouble() ?? 0.3,
      maxOpacity: (options['maxOpacity'] as num?)?.toDouble() ?? 1.0,
      gravity: gravity,
      color: color,
      blendMode: blendMode,
      emitRate: (options['emitRate'] as num?)?.toDouble() ?? 10.0,
    );

    return ParticleSystem(config: config);
  }

  BlendMode? _parseBlendMode(String? mode) {
    if (mode == null) return null;
    switch (mode.toLowerCase()) {
      case 'add':
      case 'plus':
        return BlendMode.plus;
      case 'multiply':
        return BlendMode.multiply;
      case 'screen':
        return BlendMode.screen;
      case 'overlay':
        return BlendMode.overlay;
      default:
        return BlendMode.srcOver;
    }
  }

  @override
  Future<ShaderEffect> createShader(String fragmentPath) async {
    final fullPath = '$themeDirectory/$fragmentPath';
    final effect = ShaderEffect();
    await effect.init(fullPath);
    return effect;
  }

  @override
  Widget createVisualizer({
    required String style,
    Map<String, dynamic>? options,
  }) {
    // 解析样式
    final visualizerStyle = switch (style.toLowerCase()) {
      'bars' => VisualizerStyle.bars,
      'circle' => VisualizerStyle.circle,
      'wave' => VisualizerStyle.wave,
      _ => throw ArgumentError('Unknown visualizer style: $style'),
    };

    // 解析选项
    final color = _parseColor(options?['color']) ?? const Color(0xFF2196F3);
    final secondaryColor = _parseColor(options?['secondaryColor']);
    final barWidth = (options?['barWidth'] as num?)?.toDouble() ?? 4.0;
    final barCount = (options?['barCount'] as int?) ?? 64;
    final smoothing = (options?['smoothing'] as num?)?.toDouble() ?? 0.7;
    final showPeaks = (options?['showPeaks'] as bool?) ?? true;
    final mirror = (options?['mirror'] as bool?) ?? false;
    final strokeWidth = (options?['strokeWidth'] as num?)?.toDouble() ?? 2.0;

    return AudioVisualizer(
      audioProvider: _audioProvider,
      style: visualizerStyle,
      color: color,
      secondaryColor: secondaryColor,
      barWidth: barWidth,
      barCount: barCount,
      smoothing: smoothing,
      showPeaks: showPeaks,
      mirror: mirror,
      strokeWidth: strokeWidth,
    );
  }

  Color? _parseColor(dynamic value) {
    if (value == null) return null;
    if (value is int) return Color(value);
    if (value is String) {
      // 支持 #RRGGBB 或 #AARRGGBB 格式
      final hex = value.replaceFirst('#', '');
      if (hex.length == 6) {
        return Color(int.parse('FF$hex', radix: 16));
      } else if (hex.length == 8) {
        return Color(int.parse(hex, radix: 16));
      }
    }
    return null;
  }

  @override
  void registerWidget(String id, WidgetBuilder builder) {
    _customComponents[id] = builder;
  }

  @override
  void replaceWidget(String id, WidgetBuilder builder) {
    _customComponents[id] = builder;
  }

  /// 检查是否有自定义组件
  bool hasCustomWidget(String id) {
    return _customComponents.containsKey(id);
  }

  /// 构建自定义组件
  Widget buildWidget(String id, BuildContext context) {
    final builder = _customComponents[id];
    if (builder == null) {
      throw Exception('No custom widget registered for id: $id');
    }
    return builder(context);
  }

  /// 清理资源
  void dispose() {
    _imageCache.clear();
    _assetCache.clear();
    _customComponents.clear();
  }
}
