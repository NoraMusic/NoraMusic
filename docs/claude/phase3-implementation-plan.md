# Phase 3: 高级渲染 - 实施计划

## 📋 目标

实现粒子系统、Shader 和音频可视化功能，让主题可以：
- 显示实时音频频谱
- 创建粒子特效
- 使用自定义 Shader
- 响应音频节拍

**预计时间**: 2 周（简化版）

---

## 🎯 实施策略

### 原计划 vs 实际调整

**原计划**（3 周）:
- Week 3: 粒子系统完善
- Week 4: Shader 和音频数据采集
- Week 5: 音频可视化和优化

**调整后计划**（2 周）:
- ✅ 粒子系统基础已完成（Phase 2 提前完成）
- ✅ Shader 系统基础已完成（Phase 2 提前完成）
- 🔄 Week 1: 音频可视化组件 + 粒子/Shader 完善
- 🔄 Week 2: FFT 实现（简化版）+ 性能优化

---

## 📅 Week 1: 音频可视化组件（5 天）

### Day 1-2: AudioVisualizer 组件

#### 目标
创建 3 种可视化样式的组件

#### 任务清单

**1. 创建 AudioVisualizer 基类** (2 小时)
```dart
// lib/theme/rendering/audio_visualizer.dart
enum VisualizerStyle {
  bars,      // 柱状图
  circle,    // 圆形频谱
  wave,      // 波形
}

class AudioVisualizer extends StatefulWidget {
  final AudioDataProvider audioProvider;
  final VisualizerStyle style;
  final Color color;
  final double barWidth;
  final int barCount;
  final double smoothing;
}
```

**2. 实现 Bars 样式** (3 小时)
```dart
class BarVisualizerPainter extends CustomPainter {
  void paint(Canvas canvas, Size size) {
    // 绘制频谱柱状图
    // - 从底部向上生长
    // - 平滑插值
    // - 渐变色
  }
}
```

**3. 实现 Circle 样式** (3 小时)
```dart
class CircleVisualizerPainter extends CustomPainter {
  void paint(Canvas canvas, Size size) {
    // 绘制圆形频谱
    // - 环绕中心点
    // - 径向排列
    // - 旋转动画
  }
}
```

**4. 实现 Wave 样式** (2 小时)
```dart
class WaveVisualizerPainter extends CustomPainter {
  void paint(Canvas canvas, Size size) {
    // 绘制波形
    // - 连续曲线
    // - 镜像显示
    // - 流动效果
  }
}
```

**5. 平滑处理** (2 小时)
```dart
class SpectrumSmoother {
  Float32List smooth(Float32List current, Float32List previous) {
    // 线性插值
    // 峰值保持
    // 下降延迟
  }
}
```

**交付物**:
- ✅ audio_visualizer.dart (~400 行)
- ✅ 3 种可视化样式
- ✅ 平滑处理算法

### Day 3: 粒子系统完善

#### 目标
完善粒子系统，添加纹理和配置支持

#### 任务清单

**1. 纹理加载支持** (2 小时)
```dart
// 修改 ParticleSystem
class ParticleSystem {
  Future<void> loadTexture(String path) async {
    texture = await loadImage(path);
  }
}
```

**2. YAML 配置解析** (2 小时)
```yaml
# theme.yaml
particles:
  - id: stars
    texture: assets/sprites/star.png
    count: 200
    lifetime: 5.0
    size: [2.0, 5.0]
    speed: [10.0, 50.0]
    gravity: [0, 0]
```

**3. Lua API 绑定** (2 小时)
```lua
function onLoad()
    particles = context.createParticles({
        texture = "assets/sprites/star.png",
        count = 200,
        lifetime = 5.0,
    })
    particles:startEmitting()
end

function onUpdate(dt)
    particles:update(dt)
    
    -- 根据音频控制发射
    if context.audio.bass() > 0.6 then
        particles:emit(10)
    end
end
```

**4. 对象池优化** (2 小时)
```dart
class ParticlePool {
  final List<Particle> _pool = [];
  
  Particle acquire() {
    return _pool.isEmpty ? Particle() : _pool.removeLast();
  }
  
  void release(Particle particle) {
    _pool.add(particle);
  }
}
```

**交付物**:
- ✅ 粒子纹理加载
- ✅ YAML 配置支持
- ✅ Lua API 绑定
- ✅ 对象池优化

### Day 4: Shader 系统完善

#### 目标
创建示例 Shader 和绑定到 Lua

#### 任务清单

**1. 创建示例 Shader** (3 小时)

```glsl
// shaders/gradient.frag
#version 460 core
precision mediump float;

uniform vec2 uResolution;
uniform float uTime;
uniform vec4 uColor1;
uniform vec4 uColor2;

out vec4 fragColor;

void main() {
    vec2 uv = gl_FragCoord.xy / uResolution;
    
    // 动态渐变
    float t = sin(uTime) * 0.5 + 0.5;
    vec4 color = mix(uColor1, uColor2, uv.y * t);
    
    fragColor = color;
}
```

```glsl
// shaders/audio_reactive.frag
uniform float uBass;
uniform float uMid;
uniform float uTreble;

void main() {
    // 根据音频能量生成效果
    vec2 uv = gl_FragCoord.xy / uResolution;
    
    float intensity = uBass * 0.5 + uMid * 0.3 + uTreble * 0.2;
    vec3 color = vec3(
        uBass,
        uMid,
        uTreble
    ) * intensity;
    
    fragColor = vec4(color, 1.0);
}
```

**2. Lua API 绑定** (2 小时)
```lua
function onLoad()
    shader = context.createShader("shaders/audio_reactive.frag")
end

function onUpdate(dt)
    -- 更新 uniform 参数
    shader:setFloat(0, context.system.screenWidth())
    shader:setFloat(1, context.system.screenHeight())
    shader:setFloat(2, context.system.elapsedTime())
    shader:setFloat(3, context.audio.bass())
    shader:setFloat(4, context.audio.mid())
    shader:setFloat(5, context.audio.treble())
end
```

**3. Shader 预设库** (2 小时)
```dart
class ShaderPresets {
  static const gradient = 'shaders/gradient.frag';
  static const audioReactive = 'shaders/audio_reactive.frag';
  static const ripple = 'shaders/ripple.frag';
  static const nebula = 'shaders/nebula.frag';
}
```

**交付物**:
- ✅ 4 个示例 Shader
- ✅ Lua API 绑定
- ✅ Shader 预设库

### Day 5: 集成测试

#### 目标
创建综合示例主题

#### 任务清单

**1. 创建宇宙主题终极版** (4 小时)
```
cosmic-universe-ultimate.noratheme/
├── manifest.json
├── theme.json
├── scripts/
│   └── main.lua
├── shaders/
│   ├── nebula.frag
│   └── stars.frag
└── assets/
    ├── textures/
    │   └── star.png
    └── backgrounds/
        └── deep_space.jpg
```

**2. 测试所有功能** (3 小时)
- 粒子系统测试
- Shader 测试
- 音频可视化测试
- 性能测试

**交付物**:
- ✅ 宇宙主题终极版
- ✅ 测试报告
- ✅ 性能基准

---

## 📅 Week 2: FFT 和性能优化（5 天）

### Day 6-8: FFT 实现（简化版）

#### 目标
实现基础的 FFT 音频分析

#### 技术选型

**方案 A: 使用 fft 包**（推荐）
```yaml
dependencies:
  fft: ^2.0.0
```

优点：
- ✅ 纯 Dart 实现
- ✅ 跨平台
- ✅ 易于集成

缺点：
- ⚠️ 性能较 C/C++ 实现低

**方案 B: 使用音频插件**
- flutter_fft
- audio_visualizer

优点：
- ✅ 性能更好

缺点：
- ⚠️ 平台依赖
- ⚠️ 复杂度高

**选择**: 方案 A（简化版，优先可用性）

#### 任务清单

**1. 添加 FFT 依赖** (30 分钟)
```yaml
dependencies:
  fft: ^2.0.0
```

**2. 音频数据采集研究** (4 小时)
- just_audio 音频数据获取方式
- PCM 数据流获取
- 采样率和缓冲区大小

**3. FFT 计算实现** (6 小时)
```dart
// lib/theme/scripting/audio_fft_processor.dart
class AudioFFTProcessor {
  final FFT fft;
  final int fftSize;
  
  Float32List process(Float32List pcmData) {
    // 1. 应用汉宁窗
    final windowed = _applyHanningWindow(pcmData);
    
    // 2. 执行 FFT
    final complex = fft.realFft(windowed);
    
    // 3. 计算幅度谱
    final magnitude = _calculateMagnitude(complex);
    
    // 4. 归一化
    return _normalize(magnitude);
  }
  
  Float32List _applyHanningWindow(Float32List data) {
    // 汉宁窗函数
  }
  
  Float32List _calculateMagnitude(List<Complex> complex) {
    // sqrt(real^2 + imag^2)
  }
  
  Float32List _normalize(Float32List magnitude) {
    // 映射到 0.0-1.0
  }
}
```

**4. 替换模拟数据** (4 小时)
```dart
class AudioDataProviderRealtime implements AudioDataProvider {
  final AudioFFTProcessor fftProcessor;
  final StreamController<Float32List> _pcmStream;
  
  @override
  Float32List getSpectrum({int fftSize = 512}) {
    // 从 PCM 流计算实时频谱
    return fftProcessor.process(_latestPCM);
  }
}
```

**5. 性能优化** (3 小时)
```dart
// 使用 Isolate 避免阻塞 UI
class FFTIsolate {
  static Future<Float32List> compute(Float32List pcm) async {
    return await compute(_fftWorker, pcm);
  }
  
  static Float32List _fftWorker(Float32List pcm) {
    // 在后台 Isolate 执行 FFT
  }
}
```

**交付物**:
- ✅ AudioFFTProcessor 实现
- ✅ AudioDataProviderRealtime 实现
- ⚠️ 实时音频数据获取（可能受限于 just_audio）

**备选方案**:
如果 just_audio 不暴露 PCM 数据，使用以下方案：
1. 继续使用模拟数据，但让它更真实（基于实际播放的音量）
2. 使用音频文件预分析（加载时分析，不是实时）
3. 等待 just_audio 更新或使用其他音频库

### Day 9: 节拍检测

#### 目标
实现基础的节拍检测算法

#### 任务清单

**1. 能量计算** (2 小时)
```dart
class BeatDetector {
  double calculateEnergy(Float32List spectrum) {
    // 低频能量（20-250 Hz）
    return spectrum.sublist(0, 20).reduce((a, b) => a + b) / 20;
  }
}
```

**2. 峰值检测** (3 小时)
```dart
class BeatDetector {
  final List<double> _energyHistory = [];
  
  bool detectBeat(double currentEnergy) {
    _energyHistory.add(currentEnergy);
    if (_energyHistory.length > 43) {
      _energyHistory.removeAt(0); // 保持 1 秒历史
    }
    
    final average = _calculateAverage();
    final variance = _calculateVariance();
    
    // 当前能量超过平均值 + 方差的 C 倍
    final threshold = average + 1.5 * variance;
    return currentEnergy > threshold;
  }
}
```

**3. BPM 估计** (3 小时)
```dart
class BPMEstimator {
  final List<DateTime> _beatTimes = [];
  
  double? estimateBPM() {
    if (_beatTimes.length < 4) return null;
    
    // 计算相邻节拍的时间间隔
    final intervals = <double>[];
    for (int i = 1; i < _beatTimes.length; i++) {
      intervals.add(
        _beatTimes[i].difference(_beatTimes[i-1]).inMilliseconds / 1000.0
      );
    }
    
    // 平均间隔 -> BPM
    final avgInterval = intervals.reduce((a, b) => a + b) / intervals.length;
    return 60.0 / avgInterval;
  }
}
```

**交付物**:
- ✅ BeatDetector 实现
- ✅ BPMEstimator 实现
- ✅ 集成到 AudioDataProvider

### Day 10: 性能优化

#### 目标
确保 60 FPS 性能

#### 任务清单

**1. 分层渲染** (3 小时)
```dart
class LayeredRenderer {
  ui.Image? _staticLayer;
  bool _staticLayerDirty = true;
  
  Future<void> renderStatic(Canvas canvas, Size size) {
    if (!_staticLayerDirty && _staticLayer != null) {
      canvas.drawImage(_staticLayer!, Offset.zero, Paint());
      return;
    }
    
    // 渲染静态层到离屏缓冲
    final recorder = ui.PictureRecorder();
    final staticCanvas = Canvas(recorder);
    
    // 绘制背景、纹理等静态内容
    _drawStaticContent(staticCanvas, size);
    
    final picture = recorder.endRecording();
    _staticLayer = await picture.toImage(size.width.toInt(), size.height.toInt());
    _staticLayerDirty = false;
  }
  
  void renderDynamic(Canvas canvas, Size size) {
    // 绘制粒子、动画等动态内容
  }
}
```

**2. LOD 自适应** (3 小时)
```dart
class AdaptiveQuality {
  QualityLevel currentLevel = QualityLevel.high;
  final List<double> _fpsHistory = [];
  
  void update(double fps) {
    _fpsHistory.add(fps);
    if (_fpsHistory.length > 60) {
      _fpsHistory.removeAt(0);
    }
    
    final avgFps = _fpsHistory.reduce((a, b) => a + b) / _fpsHistory.length;
    
    if (avgFps < 30 && currentLevel != QualityLevel.low) {
      currentLevel = QualityLevel.low;
      _applyQualitySettings();
    } else if (avgFps > 50 && currentLevel != QualityLevel.high) {
      currentLevel = QualityLevel.high;
      _applyQualitySettings();
    }
  }
  
  void _applyQualitySettings() {
    switch (currentLevel) {
      case QualityLevel.low:
        // 减少粒子数、降低模糊、禁用 Shader
        break;
      case QualityLevel.high:
        // 全特效
        break;
    }
  }
}
```

**3. FPS 监控** (2 小时)
```dart
class FPSMonitor {
  DateTime _lastFrameTime = DateTime.now();
  final List<double> _frameTimes = [];
  
  double get fps {
    if (_frameTimes.isEmpty) return 60.0;
    final avg = _frameTimes.reduce((a, b) => a + b) / _frameTimes.length;
    return 1000.0 / avg;
  }
  
  void onFrame() {
    final now = DateTime.now();
    final dt = now.difference(_lastFrameTime).inMilliseconds.toDouble();
    _lastFrameTime = now;
    
    _frameTimes.add(dt);
    if (_frameTimes.length > 60) {
      _frameTimes.removeAt(0);
    }
  }
}
```

**交付物**:
- ✅ LayeredRenderer 实现
- ✅ AdaptiveQuality 实现
- ✅ FPSMonitor 实现
- ✅ 性能测试报告

---

## 📊 Phase 3 交付清单

### 代码文件

| 文件 | 预计行数 | 功能 |
|------|---------|------|
| audio_visualizer.dart | ~400 | 音频可视化组件 |
| audio_fft_processor.dart | ~300 | FFT 处理器 |
| beat_detector.dart | ~200 | 节拍检测 |
| layered_renderer.dart | ~250 | 分层渲染 |
| adaptive_quality.dart | ~150 | 性能自适应 |
| particle_system.dart (完善) | +100 | 纹理和配置 |
| shader_effect.dart (完善) | +50 | Lua 绑定 |
| gradient.frag | ~50 | 渐变 Shader |
| audio_reactive.frag | ~60 | 音频响应 Shader |
| ripple.frag | ~80 | 涟漪 Shader |
| nebula.frag | ~100 | 星云 Shader |
| **总计** | **~1,740** | **11 个文件** |

### 功能交付

- ✅ 3 种音频可视化样式
- ✅ 粒子系统纹理和配置
- ✅ 4 个示例 Shader
- ⚠️ FFT 音频分析（简化版）
- ✅ 节拍检测
- ✅ BPM 估计
- ✅ 性能优化系统
- ✅ 宇宙主题终极版

### 示例主题

**cosmic-universe-ultimate.noratheme**
- 深空背景
- 星云 Shader
- 星星粒子
- 音频可视化环
- 节拍响应效果

---

## 🎯 验收标准

### Phase 3 验收

- [ ] 音频可视化可以显示（3 种样式）
- [ ] 粒子系统可以渲染 200+ 粒子 @ 60fps
- [ ] Shader 可以加载和显示
- [ ] 频谱数据可以采集（模拟或真实）
- [ ] 节拍检测可以工作
- [ ] 低端设备自动降级
- [ ] 宇宙主题可以正常运行

---

## 🚀 开始实施

准备开始 Phase 3 - Day 1: AudioVisualizer 组件实现！
