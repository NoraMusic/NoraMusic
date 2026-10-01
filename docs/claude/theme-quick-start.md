# NoraMusic 主题开发快速入门

> 15 分钟上手 NoraMusic Lua 主题开发

## 目录

1. [环境准备](#环境准备)
2. [创建第一个主题](#创建第一个主题)
3. [理解组件系统](#理解组件系统)
4. [添加交互](#添加交互)
5. [使用音频数据](#使用音频数据)
6. [调试技巧](#调试技巧)
7. [下一步](#下一步)

---

## 环境准备

### 目录结构

主题存放在 `mobile/assets/themes/` 目录下：

```
mobile/assets/themes/
└── my-theme/
    ├── metadata.json          # 主题元信息
    ├── preview.png            # 预览图（可选）
    └── scripts/
        └── main.lua           # 主题脚本
```

### 创建主题目录

```bash
mkdir -p mobile/assets/themes/my-theme/scripts
```

---

## 创建第一个主题

### 1. 元信息文件

创建 `metadata.json`：

```json
{
  "id": "my-theme",
  "name": "My First Theme",
  "author": "Your Name",
  "version": "1.0.0",
  "description": "A simple custom theme",
  "minAppVersion": "1.0.0"
}
```

### 2. 主题脚本

创建 `scripts/main.lua`：

```lua
-- My First Theme
print("🎨 Loading My First Theme...")

-- 生命周期：加载
function onLoad()
    print("✅ Theme loaded!")
    
    -- 注册自定义播放器
    context.registerComponent("player_page", createPlayerPage)
end

-- 创建自定义播放器
function createPlayerPage(props)
    local track = props.track or { name = "No Track", artist = "Unknown" }
    
    return {
        type = "Column",
        mainAxisAlignment = "center",
        children = {
            -- 标题
            {
                type = "Text",
                text = "My Custom Player",
                style = {
                    fontSize = 32,
                    fontWeight = "bold",
                    color = 0xFFFFFFFF,
                }
            },
            
            { type = "SizedBox", height = 48 },
            
            -- 封面占位符
            {
                type = "Container",
                width = 300,
                height = 300,
                decoration = {
                    color = 0xFF2196F3,
                    borderRadius = 16,
                },
                child = {
                    type = "Center",
                    child = {
                        type = "Icon",
                        icon = "album",
                        size = 100,
                        color = 0xFFFFFFFF,
                    }
                }
            },
            
            { type = "SizedBox", height = 32 },
            
            -- 曲目信息
            {
                type = "Text",
                text = track.name,
                style = {
                    fontSize = 24,
                    color = 0xFFFFFFFF,
                }
            },
            
            { type = "SizedBox", height = 8 },
            
            {
                type = "Text",
                text = track.artist,
                style = {
                    fontSize = 16,
                    color = 0x99FFFFFF,
                }
            },
            
            { type = "SizedBox", height = 48 },
            
            -- 播放按钮
            {
                type = "IconButton",
                icon = "play_circle",
                size = 64,
                color = 0xFF2196F3,
                onTap = "handlePlay",
            }
        }
    }
end

-- 事件处理
function handlePlay(event)
    print("▶️  Play button clicked!")
end

-- 生命周期：卸载
function onDispose()
    print("👋 Theme unloaded")
end
```

### 3. 测试主题

1. 在 NoraMusic 中打开设置
2. 进入「主题商店」
3. 选择「我的主题」
4. 应用主题

---

## 理解组件系统

### Widget 层次结构

NoraMusic 使用声明式 Widget DSL：

```lua
{
    type = "Container",        -- Widget 类型
    width = 200,               -- 属性
    height = 100,
    decoration = {             -- 嵌套属性
        color = 0xFF1E1E1E,
    },
    child = {                  -- 单个子组件
        type = "Text",
        text = "Hello"
    }
}
```

多个子组件使用 `children`：

```lua
{
    type = "Column",
    children = {              -- 多个子组件
        { type = "Text", text = "First" },
        { type = "Text", text = "Second" },
    }
}
```

### 常用布局模式

#### 垂直堆叠
```lua
{
    type = "Column",
    children = {
        { type = "Text", text = "Top" },
        { type = "Text", text = "Bottom" },
    }
}
```

#### 水平排列
```lua
{
    type = "Row",
    children = {
        { type = "Text", text = "Left" },
        { type = "Text", text = "Right" },
    }
}
```

#### 层叠
```lua
{
    type = "Stack",
    children = {
        { type = "Container", ... },  -- 背景层
        { type = "Text", ... },       -- 前景层
    }
}
```

#### 居中
```lua
{
    type = "Center",
    child = {
        type = "Text",
        text = "Centered"
    }
}
```

---

## 添加交互

### 点击事件

使用 `onTap` 属性：

```lua
{
    type = "IconButton",
    icon = "play_arrow",
    onTap = "handlePlay",  -- 字符串：函数名
}

-- 定义处理函数（全局作用域）
function handlePlay(event)
    print("Button clicked!")
    print("Event type:", event.type)  -- "pressed"
end
```

### 多种手势

```lua
{
    type = "GestureDetector",
    onTap = "handleTap",
    onDoubleTap = "handleDoubleTap",
    onLongPress = "handleLongPress",
    child = { ... }
}

function handleTap(event)
    print("Single tap")
end

function handleDoubleTap(event)
    print("Double tap")
end

function handleLongPress(event)
    print("Long press")
end
```

### 访问播放状态

```lua
function handlePlay(event)
    local isPlaying = context.playback.isPlaying()
    
    if isPlaying then
        print("Currently playing, should pause")
        -- context.playback.pause()  -- 实际 API（待实现）
    else
        print("Currently paused, should play")
        -- context.playback.play()   -- 实际 API（待实现）
    end
end
```

### 动态更新按钮

根据状态改变图标：

```lua
function createPlayButton(isPlaying)
    return {
        type = "IconButton",
        icon = isPlaying and "pause" or "play_arrow",
        size = 64,
        color = 0xFF2196F3,
        onTap = "togglePlay",
    }
end
```

---

## 使用音频数据

### 读取音频信息

```lua
function createPlayerPage(props)
    -- 获取当前播放信息
    local track = context.playback.currentTrack()
    local isPlaying = context.playback.isPlaying()
    local position = context.playback.position()
    local duration = context.playback.duration()
    local volume = context.playback.volume()
    
    -- 获取音频分析数据
    local bass = context.audio.bass()
    local mid = context.audio.mid()
    local treble = context.audio.treble()
    local beat = context.audio.beat()
    
    print("Track:", track and track.name or "None")
    print("Playing:", isPlaying)
    print("Position:", position, "/", duration)
    print("Bass:", bass, "Beat:", beat)
    
    return { ... }
end
```

### 音频可视化

添加音频可视化组件：

```lua
{
    type = "AudioVisualizer",
    style = "bars",      -- bars|circle|wave
    width = 320,
    height = 200,
    barCount = 64,
    color = 0xFF2196F3,
    opacity = 0.8,
}
```

### 粒子效果

创建随音乐跳动的粒子：

```lua
function onLoad()
    context.registerComponent("player_page", createPlayerPage)
    
    -- 创建粒子系统
    context.createParticles("music_particles", {
        maxCount = 100,
        emitRate = 20,
        lifetime = 2.0,
        initialVelocity = { x = 0, y = -50 },
        size = 4.0,
        color = 0xFF2196F3,
    })
end

function createPlayerPage(props)
    return {
        type = "Stack",
        children = {
            -- 粒子层
            {
                type = "ParticleLayer",
                particleId = "music_particles",
            },
            
            -- 其他内容...
            { ... }
        }
    }
end
```

### 实时更新（60 FPS）

使用 `onUpdate` 钩子：

```lua
local frameCount = 0

function onUpdate(dt)
    frameCount = frameCount + 1
    
    -- 每秒打印一次
    if frameCount % 60 == 0 then
        local bass = context.audio.bass()
        if bass > 0.7 then
            print("🔊 Strong bass detected!")
        end
    end
end
```

---

## 调试技巧

### 1. 使用 print()

```lua
function createPlayerPage(props)
    print("Creating player page")
    print("Props:", props)
    
    if props.track then
        print("Track name:", props.track.name)
    end
    
    return { ... }
end
```

### 2. 检查 nil 值

```lua
local track = props.track or { name = "Default", artist = "Unknown" }
local coverUrl = track.coverUrl or nil

if coverUrl then
    print("Has cover:", coverUrl)
else
    print("No cover available")
end
```

### 3. 验证数据类型

```lua
function handlePlay(event)
    print("Event type:", type(event))           -- "table"
    print("Event.type:", type(event.type))      -- "string"
    
    if event and event.type then
        print("Valid event:", event.type)
    end
end
```

### 4. 安全调用

```lua
function safeGetTrack()
    local success, result = pcall(function()
        return context.playback.currentTrack()
    end)
    
    if success then
        return result
    else
        print("Error getting track:", result)
        return nil
    end
end
```

### 5. 查看控制台

在 Android Studio / Xcode 中查看日志：

```bash
# Android
adb logcat | grep "lua\|theme"

# iOS
# 在 Xcode Console 中查看
```

---

## 实用技巧

### 提取主题配置

```lua
-- 在文件顶部定义配置
local theme = {
    colors = {
        primary = 0xFF6C5CE7,
        secondary = 0xFFA29BFE,
        background = 0xFF0A0A0A,
        surface = 0xFF1E1E1E,
        text = 0xFFFFFFFF,
        textSecondary = 0x99FFFFFF,
    },
    
    spacing = {
        xs = 4,
        sm = 8,
        md = 16,
        lg = 24,
        xl = 32,
    },
    
    borderRadius = {
        sm = 4,
        md = 8,
        lg = 16,
    },
}

-- 在组件中使用
{
    type = "Container",
    decoration = {
        color = theme.colors.surface,
        borderRadius = theme.borderRadius.md,
    }
}
```

### 复用组件函数

```lua
-- 创建可复用的按钮
function createIconButton(icon, callback, size, color)
    size = size or 24
    color = color or 0xFFFFFFFF
    
    return {
        type = "IconButton",
        icon = icon,
        size = size,
        color = color,
        onTap = callback,
    }
end

-- 使用
{
    type = "Row",
    children = {
        createIconButton("skip_previous", "previous", 32),
        createIconButton("play_arrow", "play", 64, 0xFF2196F3),
        createIconButton("skip_next", "next", 32),
    }
}
```

### 格式化时间

```lua
function formatTime(seconds)
    local mins = math.floor(seconds / 60)
    local secs = math.floor(seconds % 60)
    return string.format("%d:%02d", mins, secs)
end

-- 使用
{
    type = "Text",
    text = formatTime(185),  -- "3:05"
}
```

### 条件渲染

```lua
function createPlayerPage(props)
    local hasTrack = props.track ~= nil
    
    return {
        type = "Column",
        children = {
            -- 始终显示的内容
            { type = "Text", text = "Player" },
            
            -- 条件显示
            hasTrack and {
                type = "Text",
                text = props.track.name,
            } or {
                type = "Text",
                text = "No track playing",
            }
        }
    }
end
```

---

## 下一步

### 学习更多

- 📖 [API 参考手册](theme-api-reference.md) - 完整 API 文档
- 🎨 [完整示例](../../mobile/assets/themes/complete-example/scripts/main.lua) - 展示所有功能
- 🎵 [自定义播放器示例](../../mobile/assets/themes/custom-player/scripts/main.lua) - 实战案例

### 可替换的组件

NoraMusic 提供 24 个可替换组件：

**播放器**:
- `player_page` - 完整播放器页面 ⭐
- `now_playing_bar` - 正在播放栏 ⭐
- `mini_player` - 迷你播放器
- `player_controls` - 播放控制
- `progress_bar` - 进度条
- `volume_slider` - 音量滑块

**列表**:
- `track_list_item` - 曲目列表项 ⭐
- `playlist_card` - 播放列表卡片 ⭐
- `album_card` - 专辑卡片
- `artist_card` - 艺人卡片

**可视化**:
- `audio_visualizer` - 音频可视化 ⭐
- `spectrum_analyzer` - 频谱分析器
- `waveform_view` - 波形视图

⭐ 标记的是最常定制的组件。

### 进阶主题

1. **动画和过渡** - 平滑的视觉效果
2. **响应式布局** - 适配不同屏幕尺寸
3. **主题变体** - 深色/浅色模式
4. **性能优化** - 减少重建和计算
5. **状态管理** - 跨组件共享数据

### 社区和支持

- 🐛 [报告问题](https://github.com/your-repo/issues)
- 💬 [讨论区](https://github.com/your-repo/discussions)
- 📚 [示例库](https://github.com/your-repo/themes)

---

## 常见问题

### Q: 如何加载本地图片？

```lua
{
    type = "Image",
    url = "assets/my-theme/cover.jpg",
    width = 300,
    height = 300,
}
```

### Q: 如何使用网络图片？

```lua
{
    type = "Image",
    url = "https://example.com/image.jpg",
    width = 300,
    height = 300,
    fit = "cover",
}
```

### Q: 为什么我的组件不显示？

1. 检查组件 ID 是否正确
2. 确认 `onLoad()` 中调用了 `context.registerComponent()`
3. 查看控制台是否有错误
4. 验证 Widget 描述表的结构

### Q: 如何更改颜色透明度？

使用 ARGB 格式，AA 表示透明度：

```lua
0xFFFF0000  -- 不透明红色
0x80FF0000  -- 50% 透明红色
0x00FF0000  -- 完全透明红色
```

透明度计算：`AA = 十六进制(255 * 不透明度)`

- 100% = 0xFF
- 75% = 0xBF
- 50% = 0x80
- 25% = 0x40
- 0% = 0x00

### Q: 如何调试 Lua 错误？

1. 添加 `print()` 语句
2. 使用 `pcall()` 捕获错误
3. 检查控制台日志
4. 简化代码逐步测试

---

## 快速参考

### 颜色预设
```lua
local colors = {
    white = 0xFFFFFFFF,
    black = 0xFF000000,
    transparent = 0x00000000,
    
    -- Material Colors
    red = 0xFFF44336,
    pink = 0xFFE91E63,
    purple = 0xFF9C27B0,
    deepPurple = 0xFF673AB7,
    indigo = 0xFF3F51B5,
    blue = 0xFF2196F3,
    lightBlue = 0xFF03A9F4,
    cyan = 0xFF00BCD4,
    teal = 0xFF009688,
    green = 0xFF4CAF50,
    lightGreen = 0xFF8BC34A,
    lime = 0xFFCDDC39,
    yellow = 0xFFFFEB3B,
    amber = 0xFFFFC107,
    orange = 0xFFFF9800,
    deepOrange = 0xFFFF5722,
}
```

### 常用图标
```lua
-- 播放控制
"play_arrow", "pause", "stop"
"skip_next", "skip_previous"
"shuffle", "repeat"

-- 音乐
"music_note", "album", "library_music"
"favorite", "favorite_border"

-- 导航
"home", "search", "settings"
"arrow_back", "menu", "close"

-- 音量
"volume_up", "volume_down", "volume_off"
```

### 布局模板
```lua
-- 全屏垂直布局
{
    type = "Column",
    mainAxisAlignment = "spaceBetween",
    children = {
        { ... },  -- 顶部
        { type = "Expanded", child = { ... } },  -- 中间填充
        { ... },  -- 底部
    }
}

-- 卡片
{
    type = "Container",
    padding = { all = 16 },
    decoration = {
        color = 0xFF1E1E1E,
        borderRadius = 8,
    },
    child = { ... }
}

-- 按钮行
{
    type = "Row",
    mainAxisAlignment = "spaceEvenly",
    children = {
        { type = "IconButton", ... },
        { type = "IconButton", ... },
        { type = "IconButton", ... },
    }
}
```

---

**开始创建你的第一个主题吧！** 🎨
