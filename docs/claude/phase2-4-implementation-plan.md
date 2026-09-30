# Phase 2-4 实施计划

## 📋 总览

### 目标
实施主题系统的高级功能：脚本系统、高级渲染、组件替换

### 时间估算
- Phase 2（脚本系统）：2 周
- Phase 3（高级渲染）：3 周
- Phase 4（组件替换）：1 周
- **总计：6 周**

### 技术栈选择

| Phase | 功能 | 技术方案 |
|-------|------|---------|
| Phase 2 | 脚本系统 | **Lua** (dart_lua) + 预编译 Dart 插件 |
| Phase 3 | 粒子系统 | CustomPainter + 对象池优化 |
| Phase 3 | Shader | Flutter FragmentShader (GLSL) |
| Phase 3 | 音频可视化 | just_audio + FFT (flutter_fft) |
| Phase 4 | 组件替换 | Widget 注册表 + Builder 模式 |

---

## 🎯 Phase 2: 脚本系统（2 周）

### Week 1: 基础架构

#### Day 1-2: ThemeContext API 设计
**文件**: `lib/theme/scripting/theme_context.dart`

```dart
// 核心接口
abstract class ThemeContext {
  // 资源加载
  Future<ui.Image> loadImage(String path);
  Future<ByteData> loadAsset(String path);
  
  // 音频数据
  AudioDataProvider get audio;
  
  // 播放状态
  PlaybackStateProvider get playback;
  
  // 系统信息
  SystemInfoProvider get system;
  
  // 渲染工具（Phase 3）
  ParticleSystem createParticles(ParticleConfig config);
  ShaderEffect createShader(String fragmentPath);
  
  // 组件注册（Phase 4）
  void registerWidget(String id, WidgetBuilder builder);
}
```

**任务**:
- [ ] 定义完整的 API 接口
- [ ] 实现基础的 ThemeContextImpl
- [ ] 添加资源加载方法
- [ ] 单元测试

#### Day 3-4: Lua 运行时集成
**文件**: `lib/theme/scripting/lua_runtime.dart`

**依赖**: `dart_lua: ^0.1.0`

```dart
class LuaThemeRuntime {
  late LuaState _lua;
  
  Future<void> init(String scriptPath) async {
    _lua = LuaState.newState();
    _lua.openLibs();
    
    // 绑定 Theme API
    _bindThemeAPI();
    
    // 加载脚本
    await _loadScript(scriptPath);
  }
  
  void _bindThemeAPI() {
    // context.playback.isPlaying
    // context.audio.getSpectrum()
    // context.system.time
  }
  
  void callHook(String hookName, Map<String, dynamic> params) {
    // onLoad, onUpdate, onTrackChange
  }
}
```

**任务**:
- [ ] 集成 dart_lua 包
- [ ] 实现 Lua 状态管理
- [ ] 绑定基础 API（playback, system）
- [ ] 实现生命周期钩子调用
- [ ] 错误处理和日志

#### Day 5: 生命周期钩子系统
**文件**: `lib/theme/scripting/lifecycle_hooks.dart`

```dart
enum ThemeHook {
  onLoad,           // 主题加载时
  onUpdate,         // 每帧更新
  onTrackChange,    // 曲目切换
  onPlayStateChange,// 播放状态改变
  onDispose,        // 主题卸载
}

class ThemeLifecycle {
  void callHook(ThemeHook hook, Map<String, dynamic> params);
  void registerHook(ThemeHook hook, Function callback);
}
```

**任务**:
- [ ] 定义钩子枚举
- [ ] 实现钩子注册和调用
- [ ] 集成到 ThemeController
- [ ] 测试钩子触发时机

### Week 2: API 绑定和示例

#### Day 6-7: PlaybackStateProvider 实现
**文件**: `lib/theme/scripting/playback_provider.dart`

```dart
class PlaybackStateProviderImpl implements PlaybackStateProvider {
  final PlaybackController _controller;
  
  @override
  bool get isPlaying => _controller.isPlaying;
  
  @override
  Duration get position => _controller.position;
  
  @override
  Track get currentTrack => _controller.currentTrack;
  
  @override
  Stream<PlaybackState> get onStateChange => _controller.stateStream;
}
```

**任务**:
- [ ] 实现 PlaybackStateProvider
- [ ] 连接到现有的 PlaybackController
- [ ] 暴露播放状态、曲目信息
- [ ] 实现事件流（onStateChange, onTrackChange）

#### Day 8-9: SystemInfoProvider 实现
**文件**: `lib/theme/scripting/system_provider.dart`

```dart
class SystemInfoProviderImpl implements SystemInfoProvider {
  @override
  DateTime get time => DateTime.now();
  
  @override
  double get devicePixelRatio => WidgetsBinding.instance.window.devicePixelRatio;
  
  @override
  Size get screenSize => WidgetsBinding.instance.window.physicalSize;
  
  @override
  Brightness get brightness => WidgetsBinding.instance.window.platformBrightness;
}
```

**任务**:
- [ ] 实现 SystemInfoProvider
- [ ] 暴露系统时间、屏幕信息
- [ ] 暴露设备信息（像素比、亮度）

#### Day 10: Lua 脚本示例和测试
**文件**: `assets/themes/test-lua-theme.noratheme/scripts/main.lua`

```lua
-- 示例：根据播放状态改变背景颜色
function onLoad(context)
    print("Theme loaded!")
end

function onUpdate(dt, context)
    -- 每帧更新
    local time = context.system.time
    -- 更新动画
end

function onTrackChange(track, context)
    print("Track changed: " .. track.name)
    -- 根据曲目信息调整主题
end

function onPlayStateChange(isPlaying, context)
    if isPlaying then
        print("Playing")
    else
        print("Paused")
    end
end
```

**任务**:
- [ ] 创建测试主题包（带 Lua 脚本）
- [ ] 编写示例脚本
- [ ] 集成测试：加载、钩子触发
- [ ] 性能测试：脚本执行不阻塞 UI

#### 交付物
- ✅ ThemeContext API 完整实现
- ✅ Lua 运行时集成
- ✅ 生命周期钩子系统
- ✅ PlaybackStateProvider
- ✅ SystemInfoProvider
- ✅ 测试主题包
- ✅ API 文档

---

## 🎨 Phase 3: 高级渲染（3 周）

### Week 3: 粒子系统

#### Day 11-13: 粒子引擎核心
**文件**: `lib/theme/rendering/particle_system.dart`

```dart
class Particle {
  Vector2 position;
  Vector2 velocity;
  double lifetime;
  double age;
  double size;
  Color color;
  double opacity;
  
  void update(double dt) {
    position += velocity * dt;
    age += dt;
    // 应用重力、阻力
  }
  
  bool get isDead => age >= lifetime;
}

class ParticleSystem {
  final List<Particle> _particles = [];
  final ParticleConfig config;
  ui.Image? texture;
  
  void emit({int count = 1}) {
    for (int i = 0; i < count; i++) {
      _particles.add(_createParticle());
    }
  }
  
  void update(double dt) {
    _particles.removeWhere((p) => p.isDead);
    for (var particle in _particles) {
      particle.update(dt);
    }
  }
  
  void render(Canvas canvas) {
    for (var particle in _particles) {
      _drawParticle(canvas, particle);
    }
  }
}
```

**任务**:
- [ ] 实现 Particle 类（位置、速度、生命周期）
- [ ] 实现 ParticleSystem 类（发射、更新、渲染）
- [ ] 支持纹理贴图
- [ ] 支持重力、阻力、碰撞
- [ ] 对象池优化（避免频繁 GC）
- [ ] 性能测试：1000 个粒子 @ 60fps

#### Day 14: 粒子配置和 Lua 绑定
**文件**: `lib/theme/rendering/particle_config.dart`

```yaml
# theme.yaml 中的粒子配置
particles:
  systems:
    - id: stars
      texture: assets/sprites/star.png
      count: 200
      lifetime: [5.0, 10.0]
      size: [1.0, 3.0]
      speed: [0.1, 0.5]
      direction: [0, 360]
      opacity: [0.3, 1.0]
      gravity: [0, 0]
      blendMode: screen
```

```lua
-- Lua 脚本中使用粒子
function onLoad(context)
    particles = context.createParticles({
        texture = "assets/sprites/star.png",
        count = 200,
        lifetime = 5.0,
    })
end

function onUpdate(dt, context)
    particles:update(dt)
    
    -- 根据音频控制发射速率
    if context.audio.bass > 0.5 then
        particles:emit(10)
    end
end
```

**任务**:
- [ ] 定义 ParticleConfig 结构
- [ ] 从 YAML 解析粒子配置
- [ ] 绑定到 Lua API
- [ ] 创建示例（星星、烟雾）

### Week 4: Shader 和音频

#### Day 15-16: Shader 系统
**文件**: `lib/theme/rendering/shader_loader.dart`

```dart
class ShaderEffect {
  ui.FragmentProgram? program;
  ui.Shader? shader;
  
  Future<void> init(String fragmentPath) async {
    program = await ui.FragmentProgram.fromAsset(fragmentPath);
    shader = program!.fragmentShader();
  }
  
  void setFloat(int index, double value) {
    shader!.setFloat(index, value);
  }
  
  void apply(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()..shader = shader,
    );
  }
}
```

**Shader 示例**: `shaders/background.frag`

```glsl
#version 460 core
precision mediump float;

uniform vec2 uResolution;
uniform float uTime;

out vec4 fragColor;

void main() {
    vec2 uv = gl_FragCoord.xy / uResolution;
    
    // 动态渐变
    vec3 color = vec3(
        0.5 + 0.5 * sin(uTime + uv.x * 3.0),
        0.5 + 0.5 * sin(uTime + uv.y * 3.0 + 2.0),
        0.5 + 0.5 * sin(uTime + uv.x * 3.0 + 4.0)
    );
    
    fragColor = vec4(color, 1.0);
}
```

**任务**:
- [ ] 实现 ShaderEffect 类
- [ ] 加载和编译 Fragment Shader
- [ ] 传递 uniform 参数（时间、分辨率）
- [ ] 创建示例 Shader（渐变、星云、波纹）
- [ ] 绑定到 Lua API

#### Day 17-18: 音频数据采集
**文件**: `lib/theme/rendering/audio_data_provider.dart`

**依赖**: `fft: ^2.0.0` 或 `flutter_fft: ^0.1.0`

```dart
class AudioDataProviderImpl implements AudioDataProvider {
  final AudioPlayer _player;
  Float32List _spectrum = Float32List(512);
  
  @override
  Float32List getSpectrum({int fftSize = 512}) {
    // 从 just_audio 获取 PCM 数据
    // 执行 FFT
    return _spectrum;
  }
  
  @override
  double get bass {
    // 20-250 Hz 平均能量
    return _averageInRange(0, 20);
  }
  
  @override
  double get mid {
    // 250-4000 Hz
    return _averageInRange(20, 100);
  }
  
  @override
  double get treble {
    // 4000-20000 Hz
    return _averageInRange(100, 256);
  }
}
```

**任务**:
- [ ] 研究 just_audio 音频数据获取方式
- [ ] 集成 FFT 库
- [ ] 实现频谱计算
- [ ] 实现 bass/mid/treble 能量计算
- [ ] 性能优化：降采样、缓存
- [ ] 绑定到 Lua API

### Week 5: 音频可视化

#### Day 19-20: AudioVisualizer 组件
**文件**: `lib/theme/rendering/audio_visualizer.dart`

```dart
class AudioVisualizer extends StatefulWidget {
  final AudioDataProvider audioProvider;
  final VisualizerStyle style; // bars, circle, wave
  final Color color;
  
  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final spectrum = audioProvider.getSpectrum();
        return CustomPaint(
          painter: _getPainter(style, spectrum),
        );
      },
    );
  }
}

class BarVisualizerPainter extends CustomPainter {
  final Float32List spectrum;
  
  @override
  void paint(Canvas canvas, Size size) {
    // 绘制频谱柱状图
    final barWidth = size.width / spectrum.length;
    for (int i = 0; i < spectrum.length; i++) {
      final height = spectrum[i] * size.height;
      canvas.drawRect(
        Rect.fromLTWH(i * barWidth, size.height - height, barWidth - 2, height),
        Paint()..color = color,
      );
    }
  }
}
```

**任务**:
- [ ] 实现 AudioVisualizer 组件
- [ ] 实现 3 种可视化样式
  - [ ] Bars（柱状图）
  - [ ] Circle（圆形频谱）
  - [ ] Wave（波形）
- [ ] 平滑插值（避免跳跃）
- [ ] 性能优化：限制重绘频率
- [ ] 集成到主题包

#### Day 21: 性能优化
**文件**: `lib/theme/rendering/performance.dart`

```dart
// 1. 分层渲染
class LayeredRenderer {
  ui.Image? staticLayer;
  
  Future<void> renderStaticLayer() async {
    // 缓存静态内容（背景、纹理）
  }
  
  void render(Canvas canvas) {
    // 绘制缓存的静态层
    // 绘制动态层（粒子、动画）
  }
}

// 2. LOD（细节层次）
class AdaptiveQuality {
  QualityLevel currentLevel = QualityLevel.high;
  
  void updateQuality(double fps) {
    if (fps < 30) {
      // 降低质量：减少粒子、降低模糊
      currentLevel = QualityLevel.low;
    }
  }
}
```

**任务**:
- [ ] 实现分层渲染（静态/动态）
- [ ] 实现 LOD 自适应降级
- [ ] FPS 监控
- [ ] 性能测试报告

#### 交付物
- ✅ 粒子系统引擎
- ✅ Shader 加载器
- ✅ 音频数据采集
- ✅ AudioVisualizer 组件
- ✅ 性能优化系统
- ✅ 示例主题包（带粒子和可视化）

---

## 🧩 Phase 4: 组件替换（1 周）

### Week 6: 组件系统

#### Day 22-23: 组件注册表
**文件**: `lib/theme/components/component_registry.dart`

```dart
class ComponentRegistry {
  final Map<String, WidgetBuilder> _customComponents = {};
  
  void registerWidget(String id, WidgetBuilder builder) {
    _customComponents[id] = builder;
  }
  
  void replaceWidget(String id, WidgetBuilder builder) {
    _customComponents[id] = builder;
  }
  
  bool hasCustomWidget(String id) {
    return _customComponents.containsKey(id);
  }
  
  Widget buildWidget(String id, BuildContext context) {
    final builder = _customComponents[id];
    if (builder == null) {
      throw Exception('No custom widget registered for id: $id');
    }
    return builder(context);
  }
}
```

**可替换组件 ID**:
```dart
const replaceableComponents = [
  'player_page',          // 播放器页面
  'player_cover',         // 播放器封面
  'now_playing_bar',      // 底部播放条
  'playlist_card',        // 歌单卡片
  'catalog_cover',        // 目录封面
];
```

**任务**:
- [ ] 实现 ComponentRegistry
- [ ] 定义可替换组件 ID 列表
- [ ] 集成到 ThemeContext
- [ ] 单元测试

#### Day 24-25: 组件替换集成
**修改现有文件**:
- `lib/features/player/presentation/player_page.dart`
- `lib/features/player/presentation/global_player_bar.dart`
- `lib/features/catalog/presentation/catalog_widgets.dart`

```dart
// 在 PlayerPage 中
class PlayerPage extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = NoraTheme.of(context);
    
    // 如果主题提供了自定义播放器，使用主题版本
    if (theme.hasCustomWidget('player_page')) {
      return theme.buildWidget('player_page', context);
    }
    
    // 否则使用默认播放器
    return _DefaultPlayerPage();
  }
}
```

**任务**:
- [ ] 修改 PlayerPage 支持组件替换
- [ ] 修改 GlobalPlayerBar 支持替换
- [ ] 修改 PlaylistCard 支持替换
- [ ] 测试：默认组件正常工作
- [ ] 测试：自定义组件正常替换

#### Day 26: 自定义组件示例
**文件**: `assets/themes/cosmic-universe-ultimate.noratheme/components/cosmic_player.dart`

```dart
class CosmicPlayerPage extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final themeContext = NoraThemeContext.of(context);
    
    return Scaffold(
      body: Stack(
        children: [
          // 自定义背景（Shader）
          CosmicBackground(themeContext: themeContext),
          
          // 粒子效果
          ParticleOverlay(themeContext: themeContext),
          
          // 音频可视化
          AudioVisualizerRing(themeContext: themeContext),
          
          // 球形封面
          Center(
            child: SphereCover(
              size: 300,
              coverUrl: themeContext.playback.currentTrack.coverUrl,
            ),
          ),
          
          // 控制按钮
          Positioned(
            bottom: 50,
            left: 0,
            right: 0,
            child: ControlButtons(),
          ),
        ],
      ),
    );
  }
}
```

**任务**:
- [ ] 创建宇宙主题自定义播放器
- [ ] 使用粒子、Shader、可视化
- [ ] 注册到主题包
- [ ] 测试加载和显示

#### Day 27: 文档和测试
**文件**: `docs/claude/component-replacement-guide.md`

**任务**:
- [ ] 编写组件替换开发指南
- [ ] 列出所有可替换组件
- [ ] 提供组件 API 文档
- [ ] 集成测试：多个主题切换

#### 交付物
- ✅ 组件注册表系统
- ✅ 5+ 个可替换组件集成点
- ✅ 自定义播放器示例
- ✅ 组件替换文档
- ✅ 完整测试覆盖

---

## 🎯 验收标准

### Phase 2 验收
- [ ] Lua 脚本可以加载和执行
- [ ] 生命周期钩子正确触发
- [ ] 可以访问播放状态（isPlaying, currentTrack）
- [ ] 可以访问系统信息（time, screenSize）
- [ ] 脚本错误不会崩溃应用
- [ ] 性能：脚本执行 < 1ms/frame

### Phase 3 验收
- [ ] 粒子系统可以渲染 200+ 粒子 @ 60fps
- [ ] Shader 可以加载和显示
- [ ] 音频频谱数据可以采集
- [ ] AudioVisualizer 可以实时显示频谱
- [ ] 低端设备自动降级，不卡顿

### Phase 4 验收
- [ ] 可以替换播放器页面
- [ ] 可以替换底部播放条
- [ ] 可以替换歌单卡片
- [ ] 默认组件和自定义组件切换无缝
- [ ] 主题切换时组件正确加载/卸载

---

## 🚀 里程碑

### Milestone 1: Phase 2 完成（Week 2 结束）
- 脚本系统可用
- 示例主题包可以运行 Lua 脚本
- API 文档完整

### Milestone 2: Phase 3 完成（Week 5 结束）
- 粒子和音频可视化可用
- 宇宙主题包升级为终极版
- 性能达标

### Milestone 3: Phase 4 完成（Week 6 结束）
- 组件替换系统可用
- 自定义播放器示例可用
- 完整测试通过

---

## 🎉 最终交付

### 代码交付
- ✅ Phase 2: ~2000 行 Dart 代码
- ✅ Phase 3: ~3000 行 Dart 代码 + Shader
- ✅ Phase 4: ~1000 行 Dart 代码
- ✅ 示例主题包：宇宙奇观终极版
- ✅ 单元测试：200+ 测试用例
- ✅ 集成测试：端到端场景

### 文档交付
- ✅ Theme API 完整文档
- ✅ Lua 脚本开发指南
- ✅ 粒子系统使用指南
- ✅ Shader 开发指南
- ✅ 组件替换开发指南
- ✅ 性能优化建议

---

**准备开始 Phase 2 实施！** 🚀
