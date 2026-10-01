# Phase 2 脚本系统测试指南

本文档说明如何测试 Phase 2 - 脚本系统集成的功能。

## 测试概述

Phase 2 实现了以下核心功能：
- ✅ Lua 脚本运行时（基于 lua_dardo 0.0.5）
- ✅ ThemeContext API（playback、audio、system）
- ✅ 生命周期钩子系统（7种钩子）
- ✅ 数据提供者实现
- ✅ ScriptedThemeManager 集成

## 测试方法

### 1. 运行单元测试

```bash
# 运行脚本系统单元测试
flutter test test/theme/scripting/lua_runtime_test.dart

# 查看详细输出
flutter test test/theme/scripting/lua_runtime_test.dart --reporter expanded
```

**预期结果：**
- ✅ 所有测试用例通过
- ✅ Lua 运行时初始化成功
- ✅ 生命周期钩子正常触发
- ✅ ThemeContext API 可访问
- ✅ 错误处理正常工作

### 2. 编译检查

```bash
# 检查 Phase 2 相关文件的编译状态
flutter analyze lib/theme/scripting/ lib/theme/rendering/ lib/theme/scripted_theme_manager.dart lib/theme/theme_controller.dart

# 检查整个项目
flutter analyze
```

**预期结果：**
- ✅ Phase 2 文件无编译错误
- ⚠️  可能有一些警告（未使用的导入、deprecated API），不影响功能

### 3. 测试主题包验证

测试主题包已创建在：`assets/themes/test-scripted-theme/`

包含：
- `theme.json` - 主题清单
- `scripts/main.lua` - 测试脚本（包含所有生命周期钩子）

**手动测试步骤：**

1. **修改 ScriptedThemeManager 使用测试路径**
   
   临时修改 `lib/theme/scripted_theme_manager.dart:65`：
   ```dart
   final themeDirectory = '/path/to/theme/${theme.id}'; // TODO: 从主题包管理器获取
   ```
   改为：
   ```dart
   final themeDirectory = 'assets/themes/test-scripted-theme';
   ```

2. **创建测试主题激活代码**
   
   在 `ThemeController` 中添加测试方法：
   ```dart
   Future<void> testScriptedTheme() async {
     final testTheme = AppTheme(
       id: 'test-scripted-theme',
       name: '测试脚本主题',
       source: AppThemeSource.downloaded, // 非 builtin
       // ... 其他必需属性
     );
     
     await activate(testTheme);
     
     // 等待并观察控制台输出
     await Future.delayed(const Duration(seconds: 5));
   }
   ```

3. **观察控制台输出**
   
   运行应用后，应该看到：
   ```
   ✅ Lua script loaded successfully!
   🎬 [onLoad] Theme loaded
      Theme ID: test-scripted-theme
      Theme Version: 1.0.0
   ⏱️  [onUpdate] Delta: 0.016s
      Playback: paused or stopped
      Audio: bass=0.15 mid=0.20 treble=0.10
      Time: 14:30
   ✅ All lifecycle hooks registered!
   ```

### 4. 集成测试清单

由于完整集成测试需要应用运行时环境，以下是需要验证的功能点：

#### 4.1 Lua 运行时
- [ ] Lua 脚本成功加载
- [ ] 脚本语法错误被捕获并报告
- [ ] 脚本运行时错误不导致应用崩溃

#### 4.2 生命周期钩子
- [ ] `onLoad` 在主题激活时触发
- [ ] `onUpdate` 每帧触发（约60fps）
- [ ] `onTrackChange` 在切换歌曲时触发
- [ ] `onPlayStateChange` 在播放/暂停时触发
- [ ] `onBeat` 在检测到节拍时触发（模拟数据）
- [ ] `onDispose` 在主题卸载时触发

#### 4.3 ThemeContext API - Playback
- [ ] `context.playback.isPlaying()` 返回正确状态
- [ ] `context.playback.position()` 返回当前播放位置
- [ ] `context.playback.duration()` 返回歌曲总时长
- [ ] `context.playback.progress()` 返回播放进度（0-1）
- [ ] `context.playback.currentTrack()` 返回当前曲目信息

#### 4.4 ThemeContext API - Audio
- [ ] `context.audio.bass()` 返回低频能量
- [ ] `context.audio.mid()` 返回中频能量
- [ ] `context.audio.treble()` 返回高频能量
- [ ] `context.audio.volume()` 返回音量电平
- [ ] `context.audio.getSpectrum()` 返回频谱数据

#### 4.5 ThemeContext API - System
- [ ] `context.system.currentHour()` 返回当前小时
- [ ] `context.system.currentMinute()` 返回当前分钟
- [ ] `context.system.isDarkMode()` 返回暗色模式状态
- [ ] `context.system.screenWidth()` 返回屏幕宽度
- [ ] `context.system.screenHeight()` 返回屏幕高度

#### 4.6 错误处理
- [ ] 脚本文件不存在时返回友好错误
- [ ] 脚本语法错误时不影响应用运行
- [ ] 运行时错误被隔离，不影响其他钩子
- [ ] 错误信息输出到 debugPrint

### 5. 性能测试

虽然当前是模拟实现，但需要验证基本性能：

```dart
// 在 main.lua 中添加性能测试
function onUpdate(deltaTime)
    local startTime = os.clock()
    
    -- 执行大量 API 调用
    for i = 1, 100 do
        local _ = context.playback.isPlaying()
        local _ = context.audio.bass()
        local _ = context.system.currentTimeSeconds()
    end
    
    local elapsed = os.clock() - startTime
    if elapsed > 0.016 then  -- 超过1帧时间(60fps)
        print("⚠️  Performance issue: " .. elapsed .. "s for 300 API calls")
    end
end
```

**预期结果：**
- ✅ 300次 API 调用应在 16ms 内完成（60fps）
- ✅ 无明显卡顿或延迟

## 已知限制

当前 Phase 2 实现的限制：

1. **AudioDataProvider 是模拟实现**
   - 生成随机频谱数据
   - 节拍检测基于简单阈值
   - 需要在后续集成真实 FFT

2. **主题包路径硬编码**
   - `ScriptedThemeManager` 中使用占位符路径
   - 需要集成主题包管理器

3. **部分 API 使用 deprecated 方法**
   - `SystemInfoProvider` 使用 `ui.window`
   - 需要迁移到 `View.of(context)`

4. **无资源加载测试**
   - `loadImage()`, `loadAsset()`, `loadAudio()` 未测试
   - 需要创建包含资源的测试主题包

## 下一步

Phase 2 完成后，可以继续：

- **Phase 3 - 高级渲染**：粒子系统、Shader 效果的实际使用
- **Phase 4 - 组件替换**：自定义 Widget 注册和替换
- **集成真实音频数据**：FFT 实现、节拍检测算法
- **主题包管理器**：打包、解压、安装、卸载

## 故障排查

### 问题：Lua 脚本无法加载

**检查：**
```bash
# 验证文件存在
ls -la assets/themes/test-scripted-theme/scripts/main.lua

# 检查文件权限
chmod 644 assets/themes/test-scripted-theme/scripts/main.lua
```

### 问题：API 调用返回错误

**调试步骤：**
1. 在 Lua 脚本中添加详细日志
2. 检查 `lua_runtime.dart` 中的类型转换
3. 验证数据提供者是否正确初始化

### 问题：生命周期钩子未触发

**检查：**
1. 确认 `_registerLifecycleHooks()` 被调用
2. 验证 Lua 函数名拼写正确（区分大小写）
3. 查看是否有异常被静默捕获

## 测试报告模板

完成测试后，使用以下模板记录结果：

```
## Phase 2 测试报告

**测试日期：** YYYY-MM-DD
**测试人员：** 
**环境：** Flutter 版本、设备/模拟器

### 单元测试
- [ ] lua_runtime_test.dart: X/Y 通过
- [ ] 问题：

### 功能测试
- [ ] Lua 运行时：✅/❌
- [ ] 生命周期钩子：✅/❌
- [ ] ThemeContext API：✅/❌
- [ ] 错误处理：✅/❌

### 性能测试
- [ ] API 调用性能：✅/❌
- [ ] 内存使用：正常/异常

### 发现的问题
1. 
2. 

### 建议
1. 
2. 
```

## 参考文档

- [lua_dardo 官方文档](https://pub.dev/packages/lua_dardo)
- [Lua 5.3 参考手册](https://www.lua.org/manual/5.3/)
- 项目设计文档：`docs/theme-system-ultimate-architecture.md`
