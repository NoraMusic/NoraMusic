# NoraMusic 主题系统 - Phase 完成度报告

## 📊 Phase 完成度总览

| Phase | 功能 | 完成度 | 状态 |
|-------|------|--------|------|
| Phase 1 | 基础架构 | 100% | ✅ 已完成 |
| Phase 2 | 脚本系统 | 0% | ❌ 未开始 |
| Phase 3 | 高级渲染 | 0% | ❌ 未开始 |
| Phase 4 | 组件替换 | 0% | ❌ 未开始 |
| Phase 5 | 创作工具 | 0% | ❌ 未开始 |

**总体完成度：20%（仅 Phase 1）**

---

## ✅ Phase 1: 基础架构（100% 完成）

### 时间线：已完成
### 目标：建立可扩展的主题系统基础

### 已完成内容

#### 1. ThemeContext API ✅
**文件**: `lib/theme/theme_loader.dart`, `lib/theme/theme_controller.dart`

- ✅ 主题加载上下文
- ✅ 资源路径解析
- ✅ 主题状态管理

#### 2. 主题包加载器 v2 ✅
**文件**: `lib/theme/theme_loader.dart`

- ✅ `.noratheme` ZIP 格式支持
- ✅ `manifest.json` 解析
- ✅ `theme.json` 解析
- ✅ 资源提取和路径解析
- ✅ 自定义字体加载
- ✅ 背景图片加载（`file://` 协议支持）

#### 3. 资源管理器 ✅
**文件**: `lib/theme/theme_package_manager.dart`

- ✅ 主题包安装到应用私有目录
- ✅ 主题包卸载
- ✅ 已安装主题包列表
- ✅ 主题包元数据管理

#### 4. Token 系统 ✅
**文件**: `lib/theme/tokens/*.dart`

- ✅ ColorTokens（颜色）
- ✅ SpaceTokens（间距）
- ✅ TypeTokens（字体）
- ✅ NoraPlayerTokens（播放器配置）
- ✅ ComponentTokens（组件特定样式）
- ✅ ThemeTokens（完整聚合）
- ✅ 背景图片配置（opacity, blur）

#### 5. 权限系统 ⚠️
**状态**: 基础权限控制

- ✅ 文件系统访问限制（仅主题包目录）
- ❌ 细粒度权限声明（manifest.json）
- ❌ 运行时权限检查

#### 6. 沙箱隔离 ⚠️
**状态**: 部分隔离

- ✅ 文件访问隔离（应用私有目录）
- ❌ CPU/内存限制
- ❌ 网络请求限制
- ❌ 脚本执行沙箱

### 交付物
- ✅ ThemeContext 基础实现
- ✅ ThemePackageLoader v2
- ✅ 6 个内置主题
- ✅ 3 个 Pro 主题包（水墨山水、宇宙奇观、樱花梦境）

---

## ❌ Phase 2: 脚本系统（0% 未开始）

### 预计时间：2 周
### 目标：支持 Dart/Lua 脚本

### 计划内容

#### 1. Dart 脚本执行 ❌
**预期文件**: `lib/theme/scripting/dart_runtime.dart`

```dart
// 计划功能：
// - 动态编译 Dart 脚本
// - 生命周期钩子（onLoad, onUpdate, onTrackChange）
// - ThemeScript 基类
// - 脚本错误处理
```

**技术方案**:
- 方案 A: 使用 `dart:mirrors`（反射，但可能被禁用）
- 方案 B: 使用 `package:analyzer`（编译时生成）
- 方案 C: 预编译脚本为插件包

#### 2. Lua 脚本执行 ❌
**预期文件**: `lib/theme/scripting/lua_runtime.dart`

```dart
// 计划功能：
// - dart_lua 集成
// - Lua 到 Dart API 绑定
// - 沙箱环境
// - 热重载支持
```

**依赖包**: `dart_lua: ^0.1.0`

#### 3. Theme API 绑定 ❌
**预期文件**: `lib/theme/scripting/theme_api.dart`

```dart
// 计划 API：
abstract class ThemeContext {
  // 音频数据
  AudioDataProvider get audio;
  
  // 播放状态
  PlaybackStateProvider get playback;
  
  // 系统信息
  SystemInfoProvider get system;
  
  // 渲染工具
  ParticleSystem createParticles(ParticleConfig config);
  ShaderEffect createShader(String fragmentPath);
}
```

#### 4. 生命周期钩子 ❌
**预期文件**: `lib/theme/scripting/lifecycle_hooks.dart`

```dart
// 计划钩子：
// - onLoad(ThemeContext context)
// - onUpdate(double dt, ThemeContext context)
// - onTrackChange(Track track, ThemeContext context)
// - onPlayStateChange(bool isPlaying, ThemeContext context)
// - onDispose()
```

### 待实现功能
- ❌ 脚本执行引擎
- ❌ API 绑定层
- ❌ 错误隔离和恢复
- ❌ 性能监控（防止阻塞主线程）
- ❌ 脚本示例和文档

### 阻塞因素
- **技术选型未定**: Dart 动态执行方案需要验证可行性
- **安全性考虑**: 需要完善的沙箱机制
- **性能开销**: 脚本执行可能影响帧率

---

## ❌ Phase 3: 高级渲染（0% 未开始）

### 预计时间：3 周
### 目标：粒子系统、Shader、音频可视化

### 计划内容

#### 1. 粒子系统 ❌
**预期文件**: `lib/theme/rendering/particle_system.dart`

```dart
// 计划功能：
// - 粒子发射器（Emitter）
// - 粒子物理（速度、重力、碰撞）
// - 纹理支持
// - 混合模式（BlendMode）
// - 性能优化（对象池）
```

**配置示例**:
```yaml
particles:
  systems:
    - id: stars
      texture: assets/sprites/star.png
      count: 200
      lifetime: [5.0, 10.0]
      size: [1.0, 3.0]
      speed: [0.1, 0.5]
```

#### 2. Shader 支持 ❌
**预期文件**: `lib/theme/rendering/shader_loader.dart`

```dart
// 计划功能：
// - Fragment Shader 加载
// - Uniform 参数传递
// - 多 Shader 组合
// - Shader 缓存
```

**Shader 示例**:
```glsl
// shaders/background.frag
#version 460 core
precision mediump float;

uniform float time;
uniform vec2 resolution;

out vec4 fragColor;

void main() {
    vec2 uv = gl_FragCoord.xy / resolution;
    vec3 color = vec3(uv.x, uv.y, abs(sin(time)));
    fragColor = vec4(color, 1.0);
}
```

#### 3. 音频数据提供者 ❌
**预期文件**: `lib/theme/rendering/audio_data_provider.dart`

```dart
// 计划功能：
abstract class AudioDataProvider {
  /// 获取频谱数据（FFT）
  Float32List getSpectrum({int fftSize = 512});
  
  /// 获取波形数据
  Float32List getWaveform({int sampleCount = 256});
  
  /// 获取低音/中音/高音能量
  double get bass;   // 20-250 Hz
  double get mid;    // 250-4000 Hz
  double get treble; // 4000-20000 Hz
  
  /// 节拍检测
  bool get beatDetected;
  Stream<Beat> get onBeat;
}
```

**技术方案**:
- 使用 `flutter_fft` 或 `audio_visualizer` 包
- 从 `just_audio` 获取音频数据
- 实时 FFT 计算

#### 4. AudioVisualizer 组件 ❌
**预期文件**: `lib/theme/rendering/audio_visualizer.dart`

```dart
// 计划可视化样式：
// - bars（柱状图）
// - circle（圆形频谱）
// - wave（波形）
// - custom（自定义脚本）
```

#### 5. 性能优化 ❌

- **分层渲染** ❌
  ```dart
  // 静态层缓存（背景、纹理）
  // 动态层（粒子、动画）
  // 避免每帧重绘静态内容
  ```

- **LOD（细节层次）** ❌
  ```dart
  // 根据 FPS 动态调整质量
  // 低端设备：减少粒子数、降低模糊强度
  // 高端设备：全特效
  ```

- **GPU 加速** ❌
  ```dart
  // 使用 CustomPainter + Shader
  // 避免 CPU 密集计算
  ```

### 待实现功能
- ❌ 粒子引擎（发射器、物理、渲染）
- ❌ Shader 加载器和管理器
- ❌ 音频数据采集和处理
- ❌ 可视化组件库
- ❌ 性能监控和自适应降级

### 阻塞因素
- **音频数据获取**: `just_audio` 不直接暴露 PCM 数据
- **FFT 实现**: 需要高性能实时 FFT 库
- **Shader 编译**: Flutter Shader 编译流程复杂
- **性能要求高**: 需要保持 60fps，CPU/GPU 开销大

---

## ❌ Phase 4: 组件替换（0% 未开始）

### 预计时间：1 周
### 目标：支持自定义组件

### 计划内容

#### 1. 组件注册机制 ❌
**预期文件**: `lib/theme/components/component_registry.dart`

```dart
// 计划功能：
class ComponentRegistry {
  final Map<String, WidgetBuilder> _customComponents = {};
  
  void registerWidget(String id, WidgetBuilder builder);
  void replaceWidget(String id, WidgetBuilder builder);
  bool hasCustomWidget(String id);
  Widget buildWidget(String id, BuildContext context);
}
```

#### 2. 可替换组件标识 ❌
**预期可替换组件**:

```dart
// 计划可替换的组件 ID：
const replaceableComponents = [
  'player_page',           // 播放器页面
  'player_cover',          // 播放器封面
  'now_playing_bar',       // 底部播放条
  'playlist_card',         // 歌单卡片
  'catalog_cover',         // 目录封面
  'library_item',          // 库列表项
  'search_result_item',    // 搜索结果项
];
```

#### 3. 组件替换逻辑 ❌
**预期集成点**: 在各个页面中

```dart
// 示例：在 PlayerPage 中
Widget build(BuildContext context) {
  final theme = NoraTheme.of(context);
  
  // 如果主题提供了自定义播放器，使用主题版本
  if (theme.hasCustomWidget('player_page')) {
    return theme.buildWidget('player_page', context);
  }
  
  // 否则使用默认播放器
  return DefaultPlayerPage();
}
```

#### 4. 自定义组件示例 ❌
**预期示例**: `assets/themes/cosmic-universe-pro.noratheme`

```dart
// components/player/cosmic_player_page.dart
class CosmicPlayerPage extends ThemeComponent {
  @override
  String get replaces => 'player_page';
  
  @override
  Widget build(BuildContext context, ThemeContext themeContext) {
    return Scaffold(
      body: Stack(
        children: [
          // 3D 宇宙背景
          CosmicBackground(themeContext: themeContext),
          
          // 音频可视化（频谱环绕封面）
          AudioVisualizer(themeContext: themeContext),
          
          // 星球式封面
          SphereCover(),
        ],
      ),
    );
  }
}
```

### 待实现功能
- ❌ 组件注册表
- ❌ 组件加载器（从主题包加载 Dart 组件）
- ❌ 默认组件与自定义组件切换逻辑
- ❌ 组件 API 文档
- ❌ 示例自定义组件（播放器、卡片）

### 阻塞因素
- **依赖 Phase 2**: 需要脚本系统支持动态加载组件
- **安全性问题**: 自定义组件可能破坏 UI 结构
- **兼容性维护**: 核心 API 变化需要通知主题开发者

---

## ❌ Phase 5: 创作工具（0% 未开始）

### 预计时间：3 周
### 目标：降低创作门槛

### 计划内容

#### 1. Theme Studio（桌面应用）❌
**预期技术栈**: Flutter Desktop

```
功能规划：
├── 项目管理
│   ├── 新建主题项目
│   ├── 打开现有项目
│   └── 项目模板（水墨、科幻、简约等）
│
├── 资源管理器
│   ├── 拖放导入图片/字体/音频
│   ├── 资源预览
│   └── 资源优化（压缩、格式转换）
│
├── 配置编辑器
│   ├── 可视化颜色选择器
│   ├── 字体选择和预览
│   ├── 间距/圆角滑块
│   ├── 播放器配置面板
│   └── 实时表单验证
│
├── 代码编辑器（可选）
│   ├── Dart/Lua 语法高亮
│   ├── 自动补全（Theme API）
│   ├── 错误提示
│   └── 代码片段
│
├── 实时预览
│   ├── 嵌入式 App 预览
│   ├── 多页面切换（播放器/库/设置）
│   ├── 热重载
│   └── 深色/浅色模式切换
│
├── 粒子编辑器
│   ├── 可视化粒子参数调整
│   ├── 实时预览
│   └── 预设库
│
└── 导出打包
    ├── 验证主题完整性
    ├── 压缩为 .noratheme
    ├── 生成 README
    └── 发布到主题商店
```

#### 2. CLI 工具 ❌
**预期工具**: `nora_theme_cli`

```bash
# 计划命令：
nora-theme create <name> --template <template>
nora-theme validate <path>
nora-theme build <src-dir>
nora-theme install <noratheme-file>
nora-theme publish <noratheme-file> --key <api-key>
nora-theme dev <src-dir>  # 热重载开发模式
```

#### 3. 热重载支持 ❌
**预期实现**: 

```dart
// 开发模式：监听主题源目录变化
class ThemeDevServer {
  void watch(String themeSrcDir) {
    // 监听文件变化
    // 自动重新打包
    // 通知 App 热重载
  }
}
```

#### 4. 文档和教程 ❌

- ❌ 主题包开发指南
- ❌ Theme API 完整文档
- ❌ 脚本编写教程
- ❌ 组件替换教程
- ❌ 最佳实践和性能优化
- ❌ 视频教程

### 待实现功能
- ❌ Theme Studio 桌面应用（~5000 行代码）
- ❌ CLI 工具（~1000 行代码）
- ❌ 热重载机制
- ❌ 完整文档站点
- ❌ 示例项目和模板

### 阻塞因素
- **依赖所有前置 Phase**: 需要 Phase 1-4 全部完成
- **工作量巨大**: 是一个独立的大型项目
- **维护成本高**: 需要跟随主应用更新

---

## 🎯 建议的实施优先级

### 当前状态：Phase 1（基础架构）完成

### 短期（1-2 个月）
1. **完善 Phase 1 的不足** ⚠️ 高优先级
   - 实现细粒度权限系统
   - 增强主题包验证（文件大小、格式、安全检查）
   - 完善樱花梦境 Pro 主题包
   - 性能优化（图片缓存、字体预加载）

2. **Phase 2 Lite（简化版脚本系统）** 🟡 中优先级
   - **只实现 Lua 脚本**（放弃 Dart 动态编译，降低复杂度）
   - 提供基础 Theme API（音频频谱、播放状态）
   - 支持简单的生命周期钩子
   - 预计时间：1-2 周

### 中期（3-6 个月）
3. **Phase 3 Lite（基础音频可视化）** 🟡 中优先级
   - 实现音频频谱采集
   - 实现 2-3 种预设可视化样式（bars, circle, wave）
   - **跳过粒子系统和自定义 Shader**（降低复杂度）
   - 预计时间：2 周

### 长期（6-12 个月）
4. **Phase 4（组件替换）** 🟢 低优先级
   - 需要先完成 Phase 2 和 3
   - 预计时间：1 周

5. **Phase 5（创作工具）** 🟢 低优先级
   - 可能外包或社区开发
   - 预计时间：4-8 周

---

## 📊 实际可行的路线图

### 方案一：渐进式（推荐）

#### Q4 2026（当前季度）
- ✅ Phase 1: 基础架构（已完成）
- 🔄 Phase 1 完善：安全性和性能优化（2 周）
- ⚠️ Phase 2 Lite：Lua 脚本基础支持（2 周）

#### Q1 2027
- ⚠️ Phase 3 Lite：音频可视化基础（2 周）
- 🟢 创建 3-5 个展示型主题包
- 🟢 用户反馈收集

#### Q2 2027
- 根据用户反馈决定是否继续 Phase 4 和 5

### 方案二：聚焦核心（更现实）

#### 当前
- ✅ Phase 1: 基础架构（已完成）
- 🔄 完善现有功能，不再扩展新 Phase

#### 未来
- 🎨 专注于创作**更多高质量主题包**
- 📊 收集用户数据，验证主题系统价值
- 🤔 **如果数据证明用户不需要脚本化主题，就不继续 Phase 2-5**

---

## 💡 关键决策点

### 问题 1：是否需要脚本化？
**当前状态**: 
- 配置式主题（Phase 1）已经可以实现 80% 的视觉定制需求
- 脚本化（Phase 2-4）开发成本高，维护成本更高

**建议**:
- 先用配置式主题运营 3-6 个月
- 收集用户反馈：是否真的需要更复杂的定制能力
- 如果需求不强，不启动 Phase 2

### 问题 2：音频可视化的价值？
**当前状态**:
- 音频可视化很酷，但技术难度高
- 用户可能更关心主题的整体美观度，而非动态效果

**建议**:
- 可以作为 Pro 功能试点
- 先做 1-2 个简单的预设效果
- 根据用户反馈决定是否深入

### 问题 3：创作工具的必要性？
**当前状态**:
- 创作工具是给主题开发者用的
- 如果主题开发者主要是内部团队，不需要独立工具

**建议**:
- Phase 5 优先级最低
- 可以先用简单的 CLI + 文档
- 只有当社区主题创作活跃时才考虑 GUI 工具

---

## 🎉 总结

### 完成情况
- ✅ **Phase 1（基础架构）：100% 完成**
- ❌ **Phase 2（脚本系统）：0% 未开始**
- ❌ **Phase 3（高级渲染）：0% 未开始**
- ❌ **Phase 4（组件替换）：0% 未开始**
- ❌ **Phase 5（创作工具）：0% 未开始**

### 现实评估
当前主题系统已经是一个**功能完整、可用的配置式主题系统**，支持：
- ✅ 颜色、字体、间距自定义
- ✅ 背景图片（含透明度、模糊）
- ✅ 自定义字体
- ✅ 播放器配置（光晕、呼吸、封面样式）
- ✅ 主题商店和安装流程

**Phase 2-5 是"终极架构"的理想状态，但不是必需的。**

### 建议
1. **优先完善 Phase 1** - 修复 Bug，优化性能，完善文档
2. **创作更多主题包** - 展示现有系统的能力
3. **收集用户反馈** - 验证 Phase 2-5 的真实需求
4. **按需启动后续 Phase** - 不要为了技术而技术

---

**当前主题系统已经足够强大，Phase 2-5 可以根据实际需求和资源情况分阶段推进。** 🎨✨
