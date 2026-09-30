# 测试脚本主题使用指南

## 🎉 测试主题已添加到主题商店！

测试脚本主题现在可以在主题商店中找到了。

## 📍 如何使用

### 1. 打开主题商店
```
应用 → 个人中心/设置 → 主题设置 → 进入主题商店
```

### 2. 找到测试主题
在主题商店列表顶部，你会看到：

```
🔧 测试脚本主题 [Dev]
Phase 2 脚本系统测试主题，包含完整的 Lua 生命周期钩子示例，用于验证脚本功能

作者: NoraMusic Dev Team
版本: 1.0.0
大小: 50KB
标签: 测试、脚本、Lua、开发
评分: ⭐ 5.0
```

### 3. 下载并安装
点击"下载"按钮，主题会自动安装到应用中。

### 4. 激活主题
返回"主题设置"页面，在"已安装主题"列表中找到并激活它。

### 5. 查看脚本输出
激活主题后，查看控制台日志，你应该能看到：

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

## 🧪 测试功能

测试主题包含以下生命周期钩子：

### onLoad
- 主题加载时触发
- 打印主题 ID 和版本信息

### onUpdate
- 每帧调用（约60fps）
- 每5秒打印一次状态信息
- 显示播放状态、音频数据、系统时间

### onTrackChange
- 切换歌曲时触发
- 打印曲目信息（ID、名称、艺术家、专辑）

### onPlayStateChange
- 播放/暂停状态改变时触发
- 显示播放或暂停状态

### onBeat
- 检测到节拍时触发
- 显示节拍能量和 BPM

### onDispose
- 主题卸载时触发
- 清理资源

## 📂 测试主题文件位置

测试主题的源文件位于：
```
mobile/assets/themes/test-scripted-theme/
├── theme.json          # 主题清单
└── scripts/
    └── main.lua        # Lua 脚本
```

## 🔍 验证 Phase 2 功能

通过测试主题，你可以验证：

### ✅ Lua 运行时
- [ ] Lua 脚本成功加载
- [ ] 脚本无语法错误
- [ ] 可以调用 Lua 函数

### ✅ 生命周期钩子
- [ ] onLoad 触发
- [ ] onUpdate 每帧触发
- [ ] onTrackChange 在切歌时触发
- [ ] onPlayStateChange 在播放状态变化时触发
- [ ] onBeat 触发（模拟数据）
- [ ] onDispose 在主题卸载时触发

### ✅ ThemeContext API
- [ ] `context.themeId()` 返回正确的主题 ID
- [ ] `context.themeVersion()` 返回版本号
- [ ] `context.playback.isPlaying()` 返回播放状态
- [ ] `context.playback.position()` 返回播放位置
- [ ] `context.playback.progress()` 返回播放进度
- [ ] `context.audio.bass()` 返回低频能量
- [ ] `context.audio.mid()` 返回中频能量
- [ ] `context.audio.treble()` 返回高频能量
- [ ] `context.system.currentHour()` 返回当前小时
- [ ] `context.system.currentMinute()` 返回当前分钟

### ✅ 错误处理
- [ ] 脚本错误不导致应用崩溃
- [ ] 错误信息输出到控制台
- [ ] 应用可以继续运行

## 🐛 故障排查

### 问题：看不到测试主题

**原因：** 可能需要重启应用或热重启

**解决：**
```bash
# 热重启（推荐）
在 IDE 中点击热重启按钮，或按 Shift+R

# 或完全重启
flutter run
```

### 问题：下载后无法安装

**原因：** 测试主题使用简化的安装逻辑

**解决：**
1. 查看控制台错误日志
2. 确认 `assets/themes/test-scripted-theme/` 目录存在
3. 检查 `theme.json` 和 `main.lua` 文件完整

### 问题：看不到 Lua 脚本输出

**原因：** 控制台日志可能被过滤

**解决：**
```bash
# 运行时显示所有日志
flutter run --verbose

# 或使用 grep 过滤
flutter logs | grep -E "(Shell:|🎬|⏱️|🎵|▶️|⏸️|🥁|👋|✅)"
```

### 问题：生命周期钩子不触发

**检查：**
1. 确认主题已激活（在"当前主题"卡片中显示）
2. 确认 Lua 脚本无语法错误
3. 查看控制台是否有错误信息

## 📝 修改测试脚本

你可以编辑 Lua 脚本来测试不同功能：

```bash
# 编辑脚本
code mobile/assets/themes/test-scripted-theme/scripts/main.lua

# 修改后重新安装主题
# 1. 在应用中卸载测试主题
# 2. 重新从主题商店下载
# 3. 激活主题
# 4. 查看新的输出
```

## 🎯 下一步

Phase 2 验证完成后，可以：

1. **测试真实音乐播放**
   - 播放歌曲，观察 `onTrackChange` 和 `onPlayStateChange`
   - 查看音频数据（bass, mid, treble）的变化

2. **集成真实 FFT**
   - 替换 `AudioDataProviderImpl` 中的模拟数据
   - 连接到真实音频流

3. **开发 Phase 3**
   - 添加粒子系统的实际使用
   - 实现 Shader 效果

4. **开发 Phase 4**
   - 实现组件替换系统
   - 允许主题自定义 UI 组件

## 📄 相关文档

- `docs/claude/phase2-testing-guide.md` - 详细测试指南
- `docs/claude/phase2-test-report.md` - 测试报告
- `docs/theme-system-ultimate-architecture.md` - 架构文档
- `mobile/assets/themes/test-scripted-theme/scripts/main.lua` - 示例脚本

---

**提示：** 这是开发测试功能，仅用于验证 Phase 2 脚本系统集成。生产环境中应该移除或隐藏此主题。
